import XCTest

@testable import KinhinKit

/// The building blocks an isolated forge agent is made of (`RunnerBootstrap+RunnerUserAgent.swift`), run under bash
/// with `kinhin_as` standing in as the current user.
final class RunnerUserAgentScriptTests: XCTestCase {
    private let user = RunnerBootstrap.RunnerUser(index: 2)
    private let secret = "s3cr'et$(id)"
    private var root = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-agent-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    /// Runs `body` with the stubs; `argv` records every `kinhin_as` command line.
    private func run(_ body: String) async throws -> ShellResult {
        let script = """
            set -euo pipefail
            kinhin_sudo=""
            kinhin_template_home=\(RunnerBootstrap.shellQuote(root.path))
            kinhin_as() { shift; printf '%s\\n' "$@" >> "$kinhin_template_home/argv"; "$@"; }
            \(body)
            """
        return try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 30)
    }

    private func read(_ file: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
    }

    func testRunHandsTheSecretOverByFile() async throws {
        let result = try await run(
            RunnerBootstrap.runnerUserRunScript(
                user: user, directory: root.path, command: "printf '%s|%s' \"$TOKEN\" \"$1\" > seen",
                arguments: ["a b"], secret: .init(variable: "TOKEN", value: secret), log: "agent.log",
                failure: "no registration"))

        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertEqual(try read("seen"), "\(secret)|a b")
        XCTAssertFalse(try read("argv").contains("s3cr"), "the secret reached a command line")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path + "/.kinhin-secret"))
    }

    func testRunFailsWithTheLog() async throws {
        let result = try await run(
            RunnerBootstrap.runnerUserRunScript(
                user: user, directory: root.path, command: "echo bad token; exit 3", log: "agent.log",
                failure: "no registration"))

        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.stderr.contains("no registration"), result.stderr)
        XCTAssertTrue(result.stderr.contains("bad token"), result.stderr)
    }

    private func startAndCheck(_ command: String, cleanExitIsSuccess: Bool = false) async throws -> ShellResult {
        let start = RunnerBootstrap.runnerUserStartScript(
            user: user, directory: root.path, command: command, secret: .init(variable: "TOKEN", value: secret),
            log: "agent.log", pidFile: "agent.pid")
        let check = RunnerBootstrap.runnerUserStartCheckScript(
            [.init(user: user, label: "agent 'r2'", directory: root.path, log: "agent.log")], settleSeconds: 2,
            cleanExitIsSuccess: cleanExitIsSuccess)
        return try await run(start + "\n" + check + "\necho started")
    }

    func testStartKeepsARunningAgentAndRecordsItsPid() async throws {
        // Short-lived on purpose: it outlives the check, then ends by itself.
        let result = try await startAndCheck("echo \"$TOKEN\" > seen; exec sleep 4")

        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertTrue(result.stdout.contains("started"), result.stdout)
        XCTAssertNotNil(Int(try read("agent.pid").trimmingCharacters(in: .whitespacesAndNewlines)))
        XCTAssertEqual(try read("seen"), secret + "\n")
    }

    func testStartCheckFailsWithTheLogOfAnAgentThatExited() async throws {
        let result = try await startAndCheck("echo no such queue; exit 1")

        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.stdout.contains("agent 'r2' exited during start-up, status 1"), result.stdout)
        XCTAssertTrue(result.stdout.contains("no such queue"), result.stdout)
    }

    func testStartCheckStopsTheChildrenOfTheOtherAgents() async throws {
        let first = RunnerBootstrap.RunnerUser(index: 1)
        // Not `exec`: the agent is a child of the recorded shell, as under a wrapper that loops.
        let running = RunnerBootstrap.runnerUserStartScript(
            user: first, directory: root.path, command: "sleep 20 & echo $! > child; wait", log: "one.log",
            pidFile: "one.pid")
        let failing = RunnerBootstrap.runnerUserStartScript(
            user: user, directory: root.path, command: "exit 1", log: "two.log", pidFile: "two.pid")
        let check = RunnerBootstrap.runnerUserStartCheckScript(
            [
                .init(user: first, label: "agent 'r1'", directory: root.path, log: "one.log"),
                .init(user: user, label: "agent 'r2'", directory: root.path, log: "two.log"),
            ], settleSeconds: 2)

        let result = try await run([running, failing, check].joined(separator: "\n"))
        try await Task.sleep(nanoseconds: 500_000_000)

        XCTAssertFalse(result.succeeded)
        let child = try XCTUnwrap(pid_t(try read("child").trimmingCharacters(in: .whitespacesAndNewlines)))
        XCTAssertNotEqual(kill(child, 0), 0, "the first agent's child survived")
    }

    func testStartCheckAcceptsACleanExitOnlyWhenAsked() async throws {
        let accepted = try await startAndCheck("exit 0", cleanExitIsSuccess: true)
        let rejected = try await startAndCheck("exit 0")

        XCTAssertTrue(accepted.succeeded, accepted.stdout + accepted.stderr)
        XCTAssertFalse(rejected.succeeded)
    }

    func testSharedCopyIsReadableByOthers() async throws {
        let source = root.appendingPathComponent("home/agent")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try "bin".write(to: source.appendingPathComponent("run"), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o700], ofItemAtPath: source.appendingPathComponent("run").path)
        let copy = root.appendingPathComponent("opt/agent").path

        let result = try await run(RunnerBootstrap.runnerUserSharedCopyScript(from: source.path, to: copy))

        XCTAssertTrue(result.succeeded, result.stderr)
        let mode = try FileManager.default.attributesOfItem(atPath: copy + "/run")[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o755)
        XCTAssertEqual(RunnerBootstrap.runnerUserSharedCopyScript(from: "/opt/a", to: "/opt/a"), "")
    }

    func testForwardedNamesAreAppended() async throws {
        let result = try await run(
            RunnerBootstrap.runnerUserForwardEnvScript(["A", "B"]) + "\necho \"$KINHIN_FORWARD_ENV\"")

        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "A B")
    }

    func testDirectorySetupCanTestAnotherExecutableForTheTemplate() {
        let script = RunnerBootstrap.runnerDirectorySetupScript(
            user: user, directory: "/opt/b/run-2", template: "/opt/b/app", templateMarker: "bin/start.sh")

        XCTAssertTrue(script.contains("if [ ! -x '/opt/b/run-2/bin/start.sh' ]; then"), script)
    }
}
