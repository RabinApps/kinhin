import Foundation

/// What a script says about itself: its text, its shebang, its extension and the commands it calls. The folder
/// case is `ProjectToolchainDetector`'s, so this is the analyzer's only shell reading.
extension TaskAnalyzer {
    // MARK: - A script

    /// The script's text, refusing what cannot be inlined: a binary file, a file over the cap, or one that is not
    /// UTF-8.
    static func scriptText(at url: URL) throws -> String {
        // A file whose size cannot be read is not refused here: the read below reports the real error.
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
        if let size, size > maxScriptBytes {
            throw TaskError.unsupportedSource(url, "the file is larger than \(maxScriptBytes / 1_024) KiB")
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw TaskError.unreadableSource(url, error.localizedDescription)
        }
        guard !data.contains(0) else { throw TaskError.unsupportedSource(url, "the file is binary") }
        guard let text = String(data: data, encoding: .utf8) else {
            throw TaskError.unsupportedSource(url, "the file is not UTF-8 text")
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TaskError.unsupportedSource(url, "the file is empty")
        }
        return text
    }

    struct ScriptFacts: Equatable {
        var language: String?
        /// Every command the script names, in order, whatever the catalog says about it.
        var commands: [String] = []
        /// The commands in `commands` that a catalog tool provides.
        var tools: [TaskAnalysis.Tool] = []
    }

    /// What a script says about itself: its shebang, its extension (the caller adds that), and the commands it calls.
    static func scriptFacts(_ text: String) -> ScriptFacts {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        var language: String?
        if let shebang = lines.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
            shebang.hasPrefix("#!")
        {
            let trimmed = shebang.trimmingCharacters(in: .whitespaces)
            if let interpreter = interpreter(of: trimmed) {
                language = languagesByInterpreter[interpreter]
            }
        }
        var commands: [String] = []
        var tools: [TaskAnalysis.Tool] = []
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            for segment in segments(of: trimmed) {
                guard let name = command(in: segment), !commands.contains(name) else { continue }
                commands.append(name)
                if let tool = catalogTool(command: name, source: "the script calls \(name)") {
                    tools.append(tool)
                }
            }
        }
        return ScriptFacts(language: language, commands: commands, tools: tools)
    }

    /// The commands a script names, catalog tool or not. The check probes these, so a script that calls `jq` or
    /// `docker` reports the tool that broke the run, not only the tools the catalog knows.
    static func commands(in script: String) -> [String] {
        scriptFacts(script).commands
    }

    /// One shell line cut at `&&`, `||`, `;` and `|`, so `npm ci && jq .` names both. A separator inside quotes is
    /// text, not a separator.
    static func segments(of line: String) -> [String] {
        var segments: [String] = []
        var current = ""
        var quote: Character?
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            let next = line.index(after: index)
            if let open = quote {
                if character == open { quote = nil }
                current.append(character)
                index = next
                continue
            }
            if character == "'" || character == "\"" {
                quote = character
                current.append(character)
                index = next
                continue
            }
            let pair = line[index..<line.endIndex].prefix(2)
            if character == ";" || character == "|" || pair == "&&" || pair == "||" {
                segments.append(current)
                current = ""
                index = line.index(index, offsetBy: pair == "&&" || pair == "||" ? 2 : 1)
                continue
            }
            current.append(character)
            index = next
        }
        segments.append(current)
        return segments
    }

    /// The first command of one shell segment, past a `NAME=value` prefix and the wrappers that take a command.
    static func command(in line: String) -> String? {
        var tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = tokens.first {
            if first.contains("="), !first.hasPrefix("=") {
                tokens.removeFirst()
                continue
            }
            if ["sudo", "env", "time", "nohup", "command", "exec", "xcrun"].contains(first) {
                tokens.removeFirst()
                continue
            }
            break
        }
        guard let first = tokens.first else { return nil }
        // `npm ci && npm test` names npm once; the punctuation after a command is not part of its name.
        let name = (first.contains("/") ? URL(fileURLWithPath: first).lastPathComponent : first)
            .trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
            .trimmingCharacters(in: CharacterSet(charactersIn: ";&|()"))
        guard !name.isEmpty, !shellKeywords.contains(name) else { return nil }
        return name
    }

    static func interpreter(of shebang: String) -> String? {
        var parts = shebang.dropFirst(2).split(whereSeparator: \.isWhitespace).map(String.init)
        if parts.first == "/usr/bin/env" || parts.first == "env" { parts.removeFirst() }
        // `#!/usr/bin/env -S python3 -u` and `#!/bin/sh -e`: flags are not the interpreter.
        parts.removeAll { $0.hasPrefix("-") }
        guard let first = parts.first else { return nil }
        return URL(fileURLWithPath: first).lastPathComponent
    }

    /// Words a shell reads as syntax, not as a program: `if`, `then` and `fi` start no tool, and the check must not
    /// report them missing.
    static let shellKeywords: Set<String> = [
        "if", "then", "else", "elif", "fi", "for", "while", "until", "select", "do", "done", "case", "esac", "in",
        "function", "{", "}", "!", "[[", "]]",
    ]

    static let languagesByExtension: [String: String] = [
        "sh": "Shell", "bash": "Shell", "zsh": "Shell", "py": "Python", "js": "JavaScript",
        "mjs": "JavaScript", "cjs": "JavaScript", "ts": "TypeScript", "tsx": "TypeScript",
        "jsx": "JavaScript", "rb": "Ruby", "go": "Go", "rs": "Rust", "swift": "Swift", "java": "Java",
        "kt": "Kotlin", "kts": "Kotlin", "php": "PHP", "lua": "Lua", "pl": "Perl", "ex": "Elixir",
        "exs": "Elixir", "cs": "C#", "dart": "Dart", "tf": "Terraform", "jl": "Julia", "scala": "Scala",
        "clj": "Clojure", "zig": "Zig",
    ]

    static let languagesByInterpreter: [String: String] = [
        "python": "Python", "python3": "Python", "node": "JavaScript", "deno": "TypeScript", "bun": "JavaScript",
        "bash": "Shell", "sh": "Shell", "zsh": "Shell", "ruby": "Ruby", "swift": "Swift", "lua": "Lua",
        "php": "PHP", "julia": "Julia", "perl": "Perl",
    ]
}
