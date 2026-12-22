/// One word of a shell command kinhin prints for the user (or their agent) to run. A workflow or file name comes from
/// the repository, so printed bare, `CI$(…)` would run when the suggested command does.
public enum ShellWord {
    /// `value` as it is when the shell takes it literally, else single-quoted.
    public static func quoted(_ value: String) -> String {
        let isPlain = !value.isEmpty && value.unicodeScalars.allSatisfy(isPlain)
        return isPlain ? value : RunnerBootstrap.shellQuote(value)
    }

    private static func isPlain(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "a"..."z", "A"..."Z", "0"..."9", "_", "-", ".", "/", "@", ":", "+", ",": return true
        default: return false
        }
    }
}
