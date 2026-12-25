import Foundation
import KinhinKit

/// `kinhin cleanup` — reclaims what kinhin leaves on the Mac: leftover runner
/// VMs, the baked base image and the shared toolchain cache. Nothing is deleted
/// without `--yes`; without it the command only reports what it would remove.
/// Enumeration and deletion live in `CleanupPlan` (KinhinKit) so the reset
/// command's "everything" scope shares them; this file is flags and output.
enum CleanupCommand {
    /// Which groups the flags select. `--all` sets every group; bare
    /// `kinhin cleanup` looks at everything too (a report only; it deletes
    /// nothing without `--yes`).
    struct Selection: Equatable {
        var targets: CleanupPlan.Targets

        init(args: [String]) {
            let all = hasFlag("--all", in: args)
            targets = CleanupPlan.Targets(
                vms: all || hasFlag("--vms", in: args),
                image: all || hasFlag("--image", in: args),
                cache: all || hasFlag("--cache", in: args))
            if targets == .init() { targets = .all }
        }

        init(targets: CleanupPlan.Targets) {
            self.targets = targets
        }
    }

    /// The `cleanup --json` report: the plan's contents, the flags that
    /// selected them, and the prose summary a human would see. Report-only —
    /// `willDelete` is always false here (see `run`).
    struct Report: Codable, Equatable {
        var empty: Bool
        var willDelete: Bool
        var targets: Targets
        var vms: [String]
        var scratchVMs: [String]
        var outsideRunners: [String]
        var images: [String]
        var cacheBytes: Int64?
        var summary: String

        struct Targets: Codable, Equatable {
            var vms: Bool
            var image: Bool
            var cache: Bool
        }
    }

    /// The report for a plan: what would be reclaimed, the flags that
    /// selected it, and the prose summary a human would see. Built by `run`,
    /// asserted directly by tests.
    static func report(for plan: CleanupPlan, targets: CleanupPlan.Targets) -> Report {
        Report(
            empty: plan.isEmpty,
            willDelete: false,
            targets: .init(vms: targets.vms, image: targets.image, cache: targets.cache),
            vms: plan.vms,
            scratchVMs: plan.scratchVMs,
            outsideRunners: plan.outsideRunners,
            images: plan.images,
            cacheBytes: plan.cacheBytes,
            summary: plan.describe(willDelete: false))
    }

    /// The report on stdout, pretty and key-sorted like every `--json` document.
    private static func emitReport(_ plan: CleanupPlan, targets: CleanupPlan.Targets) throws {
        try emitJSON(report(for: plan, targets: targets))
    }

    /// The tart controller for the VM and image groups, or why there is
    /// none: a missing tart (or a broken `tart_path:`) skips those groups
    /// with a warning instead of reporting "nothing to clean up" in silence.
    /// No warning when only the cache was asked for.
    static func tartController(for targets: CleanupPlan.Targets, tartPath: String?) -> (TartController?, String?) {
        guard targets.vms || targets.image else { return (nil, nil) }
        do {
            return (try TartController(configuredPath: tartPath), nil)
        } catch {
            return (nil, "\(error.localizedDescription) — runner VMs and images are skipped")
        }
    }

    /// Bitbucket runners that outlived their daemon: they keep running on this Mac, and `tart list` does not show them.
    static func outsideOrphans(_ ids: () -> [String] = { CleanupPlan.outsideRunnerIDs() }) -> [String] {
        let ours = ids()
        guard !ours.isEmpty else { return [] }
        return ["Bitbucket runners on this Mac (daemon not managing them):"] + ours.map { "  \($0)" }
    }

    static func run(_ args: [String]) async throws {
        let selection = Selection(args: args)
        let confirmed = hasFlag("--yes", in: args)
        // Report mode is for scripts and agents to *see* what a cleanup would
        // remove; deleting stays a prose, confirmed act.
        if hasFlag("--json", in: args), confirmed {
            fail("--json reports only; drop it to run `kinhin cleanup --yes` for real", exit: .usage)
        }
        // Cleanup must work even when the config is broken (that may be why it
        // is being run), so a broken config degrades to the default — but it
        // says so, instead of silently guessing which images are configured.
        let config: KinhinConfig
        do {
            config = try ConfigLoader.load()
        } catch {
            warn("could not read the config (\(error.localizedDescription)); only the default image name is considered")
            config = KinhinConfig.default
        }
        let (tart, tartWarning) = tartController(for: selection.targets, tartPath: config.tartPath)
        if let tartWarning { warn(tartWarning) }
        let plan = try await CleanupPlan.plan(
            targets: selection.targets, tart: tart, baseImage: config.image,
            namedImages: config.images.map(\.name), cacheRoot: Paths.toolchainCache)

        if hasFlag("--json", in: args) {
            try emitReport(plan, targets: selection.targets)
            return
        }
        if plan.isEmpty {
            print("nothing to clean up")
            return
        }
        print(plan.describe(willDelete: confirmed))
        guard confirmed else {
            print("")
            print("nothing was deleted; re-run with --yes to remove the above (stop the fleet first: kinhin stop)")
            return
        }
        try await plan.execute(tart: tart, cacheRoot: Paths.toolchainCache)
        print("done")
    }
}
