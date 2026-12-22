import Foundation

/// The read → edit → validate → write cycle every config editor shares:
/// the edited text is written only when the whole file still passes
/// `ConfigLoader.parse` (the engine's own validation), so a bad edit never
/// lands on disk.
enum ConfigFileEdit {
    /// Applies `edit` to the file's text and writes the result if it
    /// validates, keeping the file's line endings (`YAMLText.editing`).
    /// Returns the written text.
    @discardableResult
    static func apply(to url: URL, host: HostFacts, _ edit: (String) throws -> String) throws -> String {
        let updated = try YAMLText.editing(read(url), edit)
        try validate(updated, host: host)
        try updated.write(toFile: url.path, atomically: true, encoding: .utf8)
        return updated
    }

    /// The file's text; `notFound` when there is no file.
    static func read(_ url: URL) throws -> String {
        guard FileManager.default.fileExists(atPath: url.path) else { throw ConfigEditError.notFound(url.path) }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Throws `validation` (with the loader's message) when `yaml` isn't a
    /// config the engine would accept.
    static func validate(_ yaml: String, host: HostFacts) throws {
        do {
            _ = try ConfigLoader.parse(yaml, host: host)
        } catch {
            throw ConfigEditError.validation(error.localizedDescription)
        }
    }
}

/// Line-level YAML helpers for the editors' text surgery (they edit text,
/// not a re-serialized document, so the user's comments survive).
enum YAMLText {
    /// Runs a line-level edit on `yaml` with LF endings, so lines split on "\n" carry no "\r", and gives a CRLF
    /// file CRLF endings back. A file counts as CRLF when most of its line breaks are; an LF file goes through
    /// untouched, and an edit that changes nothing returns `yaml` as it was.
    static func editing(_ yaml: String, _ edit: (String) throws -> String) rethrows -> String {
        // Foundation's split works on UTF-16 units; to Swift's `String`, "\r\n" is one character.
        let breaks = yaml.components(separatedBy: "\n").count - 1
        let crlf = yaml.components(separatedBy: "\r\n").count - 1
        guard crlf * 2 > breaks else { return try edit(yaml) }
        let plain = yaml.replacingOccurrences(of: "\r\n", with: "\n")
        let edited = try edit(plain)
        guard edited != plain else { return yaml }
        // An edit may return text that already has CRLF endings; those must not become "\r\r\n".
        return edited.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
    }

    /// A mapping key at column 0 (`key:` or `key: value`) — not a comment,
    /// list item or indented line.
    static func isTopLevelKey(_ line: String) -> Bool {
        guard let first = line.first, first != " ", first != "\t", first != "#", first != "-" else { return false }
        return line.contains(":")
    }

    /// Whether the line opens the top-level block section `name:`, with or without a trailing comment.
    static func isSectionHeader(_ line: String, _ name: String) -> Bool {
        guard isTopLevelKey(line), line.hasPrefix("\(name):") else { return false }
        let rest = line.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty || rest.hasPrefix("#")
    }

    /// Leading spaces.
    static func indent(of line: String) -> Int {
        line.count - line.drop(while: { $0 == " " }).count
    }

    /// A double-quoted scalar that reads back as `value`: `\` and `"` are escaped, and so are line breaks and other
    /// control characters, which YAML would otherwise fold into spaces or refuse.
    static func quoted(_ value: String) -> String {
        var result = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\": result += "\\\\"
            case "\"": result += "\\\""
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            default:
                switch scalar.value {
                case 0..<0x20, 0x7F...0x9F, 0x2028, 0x2029, 0xFEFF:
                    let hex = String(scalar.value, radix: 16)
                    result += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
                default: result.unicodeScalars.append(scalar)
                }
            }
        }
        return result + "\""
    }

    /// Drops trailing blank lines, so appending a section doesn't pile up
    /// separators on repeated edits.
    static func trimTrailingBlankLines(_ lines: inout [String]) {
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
    }
}
