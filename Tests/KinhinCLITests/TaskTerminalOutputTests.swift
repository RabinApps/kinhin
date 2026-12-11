import KinhinKit
import XCTest

@testable import kinhin

final class TaskTerminalOutputTests: XCTestCase {
    private let hostile = "ok\u{1B}]52;c;ZXZpbA==\u{07}\u{1B}[2J\n"

    func testATerminalGetsSanitizedOutputAndAPipeGetsItAsItIs() {
        for (terminal, expected) in [(true, "ok\n"), (false, hostile)] {
            let written = Written()
            let output = TaskTerminalOutput(terminal: terminal, write: { written.add($0) })
            for scalar in hostile.unicodeScalars { output.append(String(scalar)) }
            output.finish()
            XCTAssertEqual(written.text, expected)
            XCTAssertEqual(TaskTerminalOutput.display(hostile, terminal: terminal), expected)
        }
    }

    private final class Written: @unchecked Sendable {
        private let lock = NSLock()
        private var stored = ""
        var text: String { lock.withLock { stored } }
        func add(_ chunk: String) { lock.withLock { stored += chunk } }
    }
}
