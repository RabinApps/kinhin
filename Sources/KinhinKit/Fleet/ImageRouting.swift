import Foundation

/// Which named `images:` entry serves a job: the one whose labels the job
/// requests in `runs-on`. Jobs matching none run on the main `image:`.
enum ImageRouting {
    /// The entry that serves `jobLabels` (case-insensitive, as the forges compare them), by `LabelMatch`: the most
    /// matched labels wins, then config order. Entries without labels of any kind are never selected by a job.
    static func image(for jobLabels: [String]?, in images: [KinhinConfig.ImageConfig]) -> KinhinConfig.ImageConfig? {
        guard let jobLabels, !jobLabels.isEmpty else { return nil }
        let targets = images.map { LabelMatch.Target(own: $0.labels ?? [], derived: $0.toolLabels) }
        return LabelMatch.best(of: targets, requested: Set(jobLabels.map { $0.lowercased() })).map { images[$0] }
    }

    /// Why no configured Tart image can run a job asking for `jobLabels`, or nil when one can: a named image matches
    /// (`image(for:in:)`), or the base pool's runners carry every label the job asks for. Nil for a job with no labels,
    /// which the base image has always served. `poolLabels` are the labels the Tart pool registers with.
    static func unservableReason(labels jobLabels: [String]?, images: [KinhinConfig.ImageConfig], poolLabels: [String])
        -> String?
    {
        guard let jobLabels, !jobLabels.isEmpty else { return nil }
        if image(for: jobLabels, in: images) != nil { return nil }
        let fleet = Set(poolLabels.map { $0.lowercased() })
        let missing = Set(jobLabels.map { $0.lowercased() }).subtracting(fleet).sorted()
        guard !missing.isEmpty else { return nil }
        return "no configured image or base runner provides \(missing.joined(separator: ", "))"
    }
}
