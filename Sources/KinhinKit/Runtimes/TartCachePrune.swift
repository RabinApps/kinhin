import Foundation

/// Applies `tart_cache:` to Tart's own OCI and IPSW pull cache (`$TART_HOME/cache`). Shared by the daily cache sweep
/// and the `prune_tart_cache` healing fix, so both enforce the same bound. Local VMs are never touched.
public enum TartCachePrune {
    /// The prune was held back by `TartPullGuard`: nothing ran.
    public struct Deferred: Error, LocalizedError, Equatable {
        public let reason: String
        public var errorDescription: String? { "skipped: \(reason)" }
    }

    /// Runs `tart prune --entries caches` with the configured bounds and describes what it did. Nil when no bound is
    /// set (nothing runs, Tart's cache is left as it was). Throws `Deferred`, and runs nothing, while a `tart pull`
    /// or `tart clone` is running or a pull finished less than an hour ago (see `TartPullGuard`). Throws when tart is
    /// missing or the prune fails.
    public static func run(
        config: KinhinConfig, pullGuard: TartPullGuard = .live(), tart injected: (any TartControlling)? = nil
    ) async throws -> String? {
        guard let bound = config.tartCache, bound.isBounded else { return nil }
        if let reason = await pullGuard.blockingReason() {
            throw Deferred(reason: reason)
        }
        let budget = (bound.maxGB ?? 0) > 0 ? bound.maxGB : nil
        let days = (bound.maxAgeDays ?? 0) > 0 ? bound.maxAgeDays : nil
        let tart: any TartControlling = try injected ?? TartController(configuredPath: config.tartPath)
        try await tart.pruneCaches(spaceBudgetGB: budget, olderThanDays: days)
        var parts: [String] = []
        if let budget { parts.append("budget \(budget) GB") }
        if let days { parts.append("unused for \(days) days") }
        return "pruned Tart's OCI cache (\(parts.joined(separator: ", ")))"
    }
}
