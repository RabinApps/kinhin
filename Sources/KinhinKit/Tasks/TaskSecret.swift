import Foundation

/// One entry of a task's `secrets:`: the Keychain item the value is read from, and whether the run also gets the
/// value as an environment variable (`env: true`). The value itself is never in the config file.
///
/// In YAML a secret is written either as the Keychain item name alone (`API_TOKEN: report-token`, file only) or as a
/// mapping with `keychain:` and an optional `env:` (`DATABASE_URL: {keychain: db-url, env: true}`).
public struct TaskSecret: Codable, Sendable, Equatable {
    /// The Keychain item name, stored with `kinhin task set-secret`.
    public var keychain: String
    /// Also export the value as the variable the entry is named after, for programs that read `process.env`.
    /// The owner-only file under `$KINHIN_SECRETS_DIR` is written either way. The config refuses this under
    /// `isolation: shared` and `isolation: none`, where another job of your user can read the environment.
    public var env: Bool

    public init(keychain: String, env: Bool = false) {
        self.keychain = keychain
        self.env = env
    }

    private enum CodingKeys: String, CodingKey {
        case keychain, env
    }

    /// Any key in the mapping, so an unknown one is refused instead of silently ignored.
    private struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int?

        init?(stringValue: String) {
            self.stringValue = stringValue
            intValue = nil
        }

        init?(intValue: Int) {
            stringValue = String(intValue)
            self.intValue = intValue
        }
    }

    public init(from decoder: Decoder) throws {
        // A plain string is the shorthand form; when it is not one, the mapping form below reports the real error.
        if let single = try? decoder.singleValueContainer(), let item = try? single.decode(String.self) {
            keychain = item
            env = false
            return
        }
        let fields = try decoder.container(keyedBy: AnyKey.self)
        let unknown = fields.allKeys.map(\.stringValue).sorted().first { CodingKeys(rawValue: $0) == nil }
        if let unknown, let key = AnyKey(stringValue: unknown) {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: fields.codingPath + [key],
                    debugDescription: "unknown key '\(unknown)': use keychain and env"))
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keychain = try container.decode(String.self, forKey: .keychain)
        env = try container.decodeIfPresent(Bool.self, forKey: .env) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        if env {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(keychain, forKey: .keychain)
            try container.encode(true, forKey: .env)
        } else {
            var container = encoder.singleValueContainer()
            try container.encode(keychain)
        }
    }
}
