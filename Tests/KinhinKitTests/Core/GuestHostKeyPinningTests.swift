import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Records pin / forget / unpinned notes instead of touching ssh or the disk.
private final class PinSpy: SSHExecuting, Sendable {
    private let state = Mutex(
        (pinned: [String: String](), forgotten: [String](), unpinned: [String: String](), softnet: [String: Bool]()))
    var pinned: [String: String] { state.withLock { $0.pinned } }
    var forgotten: [String] { state.withLock { $0.forgotten } }
    var unpinned: [String: String] { state.withLock { $0.unpinned } }
    var softnet: [String: Bool] { state.withLock { $0.softnet } }

    func exec(vm: String, user: String, ip: String, script: String, timeout: TimeInterval) async throws -> ShellResult {
        ShellResult(exitCode: 0, stdout: "", stderr: "")
    }
    func allowKeys(_ key: String) async throws {}
    func pinHostKey(vm: String, publicKey: String) async throws { state.withLock { $0.pinned[vm] = publicKey } }
    func forgetHostKey(vm: String) async { state.withLock { $0.forgotten.append(vm) } }
    func noteHostKeyUnpinned(vm: String, reason: String, softnet: Bool) async {
        state.withLock {
            $0.unpinned[vm] = reason
            $0.softnet[vm] = softnet
        }
    }
}

final class GuestHostKeyPinningTests: XCTestCase {
    private let key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAbCdEfGhIjKlMnOpQrStUvWxYz0123456789abcdefgh"

