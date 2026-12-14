import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `isolation: strict` registers the Gitea runner ephemeral and reports a server that ignores it.
final class GiteaOneJobRegistrationTests: XCTestCase {
    private func script(isolation: IsolationMode, guest: RegistrationGuest = .linuxContainer) throws -> String {
        let route = RepoRoute(
            repo: "acme/api", image: "img", ephemeral: true, bootTimeout: 30,
            isolation: .make(isolation, explicit: true))
        return try ForgeID.gitea.descriptor.registrationScript(
            for: guest,
            RegistrationRequest(
                forge: FakeGitea(), token: "rt", runnerTokens: [:], name: "kinhin-1", runnerCount: 1, route: route,
                labels: nil))
    }

    func testOnlyStrictRegistersEphemeral() throws {
        for guest in [RegistrationGuest.linuxContainer, .tartVM] {
            XCTAssertTrue(
                try script(isolation: .strict, guest: guest).contains("register --no-interactive --ephemeral"))
            XCTAssertFalse(try script(isolation: .shared, guest: guest).contains("--ephemeral"))
            XCTAssertFalse(try script(isolation: .off, guest: guest).contains("--ephemeral"))
        }
    }

    func testRunnerUserRegistrationPassesTheFlagAndKeepsTheLog() {
        let isolated = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example.com", token: "rt", labels: ["kinhin"], name: "n", runnerCount: 2,
            ephemeral: true)
        XCTAssertTrue(isolated.contains("register --no-interactive --ephemeral"), isolated)
        XCTAssertTrue(isolated.contains("2>&1; rc=$?"), isolated)
        XCTAssertTrue(isolated.contains(RunnerBootstrap.giteaNotEphemeralLog), isolated)
    }

    /// Runs the register step in bash with a stand-in for `gitea-runner`.
    private func run(_ fake: String) async throws -> ShellResult {
        let step = RunnerBootstrap.giteaRegisterCommand("fake", ephemeral: true)
        return try await Shell().run(["/bin/bash", "-c", "set -euo pipefail\nfake() { \(fake); }\n\(step)\necho done"])
    }

    func testServerThatIgnoresEphemeralStopsTheScriptBeforeAnyRunnerServes() async throws {
        let result = try await run(
            "echo 'level=error msg=\"poller: cannot register new runner as ephemeral upgrade Gitea\"' >&2")
        XCTAssertFalse(result.succeeded)
        XCTAssertFalse(result.stdout.contains("done"), "the daemon would start after the register step")
        XCTAssertTrue(result.stderr.contains(RunnerBootstrap.oneJobRefusedNote), result.stderr)
    }

    func testAcceptedEphemeralRegistrationIsQuiet() async throws {
        let result = try await run("echo 'Runner registered successfully.'")
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertFalse(result.stderr.contains(RunnerBootstrap.oneJobRefusedNote))
    }

    func testFailedRegistrationStillFailsTheScriptWithItsOutput() async throws {
        let result = try await run("echo 'unknown flag: --ephemeral'; return 1")
        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.stderr.contains("unknown flag"), result.stderr)
        XCTAssertFalse(result.stdout.contains("done"))
    }
}
