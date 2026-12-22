import Foundation
import Yams

/// Writes one `toolchains:` block of the config, wherever it sits, and leaves every other line alone (the section
/// editors rewrite their whole section, which would drop the comments in it).
enum ToolchainsConfigEditor {
    /// One step from the top of the file down to the mapping that holds `toolchains:`.
    enum Step: Equatable {
        case key(String)
        /// The entry of a list whose `name:` is this (`images:`).
        case named(String)
    }

    static func set(_ toolchains: KinhinConfig.ToolchainsConfig, at path: [Step], in yaml: String) throws -> String {
        let root: Node?
        do {
            root = try Yams.compose(yaml: yaml)
        } catch {
            throw ConfigEditError.yamlParse(error.localizedDescription)
        }
        guard var parent = root, parent.mapping != nil else {
            throw ConfigEditError.yamlParse("top level must be a mapping")
        }
        var parentKey: Node?
        for step in path {
            switch step {
            case .key(let name):
                guard let pair = parent.mapping?.first(where: { $0.key.string == name }) else {
                    throw ConfigEditError.unsupported("config.yaml has no '\(name):' to add toolchains to")
                }
                (parentKey, parent) = (pair.key, pair.value)
            case .named(let name):
                guard let item = parent.sequence?.first(where: { $0.mapping?["name"]?.string == name }) else {
                    throw ConfigEditError.unsupported("config.yaml has no entry named '\(name)'")
                }
                (parentKey, parent) = (nil, item)
            }
        }

        var lines = yaml.components(separatedBy: "\n")
        if let key = parent.mapping?.first(where: { $0.key.string == "toolchains" })?.key, let mark = key.mark {
            replaceBlock(toolchains, keyLine: mark.line - 1, column: mark.column - 1, in: &lines)
        } else if path.isEmpty {
            YAMLText.trimTrailingBlankLines(&lines)
            lines += toolchains.yamlLines(indent: "")
        } else {
            try insertBlock(toolchains, into: parent, key: parentKey, in: &lines)
        }
        return lines.joined(separator: "\n")
    }

    /// The first line at or after `start` that holds content indented less than `column` (or the end of the file),
    /// moved back over the blank and comment lines before it.
    private static func blockEnd(from start: Int, below column: Int, in lines: [String]) -> Int {
        func isContent(_ line: String) -> Bool {
            let text = line.trimmingCharacters(in: .whitespaces)
            return !text.isEmpty && !text.hasPrefix("#")
        }
        var end = start
        while end < lines.count, !isContent(lines[end]) || YAMLText.indent(of: lines[end]) >= column { end += 1 }
        while end > start, !isContent(lines[end - 1]) { end -= 1 }
        return end
    }

    private static func replaceBlock(
        _ toolchains: KinhinConfig.ToolchainsConfig, keyLine: Int, column: Int, in lines: inout [String]
    ) {
        let end = blockEnd(from: keyLine + 1, below: column + 1, in: lines)
        var block = toolchains.yamlLines(indent: String(repeating: " ", count: column))
        // A bare header (with or without a comment) stays as written; anything else keeps what precedes the key on its
        // line ("- " when it opens a list entry).
        let afterKey = lines[keyLine].dropFirst(column).drop { $0 != ":" }.dropFirst()
        let value = afterKey.trimmingCharacters(in: .whitespaces)
        block[0] =
            value.isEmpty || value.hasPrefix("#")
            ? lines[keyLine] : String(lines[keyLine].prefix(column)) + block[0].dropFirst(column)
        lines.replaceSubrange(keyLine..<end, with: block)
    }

    private static func insertBlock(
        _ toolchains: KinhinConfig.ToolchainsConfig, into parent: Node, key: Node?, in lines: inout [String]
    ) throws {
        let flow = ConfigEditError.unsupported(
            "the section is written on one line; spread it over several lines, then run this again")
        // `name: {}`, as the editors write a pool that sets nothing, and a bare `name:`.
        if parent.mapping?.isEmpty ?? true {
            guard let mark = key?.mark else { throw flow }
            let index = mark.line - 1
            let line = lines[index]
            guard let colon = line.dropFirst(mark.column - 1).firstIndex(of: ":") else { throw flow }
            let rest = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            let comment = rest.firstIndex(of: "#").map { " " + rest[$0...] } ?? ""
            let value = rest.prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces)
            guard ["", "{}", "~", "null"].contains(value) else { throw flow }
            lines[index] = String(line[...colon]) + comment
            lines.insert(
                contentsOf: toolchains.yamlLines(indent: String(repeating: " ", count: mark.column + 1)), at: index + 1)
            return
        }
        guard let start = parent.mark, let first = parent.mapping?.first?.key.mark else { throw flow }
        guard !lines[start.line - 1].dropFirst(start.column - 1).hasPrefix("{") else { throw flow }
        let column = first.column - 1
        let end = blockEnd(from: first.line, below: column, in: lines)
        lines.insert(contentsOf: toolchains.yamlLines(indent: String(repeating: " ", count: column)), at: end)
    }
}
