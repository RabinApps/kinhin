import Foundation

// MARK: - Baked toolchains

extension ImageInventory {
    /// What a bake recorded for an image. Linux images are keyed with their runtime (`container:<name>` /
    /// `docker:<name>`, the update check's key), and the listing carries a tag the config does not
    /// (`kinhin-ci-linux:latest`), so every configured name the entry matches is tried too.
    static func bakedToolchains(
        _ records: [BakedImageRecord], runtime: Runtime, name: String, wanted: [String] = []
    ) -> [String]? {
        func found(_ key: String) -> [String]? { records.first { $0.image == key }?.toolchains }
        guard runtime == .container || runtime == .docker else { return found(name) }
        let key = runtime == .container ? ImageUpdateKey.container : ImageUpdateKey.docker
        let names = [name] + wanted.filter { ociMatches(name: name, wanted: $0) }
        return names.lazy.compactMap { found(key($0)) }.first
    }
}
