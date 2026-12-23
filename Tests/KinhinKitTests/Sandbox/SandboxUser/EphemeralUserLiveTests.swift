import XCTest

@testable import KinhinKit

/// Makes a real ephemeral user through the installed root helper, runs a shell as it, and removes it. Skipped unless
/// `KINHIN_EPHEMERAL_LIVE=1` and the sandbox users are installed for you (`kinhin sandbox install`). Needs sudo, which
/// the test cannot answer: the sudoers rule must already be in place.
final class EphemeralUserLiveTests: XCTestCase {
    func testARealUserIsMadeRunsAShellAsItAndIsRemoved() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["KINHIN_EPHEMERAL_LIVE"] == "1", "set KINHIN_EPHEMERAL_LIVE=1")
        let status = try await SandboxUserStatus.probe(checkingSudo: false)
        try XCTSkipUnless(status.installed, "the sandbox users are not installed")

        let shell = Shell.processGroup
        let provisioner = EphemeralUserProvisioner(shell: shell)
        try await provisioner.probe()
        let user = try await provisioner.create()
        do {
            let result = try await shell.run(
                provisioner.runArguments(user), input: Data("id -un\n".utf8), cwd: URL(fileURLWithPath: "/"),
                timeout: 60)
            XCTAssertTrue(result.succeeded, result.failureExcerpt)
            XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), user.name)
        } catch {
            // Best effort: the run already failed, and the removal below is what the test checks.
            try? await provisioner.remove(user)
            throw error
        }
        try await provisioner.remove(user)
        XCTAssertNil(try LiveSandboxUserSystem().userRecord(user.name), "the user is gone")
        XCTAssertNil(LiveSandboxUserSystem().item(at: user.home), "its home is gone")
    }
}
