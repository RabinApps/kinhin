import Foundation

/// A failure the service reported: what to act on (`code`) and what to show (`message`).
public struct RecipeServiceFailure: Sendable, Equatable {
    /// The contract's error codes. A code this version doesn't know is read by its HTTP status.
    public enum Code: String, Sendable, CaseIterable {
        case invalidRequest = "INVALID_REQUEST"
        case hashMismatch = "HASH_MISMATCH"
        case unauthenticated = "UNAUTHENTICATED"
        case forbidden = "FORBIDDEN"
        case notFound = "NOT_FOUND"
        case methodNotAllowed = "METHOD_NOT_ALLOWED"
        case versionConflict = "VERSION_CONFLICT"
        case missingChunks = "MISSING_CHUNKS"
        case storageFull = "STORAGE_FULL"
        case recipeLimit = "RECIPE_LIMIT"
        case payloadTooLarge = "PAYLOAD_TOO_LARGE"
        case invalidRecipe = "INVALID_RECIPE"
        case invalidImage = "INVALID_IMAGE"
        case internalError = "INTERNAL_ERROR"
        case storageUnavailable = "STORAGE_UNAVAILABLE"
        case signInUnavailable = "SIGN_IN_UNAVAILABLE"

        init(status: Int) {
            switch status {
            case 401: self = .unauthenticated
            case 403: self = .forbidden
            case 404: self = .notFound
            case 405: self = .methodNotAllowed
            case 413: self = .payloadTooLarge
            case 422: self = .invalidRecipe
            case 503: self = .storageUnavailable
            // 409 too: which of its codes it is decides what a client does, and the status alone doesn't say.
            case 400..<500: self = .invalidRequest
            default: self = .internalError
            }
        }
    }

    public let code: Code
    public let status: Int
    public let message: String
    /// The newest version the service has, with `versionConflict`; 0 when the recipe was deleted.
    public let latestVersion: Int?
    /// The chunks the service doesn't have, with `missingChunks`.
    let missing: [String]

    private struct Envelope: Decodable {
        struct Failure: Decodable {
            let code: String
            let message: String?
            let details: Details?
        }
        struct Details: Decodable {
            let latestVersion: Int?
            let missing: [String]?

            enum CodingKeys: String, CodingKey { case latestVersion, missing }

            init(from decoder: Decoder) throws {
                // Details are free-form apart from these, so an unexpected shape is no reason to lose the message.
                let container = try? decoder.container(keyedBy: CodingKeys.self)  // no object: no version
                latestVersion = try? container?.decodeIfPresent(Int.self, forKey: .latestVersion)  // not a number: none
                missing = try? container?.decodeIfPresent([String].self, forKey: .missing)  // no list: none
            }
        }
        let error: Failure
    }

    /// The most of a server's message that is shown.
    private static let messageLimit = 400

    init(status: Int, body: Data) {
        // A proxy or a crashed server answers in its own words: then only the status is known.
        let failure = try? JSONDecoder().decode(Envelope.self, from: body).error
        self.status = status
        code = failure.flatMap { Code(rawValue: $0.code) } ?? Code(status: status)
        latestVersion = failure?.details?.latestVersion
        missing = failure?.details?.missing ?? []
        let said = TerminalText.sanitize(LogRedactor.head(failure?.message ?? "", limit: Self.messageLimit))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        message = said.isEmpty ? "The server answered with status \(status)." : said
    }

    /// The server's message, and what to do about it where the code says.
    var explanation: String {
        guard let advice else { return message }
        return message + (message.last.map { ".!?".contains($0) } == true ? " " : ". ") + advice
    }

    private var advice: String? {
        switch code {
        case .unauthenticated: return "Sign in again with: kinhin recipe login"
        case .notFound: return "Check the name with: kinhin recipe list"
        case .recipeLimit: return "Delete one you no longer need with: kinhin recipe delete NAME"
        case .storageFull:
            return "Make room by deleting a finished image nobody needs with: kinhin recipe delete NAME --image"
        case .payloadTooLarge: return "Shorten the setup script."
        case .internalError, .storageUnavailable, .signInUnavailable: return "Try again later."
        case .invalidRequest, .hashMismatch, .forbidden, .methodNotAllowed, .versionConflict, .invalidRecipe,
            .invalidImage, .missingChunks:
            return nil
        }
    }
}
