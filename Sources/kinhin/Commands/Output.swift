import Foundation
import KinhinKit

/// Shadows `Swift.print` for the whole CLI: everything kinhin prints may carry text a forge, a runner or a model wrote
/// (job and branch names, error bodies, log lines), so it passes through `TerminalText` and cannot drive the terminal
/// (escape sequences, titles, clipboard writes, bidi overrides). A screen clear or similar goes through `printRaw`.
func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {
    let text = items.map { "\($0)" }.joined(separator: separator)
    Swift.print(TerminalText.sanitize(text), terminator: terminator)
}

/// Prints control sequences kinhin itself chose (clear screen). Never pass forge or model text.
func printRaw(_ text: String, terminator: String = "\n") {
    Swift.print(text, terminator: terminator)
}

/// Writes to stderr, keeping stdout clean for machine-readable output. Sanitized like `print`.
func printError(_ message: String) {
    FileHandle.standardError.write(Data((TerminalText.sanitize(message) + "\n").utf8))
}

/// A non-fatal problem. Goes to stderr so `--json` output stays parseable.
func warn(_ message: String) {
    printError("warning: \(message)")
}

/// Ends the process with `code`. Under `--json` the failure is the
/// `ErrorDocument` on stdout; otherwise `kinhin: <message>` on stderr.
func fail(_ message: String, exit code: CLIExit = .general) -> Never {
    ErrorReporter.report(message, code: code)
    exit(code.rawValue)
}

/// Ends the process for a thrown error, with an exit code matching its kind.
func fail(_ error: Error) -> Never {
    fail(error.localizedDescription, exit: CLIExit(error))
}
