import Foundation

/// One secret a task names that could not be read when the run started.
public struct TaskMissingSecret: Codable, Equatable, Sendable {
    /// The environment variable name from `secrets:`.
    public var env: String
    /// The Keychain item name from `secrets:`.
    public var item: String
    /// Why reading the item failed, when the store returned an error instead of "not found".
    public var detail: String?

    public init(env: String, item: String, detail: String? = nil) {
        self.env = env
        self.item = item
        self.detail = detail
    }

    public var englishDescription: String {
        if let detail { return "\(env) (\(item)): \(detail)" }
        return "\(env) (\(item))"
    }

    public func redacted() -> TaskMissingSecret {
        TaskMissingSecret(env: env, item: item, detail: detail.map(LogRedactor.redact))
    }
}
