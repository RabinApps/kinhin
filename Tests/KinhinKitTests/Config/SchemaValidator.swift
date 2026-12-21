import Foundation

/// Validates a document against the subset of JSON Schema (2020-12) the exported `config.yaml` schema uses. A keyword
/// outside that subset is reported, so the schema can never hold a constraint this validator silently skips.
struct SchemaValidator {
    let schema: SchemaValue
    /// Reject a property a `type: object` schema's `properties` does not name (when it has no `additionalProperties`). JSON Schema
    /// leaves such objects open so a reader tolerates newer writers; the contract tests close them to catch drift.
    var strict = false

    private static let annotations: Set<String> = [
        "$schema", "$id", "title", "description", "$comment", "$defs", "format", "contentMediaType", "default",
        "examples",
    ]

    /// The paths that break the schema; empty when `document` is valid.
    func errors(in document: SchemaValue) -> [String] {
        check(document, against: schema, at: "$")
    }

    /// The paths that break the schema's definition `name` (`#/$defs/<name>`).
    func errors(in document: SchemaValue, definition name: String) -> [String] {
        check(document, against: ["$ref": .string("#/$defs/\(name)")], at: "$")
    }

    private func check(_ value: SchemaValue, against schema: SchemaValue, at path: String) -> [String] {
        if case .bool(let allowed) = schema { return allowed ? [] : ["\(path): not allowed"] }
        guard let rules = schema.object else { return ["\(path): schema is not an object"] }
        var found: [String] = []
        for (keyword, rule) in rules.sorted(by: { $0.key < $1.key })
        where !Self.annotations.contains(keyword) && !keyword.hasPrefix("x-") {
            switch keyword {
            case "$ref":
                guard let name = rule.string, name.hasPrefix("#/$defs/"),
                    let target = self.schema.object?["$defs"]?.object?[String(name.dropFirst(8))]
                else {
                    found.append("\(path): unresolved \(rule.string ?? "$ref")")
                    continue
                }
                found += check(value, against: target, at: path)
            case "contentEncoding":
                if let s = value.string, rule.string == "base64", Data(base64Encoded: s) == nil {
                    found.append("\(path): base64")
                }
            case "type":
                let names = rule.array?.compactMap(\.string) ?? [rule.string ?? ""]
                if !names.contains(where: { matches(value, type: $0) }) { found.append("\(path): type \(names)") }
            case "enum":
                if rule.array?.contains(value) != true { found.append("\(path): enum") }
            case "const":
                if rule != value { found.append("\(path): const") }
            case "minimum":
                if let n = value.number, let limit = rule.number, n < limit { found.append("\(path): minimum") }
            case "maximum":
                if let n = value.number, let limit = rule.number, n > limit { found.append("\(path): maximum") }
            case "exclusiveMinimum":
                if let n = value.number, let limit = rule.number, n <= limit { found.append("\(path): minimum") }
            case "minLength":
                if let s = value.string, let limit = rule.number, Double(s.unicodeScalars.count) < limit {
                    found.append("\(path): minLength")
                }
            case "maxLength":
                if let s = value.string, let limit = rule.number, Double(s.unicodeScalars.count) > limit {
                    found.append("\(path): maxLength")
                }
            case "pattern":
                if let s = value.string, !matches(s, pattern: rule.string ?? "") { found.append("\(path): pattern") }
            case "minItems":
                if let items = value.array, let limit = rule.number, Double(items.count) < limit {
                    found.append("\(path): minItems")
                }
            case "prefixItems":
                for (index, (item, schema)) in zip(value.array ?? [], rule.array ?? []).enumerated() {
                    found += check(item, against: schema, at: "\(path)[\(index)]")
                }
            case "items":
                for (index, item) in (value.array ?? []).enumerated() {
                    found += check(item, against: rule, at: "\(path)[\(index)]")
                }
            case "minProperties":
                if let object = value.object, let limit = rule.number, Double(object.count) < limit {
                    found.append("\(path): minProperties")
                }
            case "required":
                if let object = value.object {
                    for name in rule.array?.compactMap(\.string) ?? [] where object[name] == nil {
                        found.append("\(path).\(name): required")
                    }
                }
            case "properties", "patternProperties", "additionalProperties":
                continue  // checked together below
            case "propertyNames":
                for name in (value.object ?? [:]).keys {
                    found += check(.string(name), against: rule, at: "\(path).\(name)")
                }
            case "allOf":
                for branch in rule.array ?? [] { found += check(value, against: branch, at: path) }
            case "anyOf":
                if !(rule.array ?? []).contains(where: { check(value, against: $0, at: path).isEmpty }) {
                    found.append("\(path): anyOf")
                }
            case "not":
                if check(value, against: rule, at: path).isEmpty { found.append("\(path): not") }
            case "if":
                let branch = check(value, against: rule, at: path).isEmpty ? rules["then"] : rules["else"]
                if let branch { found += check(value, against: branch, at: path) }
            case "then", "else":
                continue
            default:
                found.append("\(path): unsupported schema keyword \(keyword)")
            }
        }
        return found + checkProperties(value, rules, at: path)
    }

    private func checkProperties(_ value: SchemaValue, _ rules: [String: SchemaValue], at path: String) -> [String] {
        guard let object = value.object else { return [] }
        var found: [String] = []
        for (name, item) in object.sorted(by: { $0.key < $1.key }) {
            var known = false
            if let schema = rules["properties"]?.object?[name] {
                known = true
                found += check(item, against: schema, at: "\(path).\(name)")
            }
            for (pattern, schema) in rules["patternProperties"]?.object ?? [:] where matches(name, pattern: pattern) {
                known = true
                found += check(item, against: schema, at: "\(path).\(name)")
            }
            if !known, let other = rules["additionalProperties"] {
                found += check(item, against: other, at: "\(path).\(name)")
            } else if !known, strict, rules["properties"] != nil, rules["type"]?.string == "object" {
                found.append("\(path).\(name): not allowed")
            }
        }
        return found
    }

    private func matches(_ value: SchemaValue, type: String) -> Bool {
        switch (type, value) {
        case ("null", .null), ("boolean", .bool), ("integer", .int), ("number", .int), ("number", .double),
            ("string", .string), ("array", .array), ("object", .object):
            return true
        default:
            return false
        }
    }

    private func matches(_ value: String, pattern: String) -> Bool {
        // ECMA's `$` is the very end of the text; ICU's also matches before a trailing newline.
        let exact = pattern.hasSuffix("$") && !pattern.hasSuffix("\\$") ? pattern.dropLast() + "\\z" : pattern[...]
        return value.range(of: String(exact), options: .regularExpression) != nil
    }
}
