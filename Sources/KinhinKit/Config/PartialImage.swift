import Foundation

extension PartialConfig {
    /// One `images:` entry as written: an extra prepared Tart image with its own base, labels and toolchains.
    struct PartialImage: Decodable {
        var name: String?
        var baseImage: String?
        var labels: [String]?
        var warmPool: Int?
        var minIdle: Int?
        var update: String?
        /// What the bake installs into this image.
        var toolchains: PartialToolchains?
        /// Host path of a script baked into this image only, in place of the `tart:` one for its guest OS.
        var provisionScript: String?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case name, labels, update, toolchains
            case provisionScript = "provision_script"
            case baseImage = "base_image"
            case warmPool = "warm_pool"
            case minIdle = "min_idle"
        }
    }
}
