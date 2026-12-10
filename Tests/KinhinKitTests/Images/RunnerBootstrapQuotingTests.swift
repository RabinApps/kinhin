import KinhinTestSupport
import XCTest

@testable import KinhinKit

final class RunnerBootstrapQuotingTests: XCTestCase {
    private let hostile = [
        "plain",
        "with space",
        "it's",
        "$(touch /tmp/kinhin-pwned)",
        "`id`",
        "a; rm -rf ~",
        "line1\nline2",
        "''",
    ]

    /// The quoted form must reach a POSIX shell as exactly the original bytes.
    func testShellQuoteRoundTripsThroughSh() throws {
        for value in hostile {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", "printf %s \(RunnerBootstrap.shellQuote(value))"]
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.runWithClearSignalMask()
            let output = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitForExit()
            XCTAssertEqual(String(decoding: output, as: UTF8.self), value, "value: \(value)")
        }
    }

    func testEveryRegistrationScriptQuotesConfigSuppliedValues() {
        let url = "https://github.com/acme/it's"
        let name = "runner $(id)"
        let labels = ["self-hosted", "x y"]
        let scripts = [
            RunnerBootstrap.registrationScript(
                configureURL: url, token: "tok'en", labels: labels, ephemeral: true, name: name),
            RunnerBootstrap.registrationScript(
                configureURL: url, token: "tok'en", labels: labels, ephemeral: true, name: name, runnerCount: 2),
            RunnerBootstrap.linuxGitHubRegistrationScript(
                configureURL: url, token: "tok'en", labels: labels, ephemeral: true, name: name),
            RunnerBootstrap.giteaRegistrationScript(instance: url, token: "tok'en", labels: labels, name: name),
            RunnerBootstrap.linuxGiteaRegistrationScript(instance: url, token: "tok'en", labels: labels, name: name),
        ]
        for script in scripts {
            XCTAssertTrue(script.contains(RunnerBootstrap.shellQuote("tok'en")), script)
            XCTAssertTrue(script.contains(RunnerBootstrap.shellQuote(url)), script)
            XCTAssertTrue(script.contains(RunnerBootstrap.shellQuote("self-hosted,x y")), script)
            XCTAssertFalse(script.contains("--token 'tok'en'"), "unescaped quote in token")
            XCTAssertFalse(script.contains("--name runner $(id)"), "unquoted name")
        }
    }

    /// Registering again first stops a leftover agent, matched by executable and arguments, never by text anywhere
    /// in a command line (which would also match the script's own `bash -c` line).
    func testLinuxRegistrationStopsALeftoverAgentWithoutMatchingItself() {
        let github = RunnerBootstrap.linuxGitHubRegistrationScript(
            configureURL: "https://github.com/acme/r", token: "t", labels: ["x"], ephemeral: false, name: "vm")
        let gitea = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: "t", labels: ["x"], name: "vm")
        XCTAssertTrue(github.contains("stop_agent 'Runner.Listener'"), github)
        XCTAssertTrue(gitea.contains("stop_agent 'gitea-runner' 'daemon'"), gitea)
        XCTAssertFalse(github.contains("pkill"))
        XCTAssertFalse(gitea.contains("pkill"))
    }

    /// The helper is valid bash and succeeds when no process matches.
    func testStopLeftoverAgentSucceedsWhenNothingMatches() throws {
        let script = RunnerBootstrap.stopLeftoverAgentScript(executable: "no-such-agent-\(UUID().uuidString)")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", "set -euo pipefail\n" + script]
        try process.runWithClearSignalMask()
        process.waitForExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }

    /// A process that runs the executable with other arguments is left alone. Needs `/proc`, so Linux only.
    func testStopLeftoverAgentLeavesAProcessWithOtherArguments() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/proc/self"), "needs /proc")
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = [String(Int.random(in: 100_000_000...999_999_999))]
        try child.runWithClearSignalMask()
        defer { if child.isRunning { child.terminate() } }

        let script = RunnerBootstrap.stopLeftoverAgentScript(executable: "sleep", arguments: ["not-its-argument"])
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/bash")
        helper.arguments = ["-c", "set -euo pipefail\n" + script]
        try helper.run()
        helper.waitForExit()

        XCTAssertEqual(helper.terminationStatus, 0)
        XCTAssertTrue(child.isRunning, "a different invocation of the same executable is not stopped")
    }

    /// The helper terminates a process whose command line matches. Needs `/proc`, so it runs on Linux only.
    func testStopLeftoverAgentTerminatesAMatchingProcess() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/proc/self"), "needs /proc")
        let marker = String(Int.random(in: 100_000_000...999_999_999))
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = [marker]
        try child.runWithClearSignalMask()
        defer { if child.isRunning { child.terminate() } }

        let script = RunnerBootstrap.stopLeftoverAgentScript(executable: "sleep", arguments: [marker])
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/bash")
        helper.arguments = ["-c", "set -euo pipefail\n" + script]
        try helper.run()
        helper.waitForExit()

        XCTAssertEqual(helper.terminationStatus, 0)
        // Bounded: a helper that failed to stop the child must fail here, not hang for the length of its sleep.
        let deadline = Date().addingTimeInterval(3)
        while child.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        let stopped = !child.isRunning
        if !stopped { child.terminate() }
        XCTAssertTrue(stopped, "the matching process is stopped")
    }

    /// A quoted `~` is never expanded: the template copy for runners 2..N must
    /// name `"$HOME"/…`, or the copy fails and every extra runner re-downloads.
    func testJitTemplateCopyExpandsHome() {
        let script = RunnerBootstrap.jitRegistrationScript(
            encodedJitConfig: "abc", name: "vm", agentDirectory: "~/actions-runner-2",
            agentTemplate: "~/actions-runner")
        XCTAssertTrue(script.contains("cp -a \"$HOME\"/'actions-runner/.' \"$agent_dir/\""), script)
        XCTAssertTrue(script.contains("agent_dir=\"$HOME\"/'actions-runner-2'"), script)
        XCTAssertFalse(script.contains("'~/"), "a quoted tilde names a literal ~ directory")
    }

    /// The word evaluates to the expanded path in a real shell, and
    /// metacharacters after `~/` stay inert.
    func testGuestPathWordExpandsHomeInBash() throws {
        let word = RunnerBootstrap.guestPathWord("~/runner $(echo pwned)")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", "printf %s \(word)"]
        process.environment = ["HOME": "/home/ci"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.runWithClearSignalMask()
        process.waitForExit()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertEqual(output, "/home/ci/runner $(echo pwned)")
        XCTAssertEqual(RunnerBootstrap.guestPathWord("/opt/runner"), "'/opt/runner'")
    }
}
