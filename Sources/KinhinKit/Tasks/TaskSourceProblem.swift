import Foundation

/// Why a picked file or folder cannot become a task. The English description is for the CLI; the app localizes it.
public enum TaskSourceProblem: Codable, Equatable, Sendable {
    /// Nothing exists at the path.
    case missing
    /// The path exists but kinhin cannot read it.
    case notReadable
    /// Reading the file failed; the associated value is the system error text.
    case readFailed(detail: String)
    /// The file is larger than the analyzer's inlined-script cap.
    case tooLarge(kib: Int)
    /// The file contains NUL bytes.
    case binary
    /// The file is not UTF-8 text.
    case notUTF8
    /// The file has no content besides whitespace.
    case empty

    public var englishDescription: String {
        switch self {
        case .missing: return "there is no file or folder there"
        case .notReadable: return "kinhin cannot read it"
        case .readFailed(let detail): return detail
        case .tooLarge(let kib): return "the file is larger than \(kib) KiB"
        case .binary: return "the file is binary"
        case .notUTF8: return "the file is not UTF-8 text"
        case .empty: return "the file is empty"
        }
    }

    /// Redacts system detail that could echo a secret.
    public func redacted() -> TaskSourceProblem {
        switch self {
        case .readFailed(let detail): return .readFailed(detail: LogRedactor.redact(detail))
        default: return self
        }
    }
}
