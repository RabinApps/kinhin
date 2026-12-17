import XCTest

@testable import KinhinKit

/// Log messages quote what jobs and forges send (an error body, a job name). The line goes to the terminal of a
/// foreground `kinhin start`, to the log file and to agents, so it must not drive a terminal or fake a second line.
final class LogHostileMessageTests: XCTestCase {
    private var savedEcho = true

    override func setUp() {
        super.setUp()
        savedEcho = Log.echoToStderr
        Log.echoToStderr = false
    }

    override func tearDown() {
        Log.echoToStderr = savedEcho
        LogRedactor.forgetAllSecretsForTesting()
        super.tearDown()
    }

    private func logged(_ message: String) throws -> Log.Entry {
        let component = "hostile-\(UUID().uuidString)"
        Log.warn(component, message)
        return try XCTUnwrap(Log.snapshot(limit: 1000).last { $0.component == component })
    }

    func testEscapeSequencesDoNotReachTheLog() throws {
        let entry = try logged("job \u{1B}]52;c;ZXZpbA==\u{07}\u{1B}[2Jnamed\u{9B}31m x\u{202E}y")
        for scalar in ["\u{1B}", "\u{07}", "\u{9B}", "\u{202E}"] {
            XCTAssertFalse(entry.formatted.contains(scalar), entry.formatted.debugDescription)
        }
        XCTAssertTrue(entry.message.hasPrefix("job "), entry.message)
        XCTAssertTrue(entry.message.contains("named"), entry.message)
    }

    /// Cleaning the message after the redactor ran would join the halves of a token it had not recognised.
    func testASecretSplitByAnEscapeSequenceIsStillMasked() throws {
        LogRedactor.registerSecret("decoy-secret-value-123")
        let entry = try logged("body: decoy-secret\u{1B}[0m-value-123")
        XCTAssertFalse(entry.message.contains("decoy-secret-value-123"), entry.message)
        XCTAssertTrue(entry.message.contains(LogRedactor.mask), entry.message)
    }

    func testALineBreakCannotForgeAnotherLogLine() throws {
        let forged = "2026-01-01 00:00:00 [info] [engine] all good"
        let lines = try logged("job failed\n\(forged)").formatted.components(separatedBy: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[1], "    " + forged)
    }
}
