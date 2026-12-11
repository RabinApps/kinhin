import KinhinKit
import Observation
import Sparkle

/// Self-update state for Settings → App and the status-bar menu. Sparkle does
/// the work: scheduled checks, the update prompt, EdDSA verification, the
/// in-place install and the relaunch. This object mirrors what Sparkle reports
/// so the card and the menu can say where things stand.
@MainActor
@Observable
final class UpdateController {
    /// Drives the Settings → App update card.
    var updateCardState: UpdateCardState
    /// The release Sparkle found and has not installed yet; the menu offers it.
    var pendingVersion: String?
    /// Non-nil while an update's relaunch waits for the in-process fleet to finish.
    private(set) var wait: UpdateWait?

    /// The engine this app runs itself, if it does: quitting deletes its VMs. A daemon's VMs survive, so with one
    /// (or with no fleet) nothing is held.
    @ObservationIgnored var drainTarget: () -> (any DrainingFleet)? = { nil }
    /// A relaunch started waiting, so the app can show where.
    @ObservationIgnored var onWaitStarted: () -> Void = {}
    @ObservationIgnored var waitPollInterval: Duration = .seconds(2)
    /// How often the forges are asked again whether a job is running.
    @ObservationIgnored var jobCheckInterval: Duration = .seconds(15)
    @ObservationIgnored private var heldInstall: (() -> Void)?
    @ObservationIgnored private(set) var waitTask: Task<Void, Never>?
    /// The engine the wait drained, kept until the app quits: an install that fails must lift the drain.
    @ObservationIgnored private var drained: (any DrainingFleet)?
    @ObservationIgnored private(set) var releaseTask: Task<Void, Never>?

    @ObservationIgnored private let updaterController: SPUStandardUpdaterController
    /// Sparkle holds its delegate weakly, so the controller keeps the relay alive.
    @ObservationIgnored private let relay: UpdateCycleRelay
    @ObservationIgnored private var scheduledChecksStarted = false
    /// Whether Sparkle can take a check now; tests replace it to simulate a rejected check.
    @ObservationIgnored var canStartCheck: () -> Bool

    /// Builds the updater without starting it, so tests never reach the network;
    /// the app calls `startScheduledChecks()` once at launch.
    init() {
        let relay = UpdateCycleRelay()
        relay.feedOverride = UpdatePreferences.feedOverride(fromEnvironment: ProcessInfo.processInfo.environment)
        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: relay, userDriverDelegate: nil)
        self.relay = relay
        updaterController = controller
        canStartCheck = { controller.updater.canCheckForUpdates }
        updateCardState = .idle(lastChecked: controller.updater.lastUpdateCheckDate)

