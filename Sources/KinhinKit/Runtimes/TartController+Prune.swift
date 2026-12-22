import Foundation

extension TartController {
    /// The `tart prune` arguments for a cache bound. Nil bounds are left out; with neither bound the caller must not
    /// run it (tart would then remove every cache entry).
    static func pruneCacheArguments(spaceBudgetGB: Int?, olderThanDays: Int?) -> [String] {
        var args = ["prune", "--entries", "caches"]
        if let spaceBudgetGB { args += ["--space-budget", String(spaceBudgetGB)] }
        if let olderThanDays { args += ["--older-than", String(olderThanDays)] }
        return args
    }

    public func pruneCaches(spaceBudgetGB: Int?, olderThanDays: Int?) async throws {
        // A configured TART_HOME on a volume that is away: stop before tart touches anywhere else, as clone/run/pull do.
        try StoragePreflight.live.requireReady(.tartHome)
        guard spaceBudgetGB != nil || olderThanDays != nil else { return }
        let result = try await exec(
            Self.pruneCacheArguments(spaceBudgetGB: spaceBudgetGB, olderThanDays: olderThanDays), timeout: 600)
        guard result.succeeded else {
            throw TartError.commandFailed(what: "prune caches", stderr: result.stderr)
        }
    }
}
