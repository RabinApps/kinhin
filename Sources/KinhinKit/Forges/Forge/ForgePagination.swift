import Foundation

/// Bounds for reading from a forge that may be hostile or broken: a server-supplied page count or total must never
/// crash the client (integer overflow) or keep it paging forever.
enum ForgePagination {
    /// The most pages any one paginated read follows (Buildkite and Bitbucket use the same bound).
    static let maxPages = 20
    /// The most count-only placeholders built from a server-reported total.
    static let maxReportedCount = 1_000

    /// Pages needed for a server-reported `total` at `perPage` items a page: at least 1, at most `maxPages`, and
    /// safe for any `Int` (negative and `Int.max` included).
    static func pageCount(total: Int, perPage: Int) -> Int {
        guard total > 0, perPage > 0 else { return 1 }
        let (quotient, remainder) = total.quotientAndRemainder(dividingBy: perPage)
        return min(max(quotient + (remainder > 0 ? 1 : 0), 1), maxPages)
    }

    /// A server-reported count, clamped to `0...maxReportedCount`.
    static func clampedCount(_ reported: Int) -> Int {
        min(max(reported, 0), maxReportedCount)
    }
}
