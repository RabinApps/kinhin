import XCTest

@testable import KinhinKit

/// The real runner over `/bin/sh`. That `sudo` can ask for a password needs a terminal, which a test run lacks.
final class TerminalCommandTests: XCTestCase {
    func testReturnsTheExitStatus() throws {
        XCTAssertEqual(try TerminalCommand().run(["/bin/sh", "-c", "exit 0"]), 0)
        XCTAssertEqual(try TerminalCommand().run(["/bin/sh", "-c", "exit 7"]), 7)
        XCTAssertEqual(try TerminalCommand().run(["/bin/sh", "-c", "exit 200"]), 200)
    }

    func testArgumentsArriveUnchanged() throws {
        XCTAssertEqual(
            try TerminalCommand().run(["/bin/sh", "-c", "[ \"$1\" = 'a b $HOME' ]", "sh", "a b $HOME"]), 0)
    }

    func testAChildEndedByASignalIsAFailure() throws {
        XCTAssertEqual(try TerminalCommand().run(["/bin/sh", "-c", "kill -TERM $$"]), 128 + SIGTERM)
    }

    /// `Process` starts a child in a group of its own, which stops it when it reads from the terminal.
    func testTheChildStaysInThisProcessGroup() throws {
        XCTAssertEqual(
            try TerminalCommand().run([
                "/bin/sh", "-c", "[ \"$(ps -o pgid= -p $$ | tr -d ' ')\" = \"$1\" ]", "sh", "\(getpgrp())",
            ]), 0)
    }

    func testAMissingProgramThrows() {
        XCTAssertThrowsError(try TerminalCommand().run(["/nonexistent/kinhin-tool"]))
        XCTAssertThrowsError(try TerminalCommand().run([]))
    }
}
