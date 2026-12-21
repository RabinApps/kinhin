import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The unprivileged side: the sudo command lines it builds and what it does with the helper's answers. The shell is
/// a fake, so nothing runs.
final class EphemeralUserProvisionerTests: XCTestCase {
    private let layout = SandboxUserLayout.standard
    private let helper = "/private/var/kinhin-sandbox/bin/kinhin"
    private let userName = "_kinhinrun0123abcd"

    private var sudoPrefix: [String] {
        ["/usr/bin/env", "-i", "/usr/bin/sudo", "-n", helper, "sandbox", "ephemeral"]
    }

    private func result(_ exitCode: Int32, stdout: String = "", stderr: String = "") -> ShellResult {
        ShellResult(exitCode: exitCode, stdout: stdout, stderr: stderr)
    }

    func testCreateRunsTheHelperWithNoArgumentAndReadsTheUserAndSlotItMade() async throws {
        let shell = FakeShell()
        shell.responses = [result(0, stdout: "3 \(userName) 400 451 \(layout.runs)/\(userName)\n")]
        let user = try await EphemeralUserProvisioner(shell: shell).create()
        XCTAssertEqual(
            user, EphemeralUser(name: userName, uid: 400, gid: 451, home: "\(layout.runs)/\(userName)", slot: 3))
        XCTAssertEqual(shell.calls, [sudoPrefix + ["create"]])
    }

    func testCreateRefusesAHelperAnswerKinhinDoesNotWrite() async {
        let shell = FakeShell()
        shell.responses = [result(0, stdout: "3 \(userName) 400 451 /Users/alex\n")]
        do {
            _ = try await EphemeralUserProvisioner(shell: shell).create()
            XCTFail("a home outside runs was accepted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("not one kinhin makes"), error.localizedDescription)
        }
    }

    func testCreateFailsWithTheHelpersReason() async {
        let shell = FakeShell()
        shell.responses = [result(1, stderr: "kinhin: this needs root; it is run with sudo")]
        do {
            _ = try await EphemeralUserProvisioner(shell: shell).create()
            XCTFail("a failed create returned a user")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("this needs root"), error.localizedDescription)
        }
    }

    func testTheRunCommandNamesTheSlotAndTheScriptGoesOnStdin() async throws {
        let user = EphemeralUser(name: userName, uid: 400, gid: 451, home: "\(layout.runs)/\(userName)", slot: 3)
        let provisioner = EphemeralUserProvisioner(shell: FakeShell())
        XCTAssertEqual(provisioner.runArguments(user), sudoPrefix + ["run", "3"])
        let shell = FakeShell()
        _ = try await shell.run(provisioner.runArguments(user), input: Data("echo hi\n".utf8), cwd: nil, timeout: 1)
        XCTAssertEqual(shell.calls, [sudoPrefix + ["run", "3", "<stdin>", "echo hi\n"]])
    }

    func testRemoveNamesTheSlotAndFailsWhenTheHelperCannotRemoveIt() async {
        let user = EphemeralUser(name: userName, uid: 400, gid: 451, home: "\(layout.runs)/\(userName)", slot: 3)
        let ok = FakeShell()
        ok.responses = [result(0)]
        do {
            try await EphemeralUserProvisioner(shell: ok).remove(user)
        } catch {
            XCTFail(error.localizedDescription)
        }
        XCTAssertEqual(ok.calls, [sudoPrefix + ["remove", "3"]])

        let failing = FakeShell()
        failing.responses = [result(1, stderr: "could not be removed")]
        do {
            try await EphemeralUserProvisioner(shell: failing).remove(user)
            XCTFail("a failed remove was not reported")
        } catch {
            let expected = "could not remove \(userName)"
            XCTAssertTrue(error.localizedDescription.contains(expected), error.localizedDescription)
        }
    }

    func testProbeReportsTheHelpersProblem() async {
        let shell = FakeShell()
        shell.responses = [result(1, stderr: "a password is required")]
        do {
            try await EphemeralUserProvisioner(shell: shell).probe()
            XCTFail("a failed probe passed")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("a password is required"), error.localizedDescription)
        }
        XCTAssertEqual(shell.calls, [sudoPrefix + ["probe"]])
    }
}
