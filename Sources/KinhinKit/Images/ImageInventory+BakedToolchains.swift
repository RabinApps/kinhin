import Foundation

// MARK: - Baked toolchains

extension ImageInventory {
    /// What a bake recorded for an image. Linux images are keyed with their runtime (`container:<name>` /
    /// `docker:<name>`, the update check's key). An untagged name and its `:latest` are one image, so a record under
    /// either is found without the config; no other tag shares it.
    static func bakedToolchains(_ records: [BakedImageRecord], runtime: Runtime, name: String) -> [String]? {
        func found(_ key: String) -> [String]? { records.first { $0.image == key }?.toolchains }
        guard runtime == .container || runtime == .docker else { return found(name) }
        let key = runtime == .container ? ImageUpdateKey.container : ImageUpdateKey.docker
        var names = [name]
        if !ociHasTagOrDigest(name) { names.append("\(name):latest") }
        if name.hasSuffix(":latest") { names.append(String(name.dropLast(":latest".count))) }
        return names.lazy.compactMap { found(key($0)) }.first
    }
}
