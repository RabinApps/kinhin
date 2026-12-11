import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The user's ssh_config never applies to a connection into a guest, which may be hostile.
final class SSHExecutorIsolationTests: XCTestCase {
    func testConnectionsIgnoreTheUsersConfigAndForwardNothing() async throws {
        let shell = FakeShell()
        let ssh = SSHExecutor(shell: shell, user: "admin")
        _ = try await ssh.exec(vm: "kinhin-x", user: "admin", ip: "192.168.64.5", script: "true", timeout: 5)
        _ = try await ssh.stream(
            vm: "kinhin-x", user: "admin", ip: "192.168.64.5", script: "true", timeout: 5, onOutput: { _ in })
        XCTAssertEqual(shell.calls.count, 2)
        for argv in shell.calls {
            XCTAssertEqual(Array(argv[1...2]), ["-F", "/dev/null"])
            for option in [
                "ForwardAgent=no", "ForwardX11=no", "ClearAllForwardings=yes", "ControlMaster=no", "ControlPath=none",
            ] {
                XCTAssertTrue(argv.contains(option), option)
            }
        }
    }
}
