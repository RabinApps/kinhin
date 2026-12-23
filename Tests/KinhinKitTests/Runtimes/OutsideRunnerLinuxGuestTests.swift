import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A Bitbucket step in a Linux Tart VM: what the helper does to the guest before the step, and that it does nothing of
/// it while `OutsideRunner.servesLinuxSteps` is off.
final class OutsideRunnerLinuxGuestTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private var tart: FakeTart!
    private var ssh: FakeSSH!

    override func setUpWithError() throws {
        scratch = try OutsideRunnerScratch(diskGB: 80)
        try scratch.makeStepFolders()
        tart = FakeTart()
        tart.vms = ["base-image": TartVM(name: "base-image", source: "local", status: "stopped")]
        ssh = FakeSSH()
    }

    override func tearDown() { scratch?.remove() }

    private func makeVM(linuxSteps: Bool) -> AtlassianTartFrontEnd {
        let ssh = ssh!
        var disk = OutsideRunnerDiskLimit(scratch.spec, layout: scratch.layout)
        disk.volumeSpace = { _, _ in 80 << 30 }
        return AtlassianTartFrontEnd(
            spec: scratch.spec, shares: scratch.shares,
            tart: tart, ssh: { _ in ssh }, disk: disk, imageWindow: .milliseconds(50),
            sshWindow: .milliseconds(50), interval: .milliseconds(5), linuxSteps: linuxSteps)
    }

    @discardableResult
    private func ask(_ vm: AtlassianTartFrontEnd, _ request: OutsideRunnerRequest) async throws -> CollectedOutput {
        let output = CollectedOutput()
        _ = try await vm.perform(request, output: output)
        return output
    }

    /// Boots the clone VM of a step and runs one command in it.
    private func cloneStep(_ vm: AtlassianTartFrontEnd) async throws {
        try await ask(vm, .list)
        for name in ["u_clone", "u_build"] { try await ask(vm, .clone(name: name)) }
        try await ask(vm, .run(name: "u_clone", shares: [scratch.share("build")]))
        let ip = try await ask(vm, .ip(name: "u_clone")).text.trimmingCharacters(in: .whitespacesAndNewlines)
        try await ask(vm, .ssh(ip: ip, command: "it's"))
    }

    /// What the helper runs in a Linux Tart VM before the step.
    private static var tartScript: String {
        OutsideRunnerLinuxGuest.script(
            mounting: TartStepEnvironment(
                id: "x", image: "i", cpu: 1, memoryMB: 1, diskGB: nil, bootTimeout: 1, tart: FakeTart(),
                ssh: { _ in FakeSSH() }
            ).mountCommands(for: .linux, root: "\"$shares\""))
    }

    private var linuxGuest: ShellResult { ShellResult(exitCode: 0, stdout: "Linux\n", stderr: "") }

    func testALinuxVMIsPreparedBeforeTheStepAndClonesInPlace() async throws {
        ssh.pinnedResultByScript = ["uname -s\n": linuxGuest]
        let vm = makeVM(linuxSteps: true)
        try await cloneStep(vm)
        let scripts = ssh.pinnedExecs.map(\.script)
        XCTAssertEqual(scripts.count, 3, "\(scripts)")
        XCTAssertEqual(scripts.first, "uname -s\n")
        XCTAssertEqual(scripts[1], Self.tartScript)
        // Not `OutsideRunnerClone`, whose disk image is macOS's.
        XCTAssertEqual(scripts.last, "exec /bin/zsh -c 'it'\\''s' </dev/null\n")
        XCTAssertEqual(tart.runNetworks, [.sealed])
    }

    func testAMacOSVMIsNotTouched() async throws {
        ssh.pinnedResultByScript = ["uname -s\n": ShellResult(exitCode: 0, stdout: "Darwin\n", stderr: "")]
        let vm = makeVM(linuxSteps: true)
        try await cloneStep(vm)
        let scripts = ssh.pinnedExecs.map(\.script)
        XCTAssertEqual(scripts.count, 2, "\(scripts)")
        XCTAssertFalse(scripts.contains(Self.tartScript))
        XCTAssertEqual(scripts.last, OutsideRunnerClone.script(command: "it's"))
    }

    /// The gate: until a live run has passed, a Linux VM gets no command of the step.
    func testALinuxVMIsRefusedWhileLinuxStepsAreOff() async throws {
        ssh.pinnedResultByScript = ["uname -s\n": linuxGuest]
        let vm = makeVM(linuxSteps: false)
        do {
            try await cloneStep(vm)
            XCTFail("the step ran")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("live run"), error.localizedDescription)
        }
        XCTAssertEqual(ssh.pinnedExecs.map(\.script), ["uname -s\n"])
    }

    func testAFailedPreparationFailsTheStepWithItsReason() async throws {
        ssh.pinnedResultByScript = [
            "uname -s\n": linuxGuest,
            "failed()": ShellResult(exitCode: 1, stdout: "", stderr: "kinhin: the image lacks rsync"),
        ]
        let vm = makeVM(linuxSteps: true)
        do {
            try await cloneStep(vm)
            XCTFail("the step ran")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("lacks rsync"), error.localizedDescription)
        }
        XCTAssertFalse(ssh.pinnedExecs.contains { $0.script.contains("it'\\''s") })
    }

    func testTheScriptIsValidShellAndDoesWhatMacOSDoesByItself() async throws {
        let script = Self.tartScript
        let result = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertTrue(
            script.contains(
                "sudo -n mount -t virtiofs com.apple.virtio-fs.automount \"$shares\""), script)
        XCTAssertTrue(script.contains("shares='/Volumes/My Shared Files'"), script)
        XCTAssertEqual(
            OutsideRunnerLinuxGuest.shares, OutsideRunnerClone.folder.replacingOccurrences(of: "/build", with: ""))
        XCTAssertTrue(script.contains("[ -x /bin/zsh ]"))
        XCTAssertTrue(
            script.contains("sudo -n tee \(OutsideRunnerLinuxGuest.chmodWrapperPath)"), "a share's top folder")
        XCTAssertTrue(script.contains("for tool in git rsync"))
        XCTAssertTrue(script.contains("/etc/zsh/zshenv"))
        XCTAssertTrue(script.contains("$HOME/.zprofile"))
        XCTAssertTrue(OutsideRunnerLinuxGuest.isLinux("Linux\n"))
        XCTAssertFalse(OutsideRunnerLinuxGuest.isLinux("Darwin\n"))
        XCTAssertFalse(OutsideRunnerLinuxGuest.isLinux(""))
    }

    /// kinhin's own Linux bake for Bitbucket gives the image what the check asks for.
    func testTheBitbucketBakeInstallsWhatTheStepNeeds() {
        let bake = RunnerBootstrap.tartLinuxBitbucketRunnerInstallScript(version: "6.0.8", jdkVersion: "25.0.4.1+1")
        for tool in OutsideRunnerLinuxGuest.tools + ["zsh"] {
            XCTAssertTrue(bake.contains("command -v \(tool) >/dev/null 2>&1 || need=\"$need \(tool)\""), tool)
        }
    }

    /// The line it adds to `/etc/zsh/zshenv` reads what Atlassian's runner writes, in zsh and sh alike.
    func testTheZshenvLineSourcesTheRunnersVariables() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("zshenv-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }  // scratch; a leftover is harmless
        let file = folder.appendingPathComponent("zshenv")
        try Data("export BITBUCKET_BUILD_NUMBER=\"7\"\n".utf8).write(to: file)
        let line = OutsideRunnerLinuxGuest.zshenvLine.replacingOccurrences(of: "/etc/zshenv", with: file.path)
        let result = try await Shell().run(
            ["/bin/sh", "-c", line + "\necho \"$BITBUCKET_BUILD_NUMBER\""], cwd: nil, timeout: 10)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "7", result.stderr)
    }
}
