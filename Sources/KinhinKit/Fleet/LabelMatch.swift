import Foundation

/// How a job's `runs-on:` labels pick among targets with labels of their own and labels derived from what they bake
/// (named Tart `images:` and `container.pools:` alike).
///
/// Derived labels are never required, so adding `go@1.23.4` to a target does not stop a `[self-hosted, linux]` job
/// reaching it. They only narrow: a job asking for one reaches a target that bakes it.
enum LabelMatch {
    struct Target {
        /// The labels the file spells.
        let own: [String]
        /// The labels its toolchains derive.
        let derived: [String]
    }

    /// The index of the best of `targets` for a job requesting `requested` (lowercased), nil when none matches. A
    /// target matches when the job names all its own labels and every tool label the job asks for (one that any of
    /// `targets`, or `known`, derives) is one it carries; a target with no own labels needs at least one asked for. The most
    /// matched labels wins, then the order given.
    static func best(of targets: [Target], requested: Set<String>, known: [String] = []) -> Int? {
        let toolLabels = Set((targets.flatMap(\.derived) + known).map { $0.lowercased() })
        let asked = requested.intersection(toolLabels)
        var best: (index: Int, score: Int)?
        for (index, target) in targets.enumerated() {
            let own = Set(target.own.map { $0.lowercased() })
            let derived = Set(target.derived.map { $0.lowercased() })
            guard own.isSubset(of: requested), asked.isSubset(of: own.union(derived)) else { continue }
            guard !own.isEmpty || !derived.isDisjoint(with: requested) else { continue }
            let score = own.union(derived).intersection(requested).count
            if score > (best?.score ?? 0) { best = (index, score) }
        }
        return best?.index
    }
}
