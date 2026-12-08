import Foundation
import Synchronization

/// What the engine needs to follow image updates. Injected: nil (the default, and every test engine) means the
/// engine never asks a registry, so building an engine makes no network request.
struct ImageUpdateDependencies: Sendable {
    var store: BakedImageStore
    var resolver: (any DigestResolving)?
    /// Its modification time is when the registry was last asked, so a daily check survives restarts and the engine
    /// rebuilds every config change causes.
    var markerURL: URL

    static func live() -> ImageUpdateDependencies {
        ImageUpdateDependencies(
            store: BakedImageStore(), resolver: nil,
            markerURL: Paths.stateDirectory.appendingPathComponent("image-update-check"))
    }
}

/// The engine's image-update state: what is out of date, what is being rebuilt, and the loop task.
final class ImageUpdateRuntime: Sendable {
    /// An image whose registry source serves a different digest than the one that was baked.
    struct Stale: Sendable, Equatable {
        let image: String
        let reference: String
        let baked: String
        let latest: String
        let mode: ImageUpdateMode
    }

    let dependencies: ImageUpdateDependencies
    let task = Mutex<Task<Void, Never>?>(nil)
    let stale = Mutex<[String: Stale]>([:])
    /// Images being rebuilt right now, so two paths (approval, auto) never bake one image twice at once.
    let updating = Mutex<Set<String>>([])
    /// Why the last automatic update of an image failed, until one succeeds.
    let failures = Mutex<[String: String]>([:])
    /// The last time a job was queued or a VM was busy; `auto` waits for it to be old enough.
    let lastActivity = Mutex<Date>(Date())

    init(_ dependencies: ImageUpdateDependencies) { self.dependencies = dependencies }

    func secondsUntilCheck(interval: TimeInterval, now: Date) -> TimeInterval {
        // A missing or unreadable marker just means "check now".
        let last = (try? FileManager.default.attributesOfItem(atPath: dependencies.markerURL.path))?[.modificationDate]
        guard let last = last as? Date else { return 0 }
        return max(0, interval - now.timeIntervalSince(last))
    }

    func recordCheck(at date: Date) {
        bestEffort("images", "recording the image update check time") {
            let url = dependencies.markerURL
            try Data(ISO8601DateFormatter().string(from: date).utf8).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        }
    }
}

extension FleetEngine {
    /// How often the loop wakes while an `auto` update waits for a quiet queue.
    static let imageUpdateQuietPoll: TimeInterval = 60

    // MARK: Loop

    /// Starts the image update loop with the fleet. Does nothing when no registry access was injected, or no
    /// image has a mode other than `off` and a source that can move.
    func startImageUpdateChecksIfNeeded() {
        guard let runtime = imageUpdates, !imageUpdateCandidates().isEmpty else { return }
        runtime.task.withLock {
            $0 = Task { [weak self] () -> Void in
                while !Task.isCancelled {
                    guard let self else { return }
                    let wait = await self.runImageUpdatePass(runtime, now: Date())
                    do {
                        try await Task.sleep(for: .seconds(wait))
                    } catch is CancellationError {
                        return  // engine stopped: the loop ends
                    } catch {
                        Log.warn("engine", "image update sleep failed: \(error.localizedDescription)")
                        return
                    }
                }
            }
        }
        // `stop()` may have run between the caller's check and this assignment; its cancel would have missed the task.
        if !runState.withLock({ $0.running }) { stopImageUpdateChecks() }
    }

    func stopImageUpdateChecks() {
        guard let runtime = imageUpdates else { return }
        runtime.task.withLock {
            $0?.cancel()
            $0 = nil
        }
    }

    /// One wake of the loop: the registry check when one is due, then any automatic update the queue allows.
    /// Returns how long to sleep.
    func runImageUpdatePass(_ runtime: ImageUpdateRuntime, now: Date) async -> TimeInterval {
        let interval = TimeInterval(config.imageUpdates.checkIntervalHours) * 3600
        if runtime.secondsUntilCheck(interval: interval, now: now) == 0 {
            await checkImageUpdates(runtime)
            runtime.recordCheck(at: now)
        }
        await sampleActivity(runtime, now: now)
        await applyAutomaticUpdates(runtime, now: now)
        if runtime.stale.withLock({ $0.values.contains { $0.mode == .auto } }) { return Self.imageUpdateQuietPoll }
        return max(Self.imageUpdateQuietPoll, runtime.secondsUntilCheck(interval: interval, now: Date()))
    }

    /// The images worth asking the registry about: macOS images only when this fleet runs Tart, and Linux images
    /// when their section is configured.
    func imageUpdateCandidates() -> [ImageUpdateCandidate] {
        ImageUpdateChecker.candidates(config: config, tartInUse: tartInUse)
    }

    // MARK: Check

