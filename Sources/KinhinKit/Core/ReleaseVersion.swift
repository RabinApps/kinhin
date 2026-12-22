import Foundation

/// A release version, `X.Y.Z` or `X.Y.Z-beta-N` (a leading `v` is accepted), ordered as
/// `scripts/bundle-version.sh` orders bundle versions: beta-10 is newer than beta-9, and a stable release is newer
/// than every beta of the same X.Y.Z.
struct ReleaseVersion: Comparable, Sendable, CustomStringConvertible {
    /// The version without the `v`.
    let description: String
    private let order: [Int]

    /// nil when `text` is not a release version.
    init?(_ text: String) {
        let bare = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let halves = bare.components(separatedBy: "-beta-")
        guard halves.count <= 2, let core = halves.first else { return nil }
        let numbers = core.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard numbers.count == 3 else { return nil }
        // A stable release sorts as beta 9999, as its bundle version does.
        let all = numbers + [halves.count == 2 ? halves[1] : "9999"]
        let parsed = all.compactMap { part in
            part.allSatisfy { ("0"..."9").contains($0) } ? Int(part) : nil
        }
        guard parsed.count == 4 else { return nil }
        description = bare
        order = parsed
    }

    var tag: String { "v" + description }

    static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        lhs.order.lexicographicallyPrecedes(rhs.order)
    }
}
