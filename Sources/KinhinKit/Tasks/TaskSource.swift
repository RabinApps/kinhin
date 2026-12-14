import Foundation

/// The file or folder a task is built from: what a user picks in the New Task sheet or names on the command line.
/// Only `TaskAnalyzer` reads it. A task keeps no host path, because a runner VM cannot see this Mac.
public struct TaskSource: Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case file
        case folder
    }

    public var url: URL
    public var kind: Kind

    public init(url: URL, kind: Kind) {
        self.url = url
        self.kind = kind
    }

    /// The source at `url`, telling a file from a folder. Throws when there is nothing readable there.
    public static func inspect(_ url: URL) throws -> TaskSource {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw TaskError.unreadableSource(url, "there is no file or folder there")
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw TaskError.unreadableSource(url, "kinhin cannot read it")
        }
        return TaskSource(url: url, kind: isDirectory.boolValue ? .folder : .file)
    }

    /// A task name made from the source: its name without the extension, with anything outside `A-Z a-z 0-9 . _ -`
    /// replaced by `-` (the characters a task name accepts).
    public var suggestedName: String {
        let base = kind == .file ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
        var name = ""
        for character in base {
            name += character.isLetter || character.isNumber || "._-".contains(character) ? String(character) : "-"
        }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: "-._"))
        return name.isEmpty ? "task" : name
    }
}
