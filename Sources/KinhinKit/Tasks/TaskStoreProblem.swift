import Foundation

/// Why a task store or secret store operation failed. The English description is for the CLI; the app localizes it.
public enum TaskStoreProblem: Codable, Equatable, Sendable {
    case writeFailed(file: String, detail: String)
    case keychainReadFailed(item: String, detail: String)
    case tokenFileReadFailed(item: String, detail: String)
    case keychainDeleteFailed(item: String, detail: String)
    case keychainStoreFailed(item: String, detail: String)

    public var englishDescription: String {
        switch self {
        case .writeFailed(let file, let detail): return "could not write \(file): \(detail)"
        case .keychainReadFailed(let item, let detail): return "could not read Keychain item '\(item)': \(detail)"
        case .tokenFileReadFailed(let item, let detail):
            return "could not read '\(item)' from the token file: \(detail)"
        case .keychainDeleteFailed(let item, let detail): return "could not delete Keychain item '\(item)': \(detail)"
        case .keychainStoreFailed(let item, let detail): return "could not store Keychain item '\(item)': \(detail)"
        }
    }

    /// Redacts system detail that could echo a secret.
    public func redacted() -> TaskStoreProblem {
        func clean(_ detail: String) -> String { LogRedactor.redact(detail) }
        switch self {
        case .writeFailed(let file, let detail): return .writeFailed(file: file, detail: clean(detail))
        case .keychainReadFailed(let item, let detail):
            return .keychainReadFailed(item: item, detail: clean(detail))
        case .tokenFileReadFailed(let item, let detail):
            return .tokenFileReadFailed(item: item, detail: clean(detail))
        case .keychainDeleteFailed(let item, let detail):
            return .keychainDeleteFailed(item: item, detail: clean(detail))
        case .keychainStoreFailed(let item, let detail):
            return .keychainStoreFailed(item: item, detail: clean(detail))
        }
    }
}