    private func tempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-pin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }  // test cleanup
        return dir
    }

    private func executor(_ shell: FakeShell, _ dir: URL) -> SSHExecutor {
        SSHExecutor(
            shell: shell, user: "admin", knownHostsDirectory: dir.appendingPathComponent("hosts"),
            fallbackMarker: dir.appendingPathComponent("marker"))
    }

    // MARK: - A stopped agent

    /// A daemon that restarts while a shared guest registers finds its agent stopped. The VM it pinned stays usable,
    /// strictly checked against that pin, without waiting out the window and without a false "unverified" mark.
    func testAPinnedVMWhoseAgentIsStoppedKeepsItsPin() async throws {
        let dir = try tempDirectory()
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 1, stdout: "", stderr: "no agent")
        let tart = try TartController(configuredPath: "/usr/bin/true", shell: shell)
        try await executor(shell, dir).pinHostKey(vm: "kinhin-1", publicKey: key)

        let restarted = executor(shell, dir)
        let started = Date()
        try await GuestHostKeyPinning.pin(
            vm: "kinhin-1", tart: tart, ssh: restarted, softnet: true, window: 60, interval: .seconds(1),
            required: true)
        XCTAssertLessThan(Date().timeIntervalSince(started), 30, "the window was waited out")
        XCTAssertNil(GuestHostKeyPinning.recordedFallback(marker: dir.appendingPathComponent("marker")))
        _ = try await restarted.exec(vm: "kinhin-1", user: "admin", ip: "10.0.0.2", script: "true", timeout: 5)
        let argv = try XCTUnwrap(shell.calls.last).joined(separator: " ")
        XCTAssertTrue(argv.contains("StrictHostKeyChecking=yes"), argv)
    }

    func testAnUnpinnedVMWhoseAgentIsStoppedIsStillRefusedUnderStrict() async throws {
        let dir = try tempDirectory()
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 1, stdout: "", stderr: "no agent")
        let tart = try TartController(configuredPath: "/usr/bin/true", shell: shell)
        do {
            try await GuestHostKeyPinning.pin(
                vm: "kinhin-1", tart: tart, ssh: executor(shell, dir), softnet: true, window: 0,
                interval: .milliseconds(1), required: true)
            XCTFail("a VM without a pin was accepted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("isolation: strict"), error.localizedDescription)
        }
    }

    // MARK: - Parsing and the guest script

    func testParseHostKeyTakesTheEd25519LineAndDropsTheComment() {
        XCTAssertEqual(GuestHostKeyPinning.parseHostKey("\(key) root@guest\n"), key)
        XCTAssertEqual(GuestHostKeyPinning.parseHostKey("noise\n\(key)\n"), key)
        XCTAssertNil(GuestHostKeyPinning.parseHostKey(""))
        XCTAssertNil(GuestHostKeyPinning.parseHostKey("ssh-rsa AAAAB3Nza root@guest"))
        XCTAssertNil(GuestHostKeyPinning.parseHostKey("ssh-ed25519 AAAA\"; rm -rf / #"))
    }

    func testTheRotateScriptReplacesEveryHostKeyAndPrintsTheEd25519One() {
        let script = GuestHostKeyPinning.rotateScript
        let removed = script.range(of: "rm -f /etc/ssh/ssh_host_*_key")?.lowerBound
        let generated = script.range(of: "ssh-keygen -A")?.lowerBound
        let printed = script.range(of: "cat /etc/ssh/ssh_host_ed25519_key.pub")?.lowerBound
        XCTAssertNotNil(removed)
        XCTAssertTrue(try XCTUnwrap(removed) < XCTUnwrap(generated))
        XCTAssertTrue(try XCTUnwrap(generated) < XCTUnwrap(printed))
        XCTAssertTrue(script.contains("systemctl restart ssh"), "a Linux sshd service must reload its keys")
    }

    func testTartControllerRunsTheRotationAndHardeningThroughTheGuestAgent() async throws {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 0, stdout: "\(key) root@guest\n", stderr: "")
        let tart = try TartController(configuredPath: "/usr/bin/true", shell: shell)
        let returned = try await tart.rotateGuestHostKey(vm: "kinhin-1")
        XCTAssertEqual(returned, key)
        try await tart.hardenGuestSSH(vm: "kinhin-1")

        let calls = shell.calls
        XCTAssertEqual(Array(calls[0].prefix(4)), ["/usr/bin/true", "exec", "kinhin-1", "bash"])
        XCTAssertEqual(calls[0].last, GuestHostKeyPinning.rotateScript)
        XCTAssertEqual(calls[1].last, RunnerBootstrap.sshHardeningScript())
    }

    func testTartControllerRejectsAnAnswerWithoutAHostKey() async throws {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 0, stdout: "garbage", stderr: "")
        let tart = try TartController(configuredPath: "/usr/bin/true", shell: shell)
        do {
            _ = try await tart.rotateGuestHostKey(vm: "kinhin-1")
            XCTFail("a missing key must not read as success")
        } catch {}
    }

    // MARK: - SSHExecutor

    func testAPinnedInstanceIsConnectedToWithStrictCheckingAgainstItsOwnKnownHostsFile() async throws {
        let dir = try tempDirectory()
        let shell = FakeShell()
        let ssh = executor(shell, dir)
        try await ssh.pinHostKey(vm: "kinhin-7", publicKey: key)
        _ = try await ssh.exec(vm: "kinhin-7", user: "admin", ip: "192.168.64.7", script: "true", timeout: 5)

        let argv = try XCTUnwrap(shell.calls.first)
        let file = dir.appendingPathComponent("hosts/kinhin-7.known_hosts")
        XCTAssertTrue(argv.contains("StrictHostKeyChecking=yes"))
        XCTAssertTrue(argv.contains("HostKeyAlias=kinhin-7"))
        XCTAssertTrue(argv.contains("UserKnownHostsFile=\(file.path)"))
        XCTAssertFalse(argv.contains("StrictHostKeyChecking=no"))
        XCTAssertFalse(argv.contains("UserKnownHostsFile=/dev/null"))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "kinhin-7 \(key)\n")
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
        let dirMode =
            try FileManager.default.attributesOfItem(atPath: file.deletingLastPathComponent().path)[
                .posixPermissions] as? Int
        XCTAssertEqual(dirMode, 0o700)
    }

    func testAnUnpinnedInstanceKeepsTheOldBehaviourAndAPinDoesNotLeakToOtherInstances() async throws {
        let dir = try tempDirectory()
        let shell = FakeShell()
        let ssh = executor(shell, dir)
        try await ssh.pinHostKey(vm: "kinhin-1", publicKey: key)
        _ = try await ssh.exec(vm: "kinhin-2", user: "admin", ip: "192.168.64.9", script: "true", timeout: 5)
        let argv = try XCTUnwrap(shell.calls.first)
        XCTAssertTrue(argv.contains("StrictHostKeyChecking=no"))
        XCTAssertTrue(argv.contains("UserKnownHostsFile=/dev/null"))
    }

    func testForgettingAnInstanceDeletesItsKnownHostsFile() async throws {
        let dir = try tempDirectory()
        let ssh = executor(FakeShell(), dir)
        try await ssh.pinHostKey(vm: "kinhin-1", publicKey: key)
        let file = dir.appendingPathComponent("hosts/kinhin-1.known_hosts")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        await ssh.forgetHostKey(vm: "kinhin-1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testMalformedKeysAndUnsafeIDsAreNotPinned() async throws {
        let ssh = executor(FakeShell(), try tempDirectory())
        for bad in ["ssh-rsa AAAAB3Nza", "ssh-ed25519 not$base64", ""] {
            do {
                try await ssh.pinHostKey(vm: "kinhin-1", publicKey: bad)
                XCTFail("pinned '\(bad)'")
            } catch {}
        }
        do {
            try await ssh.pinHostKey(vm: "../escape", publicKey: key)
            XCTFail("pinned an id that is a path")
        } catch {}
    }

    func testAnUnpinnedConnectionIsRecordedForDoctorAndAPinClearsIt() async throws {
        let dir = try tempDirectory()
        let ssh = executor(FakeShell(), dir)
        let marker = dir.appendingPathComponent("marker")
        await ssh.noteHostKeyUnpinned(vm: "kinhin-1", reason: "the guest agent did not answer", softnet: false)
        XCTAssertEqual(
            GuestHostKeyPinning.recordedFallback(marker: marker), "kinhin-1: the guest agent did not answer")
        try await ssh.pinHostKey(vm: "kinhin-2", publicKey: key)
        XCTAssertNil(GuestHostKeyPinning.recordedFallback(marker: marker))
    }

    func testEveryUnverifiedInstanceIsLogged() async throws {
        let ssh = executor(FakeShell(), try tempDirectory())
        let ids = (1...3).map { "kinhin-\($0)-\(UUID().uuidString)" }
        for id in ids { await ssh.noteHostKeyUnpinned(vm: id, reason: "no agent", softnet: true) }
        let warned = Log.snapshot(limit: 1000).filter { $0.level == "warn" }.map(\.component)
        for id in ids { XCTAssertEqual(warned.filter { $0 == id }.count, 1, "no once-per-process limit") }
    }

    func testTheWarningOnlyAdvisesSoftnetForAVMBootedWithoutIt() {
        let isolated = GuestHostKeyPinning.unpinnedWarning(reason: "no agent", softnet: true)
        XCTAssertTrue(isolated.contains("connecting without host key verification"))
        XCTAssertTrue(isolated.contains("runs behind Softnet"))
        XCTAssertFalse(isolated.contains("set tart_softnet"))
        let shared = GuestHostKeyPinning.unpinnedWarning(reason: "no agent", softnet: false)
        XCTAssertTrue(shared.contains("set tart_softnet: true"))
    }

    func testDoctorDoesNotAdviseSoftnetWhenItIsAlreadyOn() throws {
        var config = makeTestConfig()
        config.tartSoftnet = true
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: config, softnetInstalled: true, hostKeyUnpinned: "kinhin-1: no agent"))
        let warning = try XCTUnwrap(section.warnings.first { $0.contains("host key could not be pinned") })
        XCTAssertTrue(warning.contains("Softnet keeps other runner VMs off its network"))
        XCTAssertFalse(warning.contains("tart_softnet: true"))
    }

    func testDoctorWarnsWhenTheHostKeyCouldNotBePinned() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: makeTestConfig(), softnetInstalled: true, hostKeyUnpinned: "kinhin-1: no agent"))
        XCTAssertEqual(section.hostKeyUnpinned, "kinhin-1: no agent")
        XCTAssertTrue(section.warnings.contains { $0.contains("host key could not be pinned") })
        XCTAssertTrue(section.warnings.contains { $0.contains("set tart_softnet: true (docs/security.md)") })
        XCTAssertTrue(section.ok, "an advisory never blocks readiness")
        let clean = try XCTUnwrap(DoctorReportBuilder.securitySection(config: makeTestConfig(), softnetInstalled: true))
        XCTAssertNil(clean.hostKeyUnpinned)
    }

    // MARK: - TartRuntime wiring

    func testAwaitReadyPinsTheKeyTheGuestAgentReturnedAndTeardownForgetsIt() async throws {
        let tart = FakeTart()
        tart.hostKey = key
        let ssh = PinSpy()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 30 }, ssh: ssh)
        _ = try await runtime.awaitReady(id: "kinhin-1", timeout: 5)
        XCTAssertEqual(ssh.pinned["kinhin-1"], key)
        XCTAssertEqual(tart.rotateCalls, ["kinhin-1"])
        try await runtime.teardown(id: "kinhin-1")
        XCTAssertEqual(ssh.forgotten, ["kinhin-1"])
    }

    func testWithoutAgentSupportTheRuntimeFallsBackAndSaysSo() async throws {
        let ssh = PinSpy()
        let tart = FakeTart()
        tart.hostKey = nil
        let runtime = TartRuntime(tart: tart, bootTimeout: { 30 }, ssh: ssh)
        let ip = try await runtime.awaitReady(id: "kinhin-1", timeout: 5)
        XCTAssertNotNil(ip, "an unverifiable host key never blocks the boot")
        XCTAssertTrue(ssh.pinned.isEmpty)
        XCTAssertNotNil(ssh.unpinned["kinhin-1"])
        XCTAssertEqual(ssh.softnet["kinhin-1"], false)
    }

    func testTheRuntimeReportsSoftnetForAVMItsRouteOrControllerIsolates() async throws {
        func reported(_ policy: IsolationPolicy, controller: Bool) async throws -> Bool? {
            let tart = FakeTart()
            tart.bootsWithSoftnet = controller
            tart.hostKey = nil
            let ssh = PinSpy()
            let runtime = TartRuntime(tart: tart, bootTimeout: { 30 }, ssh: ssh)
            let route = RepoRoute(
                repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, isolation: policy)
            try await runtime.provision(id: "kinhin-1", route: route)
            _ = try await runtime.awaitReady(id: "kinhin-1", timeout: 5)
            return ssh.softnet["kinhin-1"]
        }
        // Not `strict`, which connects to no VM it cannot verify, so it never reaches the warning.
        let isolated = IsolationPolicy.make(.shared, explicit: true).requiringSoftnet()
        let none = IsolationPolicy.make(.off, explicit: true)
        let fromRoute = try await reported(isolated, controller: false)
        let fromController = try await reported(none, controller: true)
        let neither = try await reported(none, controller: false)
        XCTAssertEqual(fromRoute, true)
        XCTAssertEqual(fromController, true)
        XCTAssertEqual(neither, false)
    }

    func testBootsAndBakesWaitNinetySecondsForTheGuestAgent() {
        XCTAssertEqual(TartRuntime(tart: FakeTart(), bootTimeout: { 300 }).hostKeyWindow, 90)
        XCTAssertEqual(ImagePreparer(tart: FakeTart(), ssh: FakeSSH()).hostKeyWindow, 90)
    }

    func testAnAgentThatNeverAnswersFallsBackAfterTheWindow() async throws {
        let tart = FakeTart()
        tart.failNext("rotate", stderr: "agent not running")
        let ssh = PinSpy()
        let runtime = TartRuntime(
            tart: tart, bootTimeout: { 30 }, ssh: ssh, hostKeyWindow: 0.05, hostKeyInterval: .milliseconds(10))
        _ = try await runtime.awaitReady(id: "kinhin-1", timeout: 5)
        XCTAssertGreaterThanOrEqual(tart.rotateCalls.count, 2, "retries while the agent comes up")
        XCTAssertTrue(ssh.unpinned["kinhin-1", default: ""].contains("agent not running"))
    }

    func testAStrictInstanceNeverFallsBackToAnUnverifiedConnection() async throws {
        let route = RepoRoute(
            repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30,
            isolation: .make(.strict, explicit: false, origin: .unknown))
        let tart = FakeTart()
        tart.hostKey = nil
        let ssh = PinSpy()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 30 }, ssh: ssh)
        try await runtime.provision(id: "kinhin-1", route: route)
        do {
            _ = try await runtime.awaitReady(id: "kinhin-1", timeout: 5)
            XCTFail("a strict VM with no pinned key is not ready")
        } catch let error as TartError {
            XCTAssertTrue(error.localizedDescription.contains("host key"), error.localizedDescription)
        }
        XCTAssertTrue(ssh.pinned.isEmpty)
        XCTAssertTrue(ssh.unpinned.isEmpty, "no unverified connection was set up")
    }

    // MARK: - Image bake ordering

    /// Snapshots the tart event log at each SSH exec, to prove what ran before it.
    private final class OrderSSH: SSHExecuting, Sendable {
        let tart: FakeTart
        private let seen = Mutex<[[String]]>([])
        init(tart: FakeTart) { self.tart = tart }
        var eventsAtEachExec: [[String]] { seen.withLock { $0 } }
        func exec(vm: String, user: String, ip: String, script: String, timeout: TimeInterval) async throws
            -> ShellResult
        {
            seen.withLock { $0.append(tart.events) }
            return ShellResult(exitCode: 0, stdout: script == "uname -s" ? "Darwin" : "ok", stderr: "")
        }
        func allowKeys(_ key: String) async throws {}
    }

    func testTheBakeClosesPasswordLoginThroughTheAgentBeforeAnySSHConnection() async throws {
        let tart = FakeTart()
        tart.hostKey = key
        let ssh = OrderSSH(tart: tart)
        let preparer = ImagePreparer(tart: tart, ssh: ssh)
        try await preparer.run(
            ImagePreparer.Options(
                storedTokens: [.github]))
        let scratch = try XCTUnwrap(tart.cloneCalls.first?.name)
        let expected = ["run:\(scratch)", "installKey:\(scratch)", "harden:\(scratch)", "rotate:\(scratch)"]
        let first = try XCTUnwrap(ssh.eventsAtEachExec.first)
        XCTAssertEqual(first, expected, "hardening and host key rotation come before the first SSH exec")
        XCTAssertTrue(ssh.eventsAtEachExec.allSatisfy { $0 == expected })
    }

    func testAFailedAgentHardeningDoesNotFailTheBakeBecauseThePrepareScriptRetriesIt() async throws {
        let tart = FakeTart()
        tart.failNext("harden", stderr: "no agent")
        let ssh = FakeSSH()
        let preparer = ImagePreparer(tart: tart, ssh: ssh)
        try await preparer.run(
            ImagePreparer.Options(
                storedTokens: [.github]))
        // The verification stays in the SSH-delivered prepare script either way.
        let prepare = try XCTUnwrap(ssh.scripts.first { $0.contains("000-kinhin-hardening.conf") })
        XCTAssertTrue(prepare.contains("\"$SSHD\" -T"))
        XCTAssertTrue(prepare.contains("passwordauthentication no"))
    }

    func testTheBakeSkipsHardeningThroughTheAgentWhenTheAgentTookNoKey() async throws {
        let tart = FakeTart()
        tart.failNext("installKey", stderr: "no agent")
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.guestKeyAttempts = 1
        preparer.guestKeyRetryDelay = .zero
        try await preparer.run(
            ImagePreparer.Options(
                storedTokens: [.github]))
        XCTAssertTrue(tart.hardenCalls.isEmpty)
    }
}
