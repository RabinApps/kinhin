import Foundation
import KinhinKit

/// `kinhin image update` and `kinhin image rollback`: the manual side of image updates. The same checker and the same
/// rebuild the engine uses when `image_updates.mode` is `approve` or `auto`.
enum ImageUpdateCommand {
    /// `kinhin image update [--check | --apply] [--image NAME | --all]`.
    static func runUpdate(_ args: [String]) async throws {
        if hasFlag("--check", in: args), hasFlag("--apply", in: args) {
            fail("--check only reports and --apply rebuilds; pass one of them", exit: .usage)
        }
        let cfg = loadConfigOrExit()
        let named = flag("--image", in: args)
        if named != nil, hasFlag("--all", in: args) {
            fail("--image names one image, so it cannot be combined with --all", exit: .usage)
        }
        let candidates = ImageUpdateChecker.candidates(
            config: cfg, includingOff: named != nil, tartInUse: cfg.usesTart(host: ResourceProbe().snapshot())
        )
        .filter { named == nil || $0.image == named || $0.name == named }
        guard !candidates.isEmpty else {
            if let named {
                fail(
                    "'\(named)' has nothing to check: it is not a configured image, its base_image is pinned to a digest, "
                        + "or it is a local VM",
                    exit: .usage)
            }
            print("no image has a registry source that can move (all are off, pinned or local)")
            return
        }
        let checker = ImageUpdateChecker(store: BakedImageStore())
        var stale: [ImageUpdateCandidate] = []
        for candidate in candidates {
            let status = try await checker.check(candidate)
            print(describe(candidate, status))
            if case .updateAvailable = status { stale.append(candidate) }
        }
        guard hasFlag("--apply", in: args) else {
            if !stale.isEmpty {
                print("run `kinhin image update --apply` to rebuild \(stale.map(\.image).joined(separator: ", "))")
            }
            return
        }
        for candidate in stale {
            print("rebuilding \(candidate.image)…")
            do {
                try await ImageBuildService.update(candidate.image, config: cfg)
                print("image ready: \(candidate.image)")
            } catch TartError.missingBinary {
                fail(
                    "tart is not installed. Install it first (or click 'Install via Homebrew' in the app): \(TartHealthProbe.installCommand)",
                    exit: .runtime)
            } catch {
                fail(error)
            }
        }
    }

    /// `kinhin image rollback [--image NAME]`: rebuild from the digest the image was baked from before the current
    /// one. The registry has to still serve it.
    static func runRollback(_ args: [String]) async throws {
        let cfg = loadConfigOrExit()
        let name = flag("--image", in: args) ?? cfg.image
        let store = BakedImageStore()
        guard let record = store.record(for: name) else {
            fail("no bake of '\(name)' was recorded, so there is nothing to roll back to", exit: .usage)
        }
        guard let previous = record.previous else {
            fail(
                "'\(name)' was only baked once from \(record.source), so there is no earlier digest to roll back to",
                exit: .usage)
        }
        do {
            var options = try ImageBuildService.tartOptions(config: cfg, image: name)
            options.source = "\(record.source)@\(previous)"
            let tart = try TartController(configuredPath: cfg.tartPath)
            var preparer = ImagePreparer(tart: tart, ssh: SSHExecutor())
            preparer.bakedImages = store
            print("rebuilding \(name) from \(record.source) at \(previous)…")
            try await preparer.run(options)
            await ProjectImageService.invalidate(base: options.target, tart: tart)
            print("image ready: \(name)")
        } catch TartError.missingBinary {
            fail(
                "tart is not installed. Install it first (or click 'Install via Homebrew' in the app): \(TartHealthProbe.installCommand)",
                exit: .runtime)
        } catch {
            fail(error)
        }
    }

    static func describe(_ candidate: ImageUpdateCandidate, _ status: ImageUpdateStatus) -> String {
        let name = candidate.image
        switch status {
        case .upToDate(let digest): return "\(name): up to date (\(short(digest)))"
        case .baselineRecorded(let digest):
            return "\(name): no earlier bake was recorded, so \(short(digest)) is now the baseline"
        case .updateAvailable(let baked, let latest):
            return "\(name): newer version available (baked \(short(baked)), registry \(short(latest)))"
        case .notTracked(let why): return "\(name): not tracked: \(why)"
        case .checkFailed(let why): return "\(name): could not check: \(why)"
        }
    }

    private static func short(_ digest: String) -> String { String(digest.prefix(19)) }
}
