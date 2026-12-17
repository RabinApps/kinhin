import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `kinhin toolchains add` on a running Tart VM: which way in, and what it says when there is none.
final class ToolchainAddSharedGuestTests: XCTestCase {
    private let later = "; it gets the tools when it is replaced from the updated image"
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-add-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        // Temp dir; a leftover is harmless.
        try? FileManager.default.removeItem(at: workDir)
    }

    private func record(_ id: String = "kinhin-a", runners: Int?, ip: String? = "192.168.64.5") -> VMRecord {
        var record = VMRecord(id: id, phase: .ready)
        record.runtimeID = .tart
        record.runners = runners
        record.ip = ip
        return record
    }

    private func fakeTart() throws -> String {
        let tart = workDir.appendingPathComponent("tart")
        try "#!/bin/sh\n".write(to: tart, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tart.path)
        return tart.path
    }

    private func failure(_ record: VMRecord, ssh: FakeSSH, line: UInt = #line) async -> String? {
        let shell = FakeShell()
        do {
            _ = try await ToolchainAdd.hostExec(tartPath: nil, shell: shell, ssh: ssh)(record, "true")
            XCTFail("expected a refusal", line: line)
            return nil
        } catch {
            XCTAssertTrue(shell.calls.isEmpty, "no other way in is tried", line: line)
            XCTAssertTrue(ssh.scripts.isEmpty, "never over a connection that may be unverified", line: line)
            return error.localizedDescription
        }
    }

    func testTheRunnerCountPicksSSHOrTheGuestAgent() async throws {
        let shell = FakeShell()
        let ssh = FakeSSH()
        try await ssh.pinHostKey(vm: "kinhin-a", publicKey: "ssh-ed25519 AAAA")
        let exec = ToolchainAdd.hostExec(tartPath: try fakeTart(), shell: shell, ssh: ssh)
        for runners in [nil, 1] { _ = try await exec(record(runners: runners), "install") }
        XCTAssertEqual(shell.calls.map { $0.dropFirst().first }, ["exec", "exec"])
        XCTAssertTrue(ssh.pinnedExecs.isEmpty)

        _ = try await exec(record(runners: 2), "install")
        XCTAssertEqual(shell.calls.count, 2, "tart exec is not tried")
        XCTAssertEqual(
            ssh.pinnedExecs,
            [
                .init(
                    vm: "kinhin-a", user: "admin", ip: "192.168.64.5", script: "install", shell: .adminLogin,
                    timeout: 1800)
            ])
        XCTAssertTrue(ssh.scripts.isEmpty)
    }

    func testTheShellIsTheOneTartExecStarts() async throws {
        let shell = FakeShell()
        _ = try await ToolchainAdd.hostExec(tartPath: try fakeTart(), shell: shell)(record(runners: 1), "true")
        let argv = try XCTUnwrap(shell.calls.first)
        XCTAssertEqual(argv.dropFirst(4).dropLast(2).joined(separator: " "), GuestShell.adminLogin.rawValue)
    }

    func testAnUnreachableSharedVMSaysWhyAndWhenItGetsTheTools() async throws {
        let ssh = FakeSSH()
        let unpinned = await failure(record(runners: 2), ssh: ssh)
        XCTAssertEqual(unpinned, "its SSH host key was never verified, so kinhin does not connect" + later)

        try await ssh.pinHostKey(vm: "kinhin-a", publicKey: "ssh-ed25519 AAAA")
        for ip in [nil, ""] {
            let noAddress = await failure(record(runners: 2, ip: ip), ssh: ssh)
            XCTAssertEqual(noAddress, "its IP address is not known" + later)
        }
        ssh.pinnedResult = ShellResult(exitCode: 255, stdout: "", stderr: "Host key verification failed.\n")
        let refused = await failure(record(runners: 2), ssh: ssh)
        XCTAssertEqual(refused, "SSH failed (Host key verification failed.)" + later)
    }

    func testAFailedInstallIsNotReportedAsAFailedConnection() async throws {
        let ssh = FakeSSH()
        try await ssh.pinHostKey(vm: "kinhin-a", publicKey: "ssh-ed25519 AAAA")
        ssh.pinnedResult = ShellResult(exitCode: 1, stdout: "", stderr: "mise: no such version")
        let result = try await ToolchainAdd.hostExec(tartPath: nil, shell: FakeShell(), ssh: ssh)(
            record(runners: 2), "true")
        XCTAssertEqual(result.exitCode, 1)
        XCTAssertEqual(result.failureExcerpt, "mise: no such version")
    }

    func testTheReportListsTheUnreachableVMAsNotUpdated() async throws {
        let config = workDir.appendingPathComponent("config.yaml")
        try """
        accounts:
          - name: github
            forge: github
            scope: acme/api
        image: tahoe-base

        """.write(to: config, atomically: true, encoding: .utf8)
        let directory: URL = workDir
        let ssh = FakeSSH()
        try await ssh.pinHostKey(vm: "kinhin-a", publicKey: "ssh-ed25519 AAAA")
        let records = [record("kinhin-a", runners: 2), record("kinhin-b", runners: 2)]
        let report = try await ToolchainAdd(
            configURL: config, records: { records }, bakedImages: { BakedImageStore(directory: directory) },
            updateImage: { _, _ in }, exec: ToolchainAdd.hostExec(tartPath: nil, shell: FakeShell(), ssh: ssh),
            host: .macOS()
        ).run(ids: ["go"], pool: nil)
        XCTAssertEqual(report.updated, ["kinhin-a"])
        XCTAssertEqual(
            report.skipped,
            [.init(id: "kinhin-b", reason: "its SSH host key was never verified, so kinhin does not connect" + later)])
        XCTAssertFalse(report.isComplete)
    }
}
