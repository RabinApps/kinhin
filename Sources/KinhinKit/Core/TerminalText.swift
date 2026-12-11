/// Text written by a forge, a model or a runner (a job or branch name, an error body, a log line) made safe to print
/// on the user's terminal and to hand to an agent: no escape sequences (colours, titles, hyperlinks, clipboard writes),
/// no C0 or C1 control characters apart from line breaks and tabs, no DEL, bidirectional overrides or line separators.
/// Ordinary Unicode (CJK, emoji, joiners) is kept.
public enum TerminalText {
    public static func sanitize(_ text: String) -> String {
        var sanitizer = TerminalSanitizer(keepingColors: false, keepingCarriageReturn: false)
        return sanitizer.append(text) + sanitizer.finish()
    }
}
