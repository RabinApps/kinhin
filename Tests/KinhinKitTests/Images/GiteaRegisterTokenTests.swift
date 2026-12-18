import XCTest

@testable import KinhinKit

/// Gitea/Forgejo `register` takes its token from `--token-file`, so the register argv (which `ps` shows) holds a
/// path, never the token. The file is owner-only and removed after register. Upstream: gitea/runner, `--token-file`
/// (added in v2.0.1, present in the pinned v3.5.0).
final class GiteaRegisterTokenTests: XCTestCase {
    private let token = "tok'en$(id)"

    /// Isolated runners (one Unix user each): the runner user writes its own token file and register reads it.
    func testIsolatedGiteaRegisterReadsTheTokenFromAFileNotArgv() {
        let script = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: token, labels: ["x"], name: "kinhin-1", runnerCount: 2)
        XCTAssertTrue(script.contains("--token-file \"$3\""), script)
        XCTAssertFalse(script.contains("--token \"$(cat"), "the token is read into argv by the shell")
        XCTAssertFalse(script.contains("--token 'tok"), script)
        XCTAssertTrue(
            script.contains("(umask 077; printf '%s' \(RunnerBootstrap.shellQuote(token)) > "),
            "the token file must be written under umask 077 for each runner user")
        XCTAssertTrue(script.contains("rm -f \"$3\"; exit $rc"), "the token file must be removed after register")
    }

    /// Shared guest (one runner, or the host-style layout): the token goes to an owner-only file in the runner's
    /// directory, never into the register command line.
    func testSharedGiteaRegisterReadsTheTokenFromAFileNotArgv() {
        for count in [1, 2] {
            let script = RunnerBootstrap.linuxGiteaRegistrationScript(
                instance: "https://gitea.example", token: token, labels: ["x"], name: "kinhin-1",
                runnerCount: count, isolatedUsers: false)
            XCTAssertTrue(script.contains("--token-file .kinhin-token"), "runner count \(count):\n\(script)")
            XCTAssertFalse(script.contains("--token '"), "runner count \(count):\n\(script)")
            XCTAssertTrue(
                script.contains("(umask 077; printf '%s' \(RunnerBootstrap.shellQuote(token)) > .kinhin-token)"),
                "runner count \(count):\n\(script)")
            XCTAssertTrue(script.contains("rm -f .kinhin-token"), "runner count \(count):\n\(script)")
        }
    }

    /// The shared file is written before its register and removed after it, inside each runner's own directory.
    func testSharedGiteaTokenFileLivesInEachRunnersDirectory() throws {
        let script = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: token, labels: ["x"], name: "kinhin-1",
            runnerCount: 2, isolatedUsers: false)
        let second = try XCTUnwrap(script.range(of: "cd \"/opt/gitea-runner/run-2\"")?.lowerBound, script)
        let tail = script[second...]
        let write = try XCTUnwrap(tail.range(of: "> .kinhin-token)")?.lowerBound, script)
        let register = try XCTUnwrap(tail.range(of: "--token-file .kinhin-token")?.lowerBound, script)
        let remove = try XCTUnwrap(tail.range(of: "rm -f .kinhin-token")?.lowerBound, script)
        XCTAssertLessThan(write, register)
        XCTAssertLessThan(register, remove)
    }
}
