import Foundation

/// One socket transcript from Tests/RelayContract/transcripts (format in its README).
struct RelayTranscript {
    let name: String
    let setup: [String: Any]
    let steps: [[String: Any]]

    static func all() throws -> [RelayTranscript] {
        let directory = RelayContract.directory.appendingPathComponent("transcripts")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return try files.map { url in
            let data = try Data(contentsOf: url)
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let steps = object["steps"] as? [[String: Any]]
            else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: url.path]) }
            return RelayTranscript(
                name: url.deletingPathExtension().lastPathComponent, setup: object["setup"] as? [String: Any] ?? [:],
                steps: steps)
        }
    }

    /// Whether `actual` contains `expected`: objects by their listed keys
    /// (`"*"` any present value, `"<absent>"` a missing key), arrays item by item.
    static func contains(_ actual: Any?, _ expected: Any) -> Bool {
        if let text = expected as? String, text == "*" { return actual != nil }
        switch expected {
        case let object as [String: Any]:
            guard let actual = actual as? [String: Any] else { return false }
            return object.allSatisfy { key, value in
                if let marker = value as? String, marker == "<absent>" { return actual[key] == nil }
                return contains(actual[key], value)
            }
        case let array as [Any]:
            guard let actual = actual as? [Any], actual.count == array.count else { return false }
            return zip(actual, array).allSatisfy { contains($0, $1) }
        default:
            guard let actual else { return false }
            return (expected as? NSObject)?.isEqual(actual) ?? false
        }
    }
}
