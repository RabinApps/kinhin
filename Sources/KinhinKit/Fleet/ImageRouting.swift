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
}
