import Foundation

extension PartialConfig {
    /// `trimtest:` as written: every key optional, checked by `ConfigLoader.parseTrimtest`. Set on the root,
    /// `container:`, a `container.pools:` entry, `docker:` and each `images:` entry.
    struct PartialTrimtest: Decodable {
        var version: String?
        var checksum: String?
        var repository: String?
        var baseURL: String?
        /// The original spelling of `version: latest`, kept working.
        var autoUpdate: Bool?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case version, checksum, repository
            case baseURL = "base_url"
            case autoUpdate = "auto_update"
        }
    }
}