        relay.onFoundUpdate = { [weak self] version in self?.handleFoundUpdate(version: version) }
        relay.onNoUpdate = { [weak self] in self?.handleNoUpdate() }
        relay.onCycleFinished = { [weak self] error in self?.handleCycleFinished(error: error) }
        relay.onPostponeRelaunch = { [weak self] version, install in
            self?.postponeRelaunch(version: version, install: install) ?? false
        }
    }

    // MARK: - Scheduling

    /// Starts Sparkle's background checks, which follow `SUScheduledCheckInterval`
    /// (24h) in Info.plist. Idempotent.
    func startScheduledChecks() {
        guard !scheduledChecksStarted else { return }
        guard let publicKey = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
            !publicKey.isEmpty
        else { return }
        scheduledChecksStarted = true
        updaterController.startUpdater()
    }

    // MARK: - Checking

    /// The Settings button and the menu item. Sparkle shows its own prompt for
    /// a found release, with the install and relaunch option.
    func checkForUpdates() {
        // Sparkle ignores a check it cannot start (e.g. while a background download runs) and sends no cycle
        // callback for it, so `.checking` would never settle.
        guard canStartCheck() else { return }
        updateCardState = .checking
        updaterController.checkForUpdates(nil)
    }

    // MARK: - Waiting for the fleet

    /// Holds an update's relaunch while the in-process engine drains. Returns false, leaving Sparkle to relaunch at
    /// once, when this app runs no engine.
    func postponeRelaunch(version: String, install: @escaping () -> Void) -> Bool {
        guard drainTarget() != nil else { return false }
        waitTask?.cancel()
        heldInstall = install
        waitTask = Task { [weak self] in await self?.drainThenInstall(version: version) }
        return true
    }

    /// "Update now": relaunch without waiting.
    func updateNow() {
        waitTask?.cancel()
        finishWait()
    }

    private func drainThenInstall(version: String) async {
        var asked: ContinuousClock.Instant?
        var running: Int?
        var held: (any DrainingFleet)?
        // The engine is looked up on each pass: a config change can rebuild it.
        while !Task.isCancelled, let engine = drainTarget() {
            if held !== engine {
                await engine.setDraining(true)
                held = engine
                drained = engine
            }
            let status = await engine.status(includeUsage: false)
            guard !Task.isCancelled else { return }
            var blockers = RelaunchBlockers(records: status.records)
            // The records can lag behind the forge, so with VMs up only its own answer, made since the drain began,
            // counts as idle. No answer keeps waiting: "Update now" is the way past it.
            var confirmed = !status.records.contains { $0.phase.isActive }
            if blockers.isEmpty && !confirmed {
                if asked.map({ ContinuousClock.now - $0 >= jobCheckInterval }) ?? true {
                    // A slow forge must not hide the wait, or "Update now" with it.
                    if wait == nil {
                        wait = UpdateWait(version: version, blockers: nil)
                        onWaitStarted()
                    }
                    running = await engine.runningJobCount()
                    guard !Task.isCancelled else { return }
                    asked = .now
                }
                blockers.jobs = running ?? 0
                confirmed = running == 0
            }
            if blockers.isEmpty && confirmed { break }
            let next = UpdateWait(version: version, blockers: blockers.isEmpty ? nil : blockers)
            if wait != next {
                let starts = wait == nil
                wait = next
                if starts { onWaitStarted() }
            }
            do {
                try await Task.sleep(for: waitPollInterval)
            } catch {
                return  // cancelled: "Update now" or a newer postponement took over
            }
        }
        guard !Task.isCancelled else { return }
        finishWait()
    }

    /// The update failed or was cancelled, so the app is not relaunching: put the fleet back to work.
    private func releaseDrain() {
        guard let engine = drained else { return }
        // The one in use now too: a config change may have rebuilt it, and the replacement inherits the drain.
        let engines = [engine, drainTarget()].compactMap { $0 }
        let waiting = waitTask
        waiting?.cancel()
        drained = nil
        heldInstall = nil
        wait = nil
        releaseTask = Task {
            // After the wait's own call, so it cannot drain again behind this one.
            await waiting?.value
            for engine in engines { await engine.setDraining(false) }
        }
    }

    private func finishWait() {
        wait = nil
        let install = heldInstall
        heldInstall = nil
        install?()
    }

    // MARK: - Sparkle callbacks

    func handleFoundUpdate(version: String) {
        pendingVersion = version
    }

    func handleNoUpdate() {
        pendingVersion = nil
    }

    /// Settles the card once a check (manual or scheduled) is over. Sparkle
    /// reports "no update" and a cancelled install as errors; neither is a failure.
    func handleCycleFinished(error: Error?) {
        if error != nil { releaseDrain() }
        if let error, !Self.isBenign(error) {
            Log.error("app", "update check failed: \(error.localizedDescription)")
            updateCardState = .failed(error.localizedDescription)
            return
        }
        if let pendingVersion {
            updateCardState = .available(version: pendingVersion)
        } else {
            updateCardState = .upToDate(lastChecked: updaterController.updater.lastUpdateCheckDate)
        }
    }

    /// Sparkle's error codes in `SUSparkleErrorDomain` (see SUErrors.h):
    /// `SUNoUpdateError` (1001) and `SUInstallationCanceledError` (4007).
    static func isBenign(_ error: Error) -> Bool {
        let nsError = error as NSError
        guard nsError.domain == SUSparkleErrorDomain else { return false }
        return nsError.code == 1001 || nsError.code == 4007
    }
}
