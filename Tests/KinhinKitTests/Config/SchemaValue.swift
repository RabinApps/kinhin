import Foundation
import Yams

/// A JSON value, used both for the exported `config.yaml` schema and for the documents it validates.
indirect enum SchemaValue: Equatable, Encodable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([SchemaValue])
    case object([String: SchemaValue])

    var object: [String: SchemaValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    var array: [SchemaValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    var string: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var number: Double? {
        switch self {
        case .int(let value): return Double(value)
        case .double(let value): return value
        default: return nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    /// The value of a JSON document.
    init(json: Data) throws {
        self = Self(foundation: try JSONSerialization.jsonObject(with: json, options: [.fragmentsAllowed]))
    }

    private init(foundation: Any) {
        switch foundation {
        case let number as NSNumber:
            // The Objective-C type tells them apart on both hosts; CFNumber's own checks do not exist on Linux.
            switch String(cString: number.objCType) {
            case "c", "B": self = .bool(number.boolValue)
            case "d", "f": self = .double(number.doubleValue)
            default: self = .int(number.intValue)
            }
        case let string as String: self = .string(string)
        case let array as [Any]: self = .array(array.map(Self.init(foundation:)))
        case let object as [String: Any]: self = .object(object.mapValues(Self.init(foundation:)))
        default: self = .null
        }
    }

    func json(pretty: Bool = false) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting =
            pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    /// The JSON form of a YAML document, by the rules in `docs/schema/README.md`: quoted scalars are strings; plain
    /// ones are null, `true`/`false`, a number or a string; `<<` merge keys are expanded.
    init(yaml: String) throws {
        self = try Yams.compose(yaml: yaml).map(Self.init(node:)) ?? .null
    }

    private init(node: Node) {
        if let mapping = node.mapping {
            var result: [String: SchemaValue] = [:]
            var merged: [String: SchemaValue] = [:]
            for (key, value) in mapping {
                if key.string == "<<" {
                    let sources = value.sequence.map { Array($0) } ?? [value]
                    for source in sources {
                        merged.merge(Self(node: source).object ?? [:]) { first, _ in first }
                    }
                } else {
                    result[key.string ?? ""] = Self(node: value)
                }
            }
            self = .object(result.merging(merged) { own, _ in own })
        } else if let sequence = node.sequence {
            self = .array(sequence.map(Self.init(node:)))
        } else if let scalar = node.scalar {
            self = Self(scalar: scalar)
        } else {
            self = .null
        }
    }

    private init(scalar: Node.Scalar) {
        guard scalar.style == .plain || scalar.style == .any else {
            self = .string(scalar.string)
            return
        }
        if NSNull.construct(from: scalar) != nil {
            self = .null
        } else if ["true", "True", "TRUE"].contains(scalar.string) {
            self = .bool(true)
        } else if ["false", "False", "FALSE"].contains(scalar.string) {
            self = .bool(false)
        } else if let value = Int.construct(from: scalar) {
            self = .int(value)
        } else if let value = Double.construct(from: scalar), value.isFinite {
            self = .double(value)
        } else {
            self = .string(scalar.string)
        }
    }
}

extension SchemaValue: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral
{
    init(nilLiteral: ()) { self = .null }
    init(booleanLiteral value: Bool) { self = .bool(value) }
    init(integerLiteral value: Int) { self = .int(value) }
    init(stringLiteral value: String) { self = .string(value) }
    init(arrayLiteral elements: SchemaValue...) { self = .array(elements) }
    init(dictionaryLiteral elements: (String, SchemaValue)...) {
        self = .object(Dictionary(elements) { _, last in last })
    }
}
