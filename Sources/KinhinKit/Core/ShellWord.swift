import Foundation

/// Quotes values for a shell. Every script and command kinhin writes goes through here, so there is one place to
/// change and test.
public enum ShellWord {
    /// One word of a command kinhin prints for the user (or their agent) to run: `value` as it is when the shell takes
    /// it literally, else single-quoted. A workflow or file name comes from the repository, so printed bare, `CI$(…)`
    /// would run when the suggested command does.
    public static func quoted(_ value: String) -> String {
        let isPlain = !value.isEmpty && value.unicodeScalars.allSatisfy(isPlain)
        return isPlain ? value : singleQuoted(value)
    }

    /// `value` in single quotes: a quote, space or `$(…)` in it stays part of one literal word.
    static func singleQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// `value` for use inside a double-quoted shell string (an `echo "…"` message): `$`, a backtick, `"` and `\`
    /// are escaped so nothing in it expands. Single quotes do not protect a value there, so `singleQuoted` is not
    /// enough inside double quotes.
    static func doubleQuoteSafe(_ value: String) -> String {
        var out = ""
        for character in value {
            if "\\\"$`".contains(character) { out.append("\\") }
            out.append(character)
        }
        return out
    }

    private static func isPlain(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "a"..."z", "A"..."Z", "0"..."9", "_", "-", ".", "/", "@", ":", "+", ",": return true
        default: return false
        }
    }
}