    /// Asks the registry about every candidate and records which are out of date. Never changes an image.
    func checkImageUpdates(_ runtime: ImageUpdateRuntime) async {
        let checker = ImageUpdateChecker(store: runtime.dependencies.store, resolver: runtime.dependencies.resolver)
        for candidate in imageUpdateCandidates() {
            let status: ImageUpdateStatus
            do {
                status = try await checker.check(candidate)
            } catch {
                return  // cancelled: the engine is stopping
            }
            switch status {
            case .updateAvailable(let baked, let latest):
                Log.info(
                    "images", "\(candidate.image): a newer \(candidate.reference) is available (\(candidate.mode))")
                runtime.stale.withLock {
                    $0[candidate.image] = .init(
                        image: candidate.image, reference: candidate.reference, baked: baked, latest: latest,
                        mode: candidate.mode)
                }
            case .upToDate, .baselineRecorded:
                runtime.stale.withLock { _ = $0.removeValue(forKey: candidate.image) }
            case .notTracked(let why):
                // Nothing to follow, so nothing to warn about or queue: just drop anything stale and say why once a check.
                runtime.stale.withLock { _ = $0.removeValue(forKey: candidate.image) }
                Log.info("images", "\(candidate.image) is not tracked: \(why)")
            case .checkFailed(let why):
                // The registry being unreachable is not a problem with the image: keep what is known and retry.
                Log.info("images", "could not check \(candidate.image) for a newer version: \(why)")
            }
        }
        await publishImageUpdateAlert(runtime)
    }

    /// The warning for `notify` images, plus any failed automatic update. Cleared when there is nothing to say.
    func publishImageUpdateAlert(_ runtime: ImageUpdateRuntime) async {
        var lines = runtime.stale.withLock { stale in
            stale.values.filter { $0.mode == .notify }.sorted { $0.image < $1.image }.map {
                "\($0.image): a newer \($0.reference) is available; run `kinhin image update --apply --image \($0.image)` "
                    + "or set update: approve or auto"
            }
        }
        lines += runtime.failures.withLock {
            $0.sorted { $0.key < $1.key }.map { "\($0.key): automatic update failed: \($0.value)" }
        }
        let message = lines.isEmpty ? nil : lines.joined(separator: "; ")
        await statusBox.modify { $0.setAlert("image-update", message) }
    }

    /// The problems the healing agent can offer to fix: images in `approve` mode that are out of date.
    func imageUpdateSignals() -> [HealingSignal] {
        guard let runtime = imageUpdates else { return [] }
        return runtime.stale.withLock { stale in
            stale.values.filter { $0.mode == .approve }.sorted { $0.image < $1.image }.map {
                HealingSignal(
                    kind: .imageStale, subject: $0.image,
                    detail: "\($0.image) was baked from an older \($0.reference) than the registry serves now")
            }
        }
    }

    // MARK: Apply

    /// Rebuilds one image from its source as it is now. Shared by an approved fix and the automatic path, and
    /// refuses to run twice at once for the same image.
    func updateImage(_ image: String) async throws -> String {
        guard let runtime = imageUpdates else {
            throw EngineError.healingFailed("image updates are off in this engine")
        }
        let started = runtime.updating.withLock { $0.insert(image).inserted }
        guard started else { return "\(image) is already being rebuilt" }
        defer { runtime.updating.withLock { _ = $0.remove(image) } }
        let detail = try await healingHost.updateImage(config, image)
        runtime.stale.withLock { _ = $0.removeValue(forKey: image) }
        runtime.failures.withLock { _ = $0.removeValue(forKey: image) }
        await publishImageUpdateAlert(runtime)
        return detail
    }

    /// Notes a queued job or a busy VM, so `auto` only starts a rebuild after the fleet has been quiet.
    func sampleActivity(_ runtime: ImageUpdateRuntime, now: Date) async {
        let queued = await statusBox.get().queueDepth > 0
        if queued || store.all.contains(where: { $0.phase == .busy }) { runtime.lastActivity.withLock { $0 = now } }
    }

    /// Rebuilds the `auto` images that are out of date, once nothing has been queued or running for
    /// `quiet_minutes`. One image at a time.
    func applyAutomaticUpdates(_ runtime: ImageUpdateRuntime, now: Date) async {
        let quiet = TimeInterval(config.imageUpdates.quietMinutes) * 60
        guard now.timeIntervalSince(runtime.lastActivity.withLock { $0 }) >= quiet else { return }
        let due = runtime.stale.withLock { $0.values.filter { $0.mode == .auto }.map(\.image).sorted() }
        for image in due {
            do {
                Log.info("images", "\(image): rebuilding from the newer version (the queue has been quiet)")
                _ = try await updateImage(image)
            } catch is CancellationError {
                return
            } catch {
                let why = (error as? LocalizedError)?.errorDescription ?? "\(error)"
                Log.warn("images", "\(image): automatic update failed: \(why)")
                runtime.failures.withLock { $0[image] = why }
                await publishImageUpdateAlert(runtime)
            }
        }
    }
}
