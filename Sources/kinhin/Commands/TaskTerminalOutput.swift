import Foundation
import KinhinKit
import Synchronization

/// Task output on its way to stdout. A task chooses its bytes, so on a terminal they are sanitized; a pipe or a file
/// gets them as they are.
final class TaskTerminalOutput: Sendable {
    private let terminal: Bool
    private let write: @Sendable (String) -> Void
    private let sanitizer = Mutex(TerminalSanitizer())

    init(
        terminal: Bool = isatty(STDOUT_FILENO) != 0,
        write: @escaping @Sendable (String) -> Void = { FileHandle.standardOutput.write(Data($0.utf8)) }
    ) {
        self.terminal = terminal
        self.write = write
    }

    func append(_ chunk: String) {
        write(terminal ? sanitizer.withLock { $0.append(chunk) } : chunk)
    }

    /// Call when the output has ended.
    func finish() {
        guard terminal else { return }
        let rest = sanitizer.withLock { $0.finish() }
        if !rest.isEmpty { write(rest) }
    }

    /// `text`, whole, as it may be printed.
    static func display(_ text: String, terminal: Bool = isatty(STDOUT_FILENO) != 0) -> String {
        guard terminal else { return text }
        var sanitizer = TerminalSanitizer()
        return sanitizer.append(text) + sanitizer.finish()
    }
}
