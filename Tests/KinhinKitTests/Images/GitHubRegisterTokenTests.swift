import XCTest

@testable import KinhinKit

/// GitHub's classic `config.sh` gets its registration token in `ACTIONS_RUNNER_INPUT_TOKEN`, set for that one command
/// (`githubConfigCommand`), never as `--token`: the argv `ps` shows to every user of the machine holds no token. The
/// isolated runner users read it from a file into the same variable (`RunnerUserIsolationTests`). That it reaches
/// `config.sh` intact is run for real in `RunnerBootstrapHostileInputTests`.
final class GitHubRegisterTokenTests: XCTestCase {
    private let token = "tok'en$(id)"

    private var assignment: String { "ACTIONS_RUNNER_INPUT_TOKEN=\(RunnerBootstrap.shellQuote(token)) ./config.sh" }

    /// A single runner in a Tart VM, and the shared layout host mode uses for one runner or several.
    func testVMAndHostScriptsKeepTheTokenOutOfArgv() throws {
        for (count, isolated) in [(1, true), (1, false), (2, false)] {
            let script = RunnerBootstrap.registrationScript(
                configureURL: "https://github.com/acme", token: token, labels: ["x"], ephemeral: true,
                name: "kinhin-1", runnerCount: count, isolatedUsers: isolated)
            try assertTokenOnlyInEnvironment(script, label: "runners \(count), isolated \(isolated)")
        }
    }

    /// A single runner in a Linux container.
    func testContainerScriptKeepsTheTokenOutOfArgv() throws {
        let script = RunnerBootstrap.linuxGitHubRegistrationScript(
            configureURL: "https://github.com/acme", token: token, labels: ["x"], ephemeral: true, name: "kinhin-1")
        try assertTokenOnlyInEnvironment(script, label: "container")
    }

    private func assertTokenOnlyInEnvironment(_ script: String, label: String) throws {
        XCTAssertFalse(script.contains("--token"), "\(label):\n\(script)")
        XCTAssertTrue(script.contains("\(assignment) remove >/dev/null 2>&1 || true"), "\(label):\n\(script)")
        XCTAssertTrue(script.contains("\(assignment) --url 'https://github.com/acme'"), "\(label):\n\(script)")
        XCTAssertFalse(
            script.contains("export ACTIONS_RUNNER_INPUT_TOKEN"),
            "\(label): run.sh and its jobs must not inherit the token")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-n", "-c", script]
        try process.runWithClearSignalMask()
        process.waitForExit()
        XCTAssertEqual(process.terminationStatus, 0, "\(label): bash -n rejected the script")
    }
}
