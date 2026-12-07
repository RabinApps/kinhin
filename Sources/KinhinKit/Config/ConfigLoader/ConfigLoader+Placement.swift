import Foundation

extension PartialConfig {
    /// `placement:` as written in the file, every key optional.
    struct PartialPlacement: Decodable {
        var enabled: Bool?
        var sizes: [String: PartialSize]?
        var exclude: [String]?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled, sizes, exclude
        }

        struct PartialSize: Decodable {
            var cpus: Int?
            var memoryGB: Int?
            var diskGB: Int?

            enum CodingKeys: String, CodingKey, CaseIterable {
                case cpus
                case memoryGB = "memory_gb"
                case diskGB = "disk_gb"
            }
        }
    }
}

extension ConfigLoader {
    /// Size names that would collide with another general or marker name.
    static let reservedSizeNames: Set<String> = ["linux", "macos", "container", "docker", "host"]

    static func parsePlacement(_ partial: PartialConfig.PartialPlacement) throws -> KinhinConfig.PlacementConfig {
        var sizes: [String: KinhinConfig.PlacementConfig.Size] = [:]
        for (name, raw) in partial.sizes ?? [:] {
            let valid = name.allSatisfy { ($0.isASCII && ($0.isLowercase || $0.isNumber)) || $0 == "-" }
            guard !name.isEmpty, valid, !reservedSizeNames.contains(String(name.prefix { $0 != "-" })) else {
                throw ConfigError.invalid(
                    "placement.sizes.\(name): a size name uses lowercase letters, digits and '-', and does not start "
                        + "with \(reservedSizeNames.sorted().joined(separator: ", "))")
            }
            for (key, value) in [("cpus", raw.cpus), ("memory_gb", raw.memoryGB), ("disk_gb", raw.diskGB)] {
                if let value, value < 1 {
                    throw ConfigError.invalid("placement.sizes.\(name).\(key) must be at least 1")
                }
            }
            guard raw.cpus != nil || raw.memoryGB != nil || raw.diskGB != nil else {
                throw ConfigError.invalid("placement.sizes.\(name) needs cpus, memory_gb or disk_gb")
            }
            sizes[name] = .init(cpus: raw.cpus ?? 0, memoryGB: raw.memoryGB ?? 0, diskGB: raw.diskGB)
        }
        return .init(enabled: partial.enabled ?? false, sizes: sizes, exclude: partial.exclude ?? [])
    }
}
