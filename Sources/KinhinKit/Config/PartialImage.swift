import Foundation

extension PartialConfig {
    /// One `images:` entry as written: an extra prepared Tart image with its own base, labels and trimtest release.
    struct PartialImage: Decodable {
        var name: String?
        var baseImage: String?
        var labels: [String]?
        var warmPool: Int?
        var minIdle: Int?
        var update: String?
        /// The trimtest release baked into this image (the guest's own asset).
        var trimtest: PartialTrimtest?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case name, labels, update, trimtest
            case baseImage = "base_image"
            case warmPool = "warm_pool"
            case minIdle = "min_idle"
        }
    }
}
