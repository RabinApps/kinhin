import Foundation

/// The vendored Kinhin Relay machine contract (Tests/RelayContract) and a
/// small JSON Schema checker for the parts of 2020-12 it uses: `$ref`, `type`,
/// `properties`, `required`, `enum`, `anyOf`, `items`, `prefixItems`,
/// `minItems`/`maxItems`, `minLength` and `minimum`/`maximum`.
enum RelayContract {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("RelayContract")

    /// Read once; never mutated.
    nonisolated(unsafe) static let document: [String: Any] = {
        let url = directory.appendingPathComponent("machine-contract.json")
        // A missing or broken vendored file fails every test that reads it, by the empty document.
        guard let data = try? Data(contentsOf: url),
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return [:] }
        return object
    }()

    static var schemas: [String: Any] {
        ((document["components"] as? [String: Any])?["schemas"] as? [String: Any]) ?? [:]
    }

    /// Problems with `value` against the named component schema; empty when it conforms.
    static func problems(_ value: Any, against name: String) -> [String] {
        guard let schema = schemas[name] else { return ["no schema \(name) in the contract"] }
        var out: [String] = []
        check(value, schema, path: name, into: &out)
        return out
    }

    /// Problems with an encoded frame (JSON text) against the named component schema.
    static func problems(text: String, against name: String) -> [String] {
        guard let value = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else { return ["not JSON: \(text)"] }
        return problems(value, against: name)
    }

    private static func resolve(_ schema: Any) -> [String: Any] {
        guard let object = schema as? [String: Any] else { return [:] }
        if let ref = object["$ref"] as? String, let name = ref.split(separator: "/").last {
            return resolve(schemas[String(name)] ?? [:])
        }
        return object
    }

    private static func isInteger(_ value: Any) -> Bool {
        guard let number = value as? NSNumber, !isBoolean(number) else { return false }
        return number.doubleValue.rounded() == number.doubleValue
    }

    /// `JSONSerialization` hands booleans back as `NSNumber`s; this tells the two apart.
    private static func isBoolean(_ number: NSNumber) -> Bool {
        #if canImport(Darwin)
            CFGetTypeID(number) == CFBooleanGetTypeID()
        #else
            String(cString: number.objCType) == "c"
        #endif
    }

    private static func matches(_ value: Any, type: String) -> Bool {
        switch type {
        case "object": return value is [String: Any]
        case "array": return value is [Any]
        case "string": return value is String
        case "boolean": return (value as? NSNumber).map(isBoolean) ?? false
        case "integer": return isInteger(value)
        case "number": return (value as? NSNumber).map { !isBoolean($0) } ?? false
        case "null": return value is NSNull
        default: return true
        }
    }

    private static func check(_ value: Any, _ raw: Any, path: String, into out: inout [String]) {
        let schema = resolve(raw)
        if let options = schema["anyOf"] as? [Any] {
            let fits = options.contains { option in
                var trial: [String] = []
                check(value, option, path: path, into: &trial)
                return trial.isEmpty
            }
            if !fits { out.append("\(path): matches none of anyOf") }
            return
        }
        if let type = schema["type"] as? String, !matches(value, type: type) {
            out.append("\(path): expected \(type), got \(value)")
            return
        }
        if let allowed = schema["enum"] as? [Any] {
            let ok = allowed.contains { ($0 as? NSObject)?.isEqual(value) ?? false }
            if !ok { out.append("\(path): \(value) is not one of \(allowed)") }
        }
        if let text = value as? String, let min = schema["minLength"] as? Int, text.count < min {
            out.append("\(path): shorter than \(min)")
        }
        if let number = value as? NSNumber, !(value is String) {
            if let min = schema["minimum"] as? Double, number.doubleValue < min { out.append("\(path): below \(min)") }
            if let max = schema["maximum"] as? Double, number.doubleValue > max { out.append("\(path): above \(max)") }
        }
        if let object = value as? [String: Any] {
            for key in schema["required"] as? [String] ?? [] where object[key] == nil {
                out.append("\(path): missing \(key)")
            }
            for (key, sub) in schema["properties"] as? [String: Any] ?? [:] {
                if let child = object[key] { check(child, sub, path: "\(path).\(key)", into: &out) }
            }
        }
        if let array = value as? [Any] {
            if let min = schema["minItems"] as? Int, array.count < min {
                out.append("\(path): fewer than \(min) items")
            }
            if let max = schema["maxItems"] as? Int, array.count > max { out.append("\(path): more than \(max) items") }
            let prefix = schema["prefixItems"] as? [Any] ?? []
            for (index, item) in array.enumerated() {
                if index < prefix.count {
                    check(item, prefix[index], path: "\(path)[\(index)]", into: &out)
                } else if let items = schema["items"] {
                    check(item, items, path: "\(path)[\(index)]", into: &out)
                }
            }
        }
    }

    /// The `type` values of the Connect stream's items, from `SocketItem`.
    static var itemTypes: [String] {
        let union = (schemas["SocketItem"] as? [String: Any])?["anyOf"] as? [Any] ?? []
        return union.compactMap { option in
            let properties = resolve(option)["properties"] as? [String: Any]
            return ((properties?["type"] as? [String: Any])?["enum"] as? [String])?.first
        }
    }
}
