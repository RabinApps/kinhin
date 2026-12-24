import XCTest

@testable import KinhinKit

/// `stopGuestAgentScript`, run for real against stand-ins for the commands that would touch a guest. The live attack is
/// `RunnerUsersHostileLiveTests.testARunnerUserCannotUseADebuggerSharedMemoryOrTheGuestAgent`.
final class GuestAgentStopScriptTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kn-agent-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: scratch)  // scratch files
    }

    /// `killsNeeded` is how many `pkill`s end the agent (0: `bootout` already did; nil: none does). `listening` keeps
    /// the port open though no process matches, as an agent under another name would.
    private func run(system: String = "Darwin", killsNeeded: Int?, listening: Bool = false) throws
        -> (status: Int32, stderr: String, log: [String])
    {
        let log = scratch.appendingPathComponent("log")
        let kills = scratch.appendingPathComponent("kills")
        for file in [log, kills] { try Data().write(to: file) }
        let commands = [
            "uname": "echo \(system)",
            "id": "echo 501",
            "sleep": "true",
            "sudo": "shift; exec \"$@\"",
            "launchctl": "true",
            "pkill": "echo x >> '\(kills.path)'",
            "pgrep": killsNeeded.map { "[ $(wc -l < '\(kills.path)') -lt \($0) ]" } ?? "true",
            "netstat": listening
                ? "echo 'vsock  stream      0      0 *:8080             *:*                LISTEN'" : "true",
        ]
        for (name, body) in commands {
            let url = scratch.appendingPathComponent(name)
            try "#!/bin/bash\necho \"\(name) $*\" >> '\(log.path)'\n\(body)\n".write(
                to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", RunnerBootstrap.stopGuestAgentScript()]
        process.environment = ["PATH": scratch.path + ":/usr/bin:/bin"]
        let errors = Pipe()
        process.standardError = errors
        try process.runWithClearSignalMask()
        let stderr = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitForExit()
        let lines = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        return (process.terminationStatus, stderr, lines)
    }

    func testTheJobIsDisabledBeforeItIsBootedOut() throws {
        let result = try run(killsNeeded: 0)
        XCTAssertEqual(result.status, 0, result.stderr)
        for domain in ["gui/501", "user/501"] {
            let job = "\(domain)/org.cirruslabs.tart-guest-agent"
            let disable = try XCTUnwrap(result.log.firstIndex(of: "launchctl disable \(job)"), "\(result.log)")
            let bootout = try XCTUnwrap(result.log.firstIndex(of: "launchctl bootout \(job)"), "\(result.log)")
            XCTAssertLessThan(disable, bootout, "a loaded KeepAlive job would start again")
        }
    }

    func testAnAgentThatIsStillThereIsKilled() throws {
        let result = try run(killsNeeded: 2)
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertEqual(result.log.filter { $0.hasPrefix("pkill -9 -f") }.count, 2)
    }

    func testAnAgentThatWillNotStopRefusesTheGuest() throws {
        let result = try run(killsNeeded: nil)
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("refusing to share this guest"), result.stderr)
    }

    func testAPortThatStaysOpenRefusesTheGuest() throws {
        let result = try run(killsNeeded: 0, listening: true)
        XCTAssertNotEqual(result.status, 0)
    }

    func testLinuxKeepsItsAgent() throws {
        let result = try run(system: "Linux", killsNeeded: nil, listening: true)
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("launchctl") || $0.hasPrefix("pkill") }, "\(result.log)")
    }

    /// `pgrep -f` and `pkill -f` see the shell that runs the script, which may have all of it as an argument.
    func testThePatternDoesNotMatchTheScriptItself() throws {
        let script = RunnerBootstrap.stopGuestAgentScript()
        let pattern = try Regex("tart-guest-agent.*--run-(agent|rpc)").dotMatchesNewlines()
        XCTAssertNil(try pattern.firstMatch(in: script))
        XCTAssertNotNil(try pattern.firstMatch(in: "/opt/homebrew/bin/tart-guest-agent --run-agent"))
    }
}
