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
        var tools: [TaskAnalysis.Tool]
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
        var tools: [TaskAnalysis.Tool] = []
        var seen: Set<String> = []
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#"), let name = command(in: trimmed) else { continue }
            guard seen.insert(name).inserted else { continue }
            let source = "the script calls \(name)"
            if let tool = catalogTool(command: name, source: source) {
                tools.append(tool)
            }
        }
        return ScriptFacts(language: language, tools: tools)
    }

    /// The commands a script calls that a catalog tool provides. Used to check a saved task, whose script the
    /// analyzer never saw.
    public static func toolCommands(in script: String) -> [String] {
        scriptFacts(script).tools.map(\.command)
    }

    /// The first command of one shell line, past `sudo`, `env`, `time` and `NAME=value` prefixes.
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
        let name = (first.contains("/") ? URL(fileURLWithPath: first).lastPathComponent : first)
            .trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        return name.isEmpty ? nil : name
    }

    static func interpreter(of shebang: String) -> String? {
        var parts = shebang.dropFirst(2).split(whereSeparator: \.isWhitespace).map(String.init)
        if parts.first == "/usr/bin/env" || parts.first == "env" { parts.removeFirst() }
        // `#!/usr/bin/env -S python3 -u` and `#!/bin/sh -e`: flags are not the interpreter.
        parts.removeAll { $0.hasPrefix("-") }
        guard let first = parts.first else { return nil }
        return URL(fileURLWithPath: first).lastPathComponent
    }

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
