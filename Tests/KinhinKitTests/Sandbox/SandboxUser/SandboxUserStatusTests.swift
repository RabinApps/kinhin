import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class SandboxUserStatusTests: XCTestCase {
    private var pool: SandboxUserFixture!
    private var tools: SandboxFixture!

    override func setUpWithError() throws {
        pool = try SandboxUserFixture()
        tools = try SandboxFixture()
    }

    override func tearDown() {
        pool.remove()
        tools.remove()
    }

    private func status(uid: UInt32 = 501, checkingSudo: Bool = true) async throws -> SandboxUserStatus {
        try await SandboxUserStatus.probe(
            system: pool.system, layout: pool.layout, shell: tools.shell, currentUID: uid,
            tools: SandboxUserTools(
                item: { _ in SandboxFileItem(kind: .directory, owner: 0, group: 0, mode: 0o755) },
                resolve: { $0 }, unreachable: []),
            requirements: tools.requirements(), checkingSudo: checkingSudo)
    }

    func testReportsNotInstalledThenInstalledThenBroken() async throws {
        let none = try await status()
        XCTAssertFalse(none.installed)
        XCTAssertFalse(none.ok)
        XCTAssertEqual(none.fix, SandboxUserStatus.installCommand)

        try pool.install()
        let good = try await status()
        XCTAssertTrue(good.ok, "\(good.problems)")
        XCTAssertEqual(good.users.map(\.name), ["_kinhinsb1", "_kinhinsb2"])
        XCTAssertNil(good.fix)

        let other = try await status(uid: 502)
        XCTAssertFalse(other.ok)

        tools.shell.scriptedResponses.append(
            ScriptedResponse(
                whenContains: "/usr/bin/sudo",
                ShellResult(exitCode: 1, stdout: "", stderr: "sudo: a password is required")))
        pool.system.change { $0.users["_kinhinsb2"] = nil }
        let broken = try await status()
        XCTAssertFalse(broken.ok)
        XCTAssertTrue(broken.problems.joined().contains("a password is required"), "\(broken.problems)")
        XCTAssertTrue(broken.problems.joined().contains("_kinhinsb2 is missing"), "\(broken.problems)")
        XCTAssertEqual(broken.fix, SandboxUserStatus.installCommand)
    }

    func testWithoutTheSudoCheckNothingRunsThroughSudo() async throws {
        try pool.install()
        let found = try await status(checkingSudo: false)
        XCTAssertTrue(found.ok, "\(found.problems)")
        XCTAssertEqual(found.users.count, 2)
        XCTAssertFalse(tools.shell.calls.flatMap { $0 }.contains { $0.contains("sudo") }, "\(tools.shell.calls)")
    }

    func testTheToolsCommandInstallsThePinnedSrtOutsideTheHomeFolder() {
        let command = SandboxUserStatus.toolsInstallCommand
        XCTAssertTrue(command.hasPrefix("/opt/homebrew/bin/brew "), command)
        XCTAssertTrue(command.contains("/opt/homebrew/bin/npm install -g --prefix /opt/homebrew "), command)
        XCTAssertTrue(command.hasSuffix("sandbox-runtime@\(SandboxRequirements.srtVersion)"), command)
    }
}
