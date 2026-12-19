import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A pin the daemon wrote serves the CLI and a restarted daemon, and `execPinned` connects to nothing without one.
final class GuestHostKeyPinsOnDiskTests: XCTestCase {
    private let key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAbCdEfGhIjKlMnOpQrStUvWxYz0123456789abcdefgh"
    private var directory: URL!
    private var hosts: URL { directory.appendingPathComponent("hosts") }
    private var file: URL { hosts.appendingPathComponent("kinhin-1.known_hosts") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-pins-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: hosts, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    override func tearDown() {
        // Temp dir; a leftover is harmless.
        try? FileManager.default.removeItem(at: directory)
    }

    /// A new executor each time: what another process sees.
    private func executor(_ shell: FakeShell = FakeShell()) -> SSHExecutor {
        SSHExecutor(
            shell: shell, user: "admin", knownHostsDirectory: hosts,
            fallbackMarker: directory.appendingPathComponent("marker"))
    }

    private func execPinned(_ ssh: SSHExecutor, vm: String = "kinhin-1") async throws -> ShellResult {
        try await ssh.execPinned(
            vm: vm, user: "admin", ip: "192.168.64.7", script: "echo SCRIPT", shell: .adminLogin, timeout: 5)
    }

    private func assertNoConnection(vm: String = "kinhin-1", _ why: String, line: UInt = #line) async {
        let shell = FakeShell()
        do {
            _ = try await execPinned(executor(shell), vm: vm)
            XCTFail("connected: \(why)", line: line)
        } catch TartError.hostKeyNotPinned {
        } catch {
            XCTFail("\(why): \(error)", line: line)
        }
        XCTAssertTrue(shell.calls.isEmpty, "\(why): started \(shell.calls)", line: line)
    }

    private func writePin(_ text: String, mode: Int = 0o600) throws {
        try Data(text.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
    }

    // MARK: - Found

    func testAnotherExecutorVerifiesAgainstThePinOnDisk() async throws {
        try await executor().pinHostKey(vm: "kinhin-1", publicKey: key)
        let shell = FakeShell()
        let second = executor(shell)
        _ = try await execPinned(second)
        _ = try await second.exec(vm: "kinhin-1", user: "admin", ip: "192.168.64.7", script: "true", timeout: 5)
        XCTAssertEqual(shell.calls.count, 2)
        for argv in shell.calls {
            XCTAssertTrue(argv.contains("StrictHostKeyChecking=yes"), "\(argv)")
            XCTAssertTrue(argv.contains("HostKeyAlias=kinhin-1"), "\(argv)")
            XCTAssertTrue(argv.contains("UserKnownHostsFile=\(file.path)"), "\(argv)")
            XCTAssertFalse(argv.contains("StrictHostKeyChecking=no"), "\(argv)")
        }
    }

    func testThePinnedCommandIsAnAdminLoginShellFedOverStdin() async throws {
        let shell = FakeShell()
        let ssh = executor(shell)
        try await ssh.pinHostKey(vm: "kinhin-1", publicKey: key)
        _ = try await execPinned(ssh)
        _ = try await ssh.exec(vm: "kinhin-1", user: "admin", ip: "192.168.64.7", script: "true", timeout: 5)
        let pinned = try XCTUnwrap(shell.calls.first)
        XCTAssertEqual(
            pinned.suffix(4), ["admin@192.168.64.7", "sudo -H -u admin /bin/bash -ls", "<stdin>", "echo SCRIPT"])
        XCTAssertFalse(pinned.dropLast().contains { $0.contains("SCRIPT") }, "the script is on the command line")
        XCTAssertTrue(pinned.contains("ServerAliveInterval=30"))
        // Everything else is as strict as an ordinary pinned connection.
        let ordinary = try XCTUnwrap(shell.calls.last).dropLast(3)
        XCTAssertTrue(Set(ordinary).isSubset(of: Set(pinned)), "\(Set(ordinary).subtracting(pinned))")
    }

    func testAPinInMemoryWinsOverTheFile() async throws {
        let shell = FakeShell()
        let ssh = executor(shell)
        try await ssh.pinHostKey(vm: "kinhin-1", publicKey: key)
        try writePin("garbage")
        _ = try await execPinned(ssh)
        XCTAssertTrue(try XCTUnwrap(shell.calls.first).contains("StrictHostKeyChecking=yes"), "ssh refuses, not kinhin")
    }

    // MARK: - Refused

    func testWithoutAPinNothingIsConnectedTo() async throws {
        await assertNoConnection("no pin")
        try FileManager.default.removeItem(at: hosts)
        await assertNoConnection("no directory")
        XCTAssertFalse(FileManager.default.fileExists(atPath: hosts.path), "a lookup creates nothing")
    }

    func testAFileThatIsNotExactlyAPinIsRefused() async throws {
        let good = "kinhin-1 \(key)\n"
        for (why, text) in [
            ("empty", ""), ("another VM", "kinhin-2 \(key)\n"), ("no key", "kinhin-1 \n"),
            ("another key type", "kinhin-1 ssh-rsa AAAA\n"), ("no newline", "kinhin-1 \(key)"),
            ("a second line", good + "* \(key)\n"), ("a marker", "@cert-authority " + good),
            ("more hosts", "kinhin-1,* \(key)\n"), ("too long", good + String(repeating: "\n", count: 5000)),
        ] {
            try writePin(text)
            await assertNoConnection(why)
        }
        try writePin(good, mode: 0o644)
        await assertNoConnection("readable by others")
        try writePin(good)
        _ = try await execPinned(executor())
    }

    func testASymlinkADirectoryAndAFIFOAreRefused() async throws {
        let target = directory.appendingPathComponent("target")
        try Data("kinhin-1 \(key)\n".utf8).write(to: target)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        await assertNoConnection("a symlink")
        // Forgetting removes the link, not what it points at.
        await executor().forgetHostKey(vm: "kinhin-1")
        XCTAssertNil(try? FileManager.default.destinationOfSymbolicLink(atPath: file.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: target.path))

        try FileManager.default.createDirectory(
            at: file, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        await assertNoConnection("a directory")
        try FileManager.default.removeItem(at: file)
        XCTAssertEqual(mkfifo(file.path, 0o600), 0)
        await assertNoConnection("a FIFO")
    }

    func testAnUnsafeInstanceIDIsNeverLookedUp() async throws {
        // A well-formed pin one level up, where the id would lead.
        let outside = directory.appendingPathComponent("escape.known_hosts")
        try Data("../escape \(key)\n".utf8).write(to: outside)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: outside.path)
        await assertNoConnection(vm: "../escape", "an id that is a path")
        await executor().forgetHostKey(vm: "../escape")
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }

    // MARK: - Forgotten

    func testForgettingRemovesAPinKnownOnlyFromDisk() async throws {
        try await executor().pinHostKey(vm: "kinhin-1", publicKey: key)
        try await executor().pinHostKey(vm: "kinhin-2", publicKey: key)
        await executor().forgetHostKey(vm: "kinhin-1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        await assertNoConnection("forgotten")
        _ = try await execPinned(executor(), vm: "kinhin-2")
    }

    // MARK: - Required (`isolation: strict`)

    func testAVMWhosePinIsRequiredIsNeverConnectedToUnverified() async throws {
        let shell = FakeShell()
        let ssh = executor(shell)
        ssh.requireHostKeyPin(vm: "kinhin-1")
        func refused(_ why: String) async {
            do {
                _ = try await ssh.exec(vm: "kinhin-1", user: "admin", ip: "192.168.64.7", script: "true", timeout: 5)
                XCTFail("exec connected: \(why)")
            } catch TartError.hostKeyNotPinned {} catch { XCTFail("\(why): \(error)") }
            do {
                _ = try await ssh.stream(
                    vm: "kinhin-1", user: "admin", ip: "192.168.64.7", script: "true", timeout: 5, onOutput: { _ in })
                XCTFail("stream connected: \(why)")
            } catch TartError.hostKeyNotPinned {} catch { XCTFail("\(why): \(error)") }
        }
        await refused("no pin")
        try writePin("garbage")
        await refused("a changed pin")
        XCTAssertTrue(shell.calls.isEmpty, "\(shell.calls)")

        try await ssh.pinHostKey(vm: "kinhin-1", publicKey: key)
        _ = try await ssh.exec(vm: "kinhin-1", user: "admin", ip: "192.168.64.7", script: "true", timeout: 5)
        XCTAssertTrue(try XCTUnwrap(shell.calls.first).contains("StrictHostKeyChecking=yes"))
        // Teardown forgets the pin before the VM is gone; a stream that reconnects then is refused too.
        await ssh.forgetHostKey(vm: "kinhin-1")
        await refused("forgotten")

        _ = try await ssh.exec(vm: "kinhin-2", user: "admin", ip: "192.168.64.8", script: "true", timeout: 5)
        XCTAssertTrue(try XCTUnwrap(shell.calls.last).contains("StrictHostKeyChecking=no"), "other VMs as before")
    }

    /// A restarted daemon watches a working `strict` guest: verified against the pin on disk, and not at all without it.
    func testARestartedEngineOnlyTalksToAStrictGuestItCanVerify() async throws {
        for (mode, pinned) in [(IsolationMode.strict, true), (.strict, false), (.shared, false)] {
            let shell = FakeShell()
            if pinned { try await executor().pinHostKey(vm: "kinhin-1", publicKey: key) }
            let store = makeTestStore()
            var record = VMRecord(id: "kinhin-1", phase: .busy)
            record.runtimeID = .tart
            record.isolation = mode.rawValue
            record.ip = "192.168.64.7"
            record.runners = 1
            store.upsert(record)
            let tart = FakeTart()
            tart.vms["kinhin-1"] = TartVM(name: "kinhin-1", source: "base", status: "running")
            let github = FakeGitHub()
            github.register(name: "kinhin-1", busy: true)
            var config = makeTestConfig()
            config.isolation = mode
            let engine = FleetEngine(
                config: config, github: github, tart: tart, store: store, ssh: executor(shell), host: testHost,
                dependencies: .init(lifecycleDrainTimeout: .milliseconds(200)))
            await engine.recoverIfNeeded()
            let connects = pinned || mode != .strict
            if connects {
                try await waitUntil(timeout: 5) { !shell.calls.isEmpty }
                XCTAssertEqual(
                    shell.calls.allSatisfy { $0.contains("StrictHostKeyChecking=yes") }, pinned, "\(mode)")
            } else {
                try await Task.sleep(for: .milliseconds(300))
                XCTAssertTrue(shell.calls.isEmpty, "connected unverified: \(shell.calls)")
            }
            XCTAssertTrue(store.all.contains { $0.id == "kinhin-1" }, "its job keeps running")
            await engine.detachKeepingInstances()
            if pinned { await executor().forgetHostKey(vm: "kinhin-1") }
        }
    }
}
