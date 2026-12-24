import Foundation

/// The protocol: one question and one answer, each a line of JSON. The client is
/// crates/kinhin-features/src/sandbox/helper.rs.
enum Rpc {
    static let version = 1
    /// Of the helper itself, for people.
    static let helperVersion = "1.0"

    struct Refusal: Error, Encodable, Equatable {
        /// The same in every version.
        let code: String
        /// For people.
        let message: String
    }

    private struct Envelope: Decodable {
        let `protocol`: Int
        let id: Int
        let method: String
    }

    private struct Question<Parameters: Decodable>: Decodable {
        let params: Parameters
    }

    private struct Answer<Result: Encodable>: Encodable {
        var `protocol` = Rpc.version
        let id: Int
        var result: Result?
        var error: Refusal?
    }

    private struct Pong: Encodable {
        let version: String
    }

    private struct Marks: Decodable {
        let readable: String
        let unreadable: String
        let end: Bool
    }

    static func answer(to line: Data) -> Data {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: line) else {  // the answer says so
            return refuse(0, Refusal(code: "invalidRequest", message: "this is not a question of the protocol"))
        }
        guard envelope.protocol == version else {
            let message = "this helper speaks version \(version) of the protocol, not \(envelope.protocol)"
            return refuse(envelope.id, Refusal(code: "otherProtocol", message: message))
        }
        do throws(Refusal) {
            switch envelope.method {
            case "ping":
                return encode(Answer(id: envelope.id, result: Pong(version: helperVersion)))
            case "sandbox.check":
                let marks = try parameters(Marks.self, of: line)
                let run = try RunProcesses(readable: marks.readable, unreadable: marks.unreadable)
                return encode(Answer(id: envelope.id, result: marks.end ? run.end() : run.look()))
            default:
                throw Refusal(code: "unknownMethod", message: "there is no method \(envelope.method)")
            }
        } catch {
            return refuse(envelope.id, error)
        }
    }

    private static func parameters<Parameters: Decodable>(
        _: Parameters.Type, of line: Data
    ) throws(Refusal) -> Parameters {
        do {
            return try JSONDecoder().decode(Question<Parameters>.self, from: line).params
        } catch {
            throw Refusal(code: "invalidParameters", message: "the parameters do not fit the method")
        }
    }

    private static func refuse(_ id: Int, _ refusal: Refusal) -> Data {
        encode(Answer<Pong>(id: id, error: refusal))
    }

    private static func encode(_ answer: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Numbers, texts and lists of them always encode. An empty answer would be an error for the client.
        return ((try? encoder.encode(answer)) ?? Data()) + Data("\n".utf8)
    }
}
