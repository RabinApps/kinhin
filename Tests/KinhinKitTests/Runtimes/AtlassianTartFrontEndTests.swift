import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class AtlassianTartFrontEndTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private var tart: FakeTart!
    private var ssh: FakeSSH!
    private let swept = Locked(0)

    override func setUpWithError() throws {
        scratch = try OutsideRunnerScratch(diskGB: 80)
        try scratch.makeStepFolders()
        tart = FakeTart()
        tart.vms = ["base-image": TartVM(name: "base-image", source: "local", status: "stopped")]
        ssh = FakeSSH()
    }

    override func tearDown() { scratch?.remove() }

    private func makeVM() -> AtlassianTartFrontEnd {
        let (ssh, swept) = (ssh!, swept)
        var disk = OutsideRunnerDiskLimit(scratch.spec, layout: scratch.layout)
        // As if mounted; `OutsideRunnerDiskLimitTests` is about the disk.
        disk.volumeSpace = { _, _ in 80 << 30 }
        return AtlassianTartFrontEnd(
            spec: scratch.spec, shares: scratch.shares,
            tools: .init(
                tart: tart, ssh: { _ in ssh }, disk: disk,
                sweep: { swept.withLock { $0 += 1 } },
                imageWindow: .milliseconds(50), sshWindow: .milliseconds(50), interval: .milliseconds(5)))
    }

    @discardableResult
    private func ask(_ vm: AtlassianTartFrontEnd, _ request: OutsideRunnerRequest) async throws -> (Int32, CollectedOutput) {
        let output = CollectedOutput()
        return (try await vm.perform(request, output: output), output)
    }

    private func address(_ vm: AtlassianTartFrontEnd, _ name: String) async throws -> String {
        try await ask(vm, .ip(name: name)).1.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func assertFails(_ vm: AtlassianTartFrontEnd, _ request: OutsideRunnerRequest, line: UInt = #line) async {
        do {
            _ = try await ask(vm, request)
            XCTFail("\(request) was done", line: line)
        } catch {}
    }

    /// Atlassian's order for one step.
    func testAStepGetsTwoVMsUnderTheInstancesOwnName() async throws {
        let vm = makeVM()
        try await ask(vm, .list)
        for name in ["u_clone", "u_build"] {
            try await ask(vm, .pull)
            try await ask(vm, .clone(name: name))
        }
        XCTAssertTrue(tart.cloneCalls.isEmpty, "made before it is needed")
        for name in ["u_clone", "u_build"] {
            try await ask(vm, .set(name: name))
            try await ask(vm, .run(name: name, shares: [scratch.share("build")]))
            let ip = try await address(vm, name)
            ssh.pinnedResult = ShellResult(exitCode: 3, stdout: "out", stderr: "err")
            let (status, output) = try await ask(vm, .ssh(ip: ip, command: "cd \"/a\" && it's"))
            XCTAssertEqual(status, 3)
            XCTAssertEqual(output.text, "out")
            XCTAssertEqual(output.stderr, Data("err".utf8))
            ssh.pinnedResult = nil
            try await ask(vm, .stop(name: name))
            try await ask(vm, .delete(names: [name]))
            XCTAssertNil(tart.vms[scratch.spec.id])
        }
        XCTAssertEqual(tart.cloneCalls.map(\.source), ["base-image", "base-image"])
        XCTAssertEqual(tart.cloneCalls.map(\.name), [scratch.spec.id, scratch.spec.id])
        XCTAssertEqual(tart.setCalls.map(\.cpu), [3, 3])
        XCTAssertEqual(tart.setCalls.map(\.memoryMB), [4096, 4096])
        XCTAssertEqual(tart.runNetworks, [.sealed, .sealed])
        XCTAssertEqual(tart.runMounts.first, ["build:\(scratch.shares.runnerWork.path)/build"])
        let exec = try XCTUnwrap(ssh.pinnedExecs.last)
        XCTAssertEqual(exec.script, "exec /bin/zsh -c 'cd \"/a\" && it'\\''s' </dev/null\n")
        XCTAssertGreaterThan(exec.timeout, 24 * 3600)
        let names = await vm.names
        XCTAssertEqual(names, [])
    }

    private func scriptOfSSH(_ vm: AtlassianTartFrontEnd, _ name: String, share: String = "build") async throws -> String {
        try await ask(vm, .run(name: name, shares: [scratch.share(share)]))
        let ip = try await address(vm, name)
        try await ask(vm, .ssh(ip: ip, command: "it's"))
        return try XCTUnwrap(ssh.pinnedExecs.last).script
    }

    func testOnlyTheCloneRunsOnTheVMsOwnDisk() async throws {
        let vm = makeVM()
        let plain = "exec /bin/zsh -c 'it'\\''s' </dev/null\n"
        for _ in 1...2 {
            try await ask(vm, .list)
            for name in ["u_clone", "u_build"] { try await ask(vm, .clone(name: name)) }
            let clone = try await scriptOfSSH(vm, "u_clone")
            XCTAssertEqual(clone, OutsideRunnerClone.script(command: "it's"))
            let build = try await scriptOfSSH(vm, "u_build")
            XCTAssertEqual(build, plain)
            try await ask(vm, .delete(names: ["u_clone", "u_build"]))
            try scratch.makeStepFolders()
        }
        // `clone: enabled: false`: no script lists, and the one VM builds.
        try await ask(vm, .clone(name: "u_build"))
        let build = try await scriptOfSSH(vm, "u_build")
        XCTAssertEqual(build, plain)
    }

    func testTheCloneScriptIsValidShell() async throws {
        let script = OutsideRunnerClone.script(command: "cd \"/a b\" && it's")
        let result = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertTrue(script.contains("/bin/zsh -c 'cd \"/a b\" && it'\\''s' </dev/null\n"))
    }

    func testUnknownNamesAndAddressesAreRefused() async throws {
        let vm = makeVM()
        for request: OutsideRunnerRequest in [
            .set(name: "x"), .run(name: "x", shares: []), .ip(name: "x"), .ssh(ip: "192.168.64.2", command: "id"),
        ] { await assertFails(vm, request) }
        try await ask(vm, .clone(name: "a"))
        try await ask(vm, .run(name: "a", shares: []))
        _ = try await address(vm, "a")
        await assertFails(vm, .ssh(ip: "10.0.0.1", command: "id"))
        // Deleting what it does not have touches nothing.
        try await ask(vm, .delete(names: ["other"]))
        XCTAssertNotNil(tart.vms[scratch.spec.id])
    }

    func testARefusedShareBootsNothing() async throws {
        let vm = makeVM()
        try await ask(vm, .clone(name: "a"))
        try await ask(vm, .run(name: "a", shares: [.init(name: "build", path: "/Users")]))
        await assertFails(vm, .ip(name: "a"))
        XCTAssertTrue(tart.runCalls.isEmpty)
    }

    func testAVMWithoutAHostKeyIsNotUsed() async throws {
        scratch.remove()
        scratch = try OutsideRunnerScratch(bootTimeout: 1)
        tart.hostKey = nil
        let vm = makeVM()
        try await ask(vm, .clone(name: "a"))
        try await ask(vm, .run(name: "a", shares: []))
        await assertFails(vm, .ip(name: "a"))
        XCTAssertTrue(ssh.pinnedExecs.isEmpty)
    }

    func testANewVMReplacesALeftover() async throws {
        tart.vms[scratch.spec.id] = TartVM(name: scratch.spec.id, source: "local", status: "running")
        let vm = makeVM()
        try await ask(vm, .clone(name: "a"))
        XCTAssertEqual(tart.deleteCalls, [scratch.spec.id])
        try await ask(vm, .run(name: "a", shares: []))
        _ = try await address(vm, "a")
        try await ask(vm, .list)
        XCTAssertNil(tart.vms[scratch.spec.id], "a new step ends the last one's VM")
    }

    func testAStepNeverGetsTheFoldersOfTheLastOne() async throws {
        let vm = makeVM()
        func step(_ name: String) async throws {
            try await ask(vm, .clone(name: name))
            try await ask(vm, .run(name: name, shares: [scratch.share("cache")]))
            _ = try await address(vm, name)
            try await ask(vm, .delete(names: [name]))
        }
        try await step("a")
        await assertFails(vm, .clone(name: "b"))
        await assertFails(vm, .set(name: "b"))
        try scratch.makeStepFolders()
        try await step("b")
        XCTAssertEqual(swept.withLock { $0 }, 2)
    }

    func testAStepWhoseVMWasNeverDeletedIsNotJoinedByTheNextOne() async throws {
        let vm = makeVM()
        try await ask(vm, .clone(name: "a"))
        try await ask(vm, .run(name: "a", shares: [scratch.share("cache")]))
        _ = try await address(vm, "a")
        await assertFails(vm, .clone(name: "b"))
        XCTAssertNil(tart.vms[scratch.spec.id])
        try scratch.makeStepFolders()
        try await ask(vm, .clone(name: "b"))
        let names = await vm.names
        XCTAssertEqual(names, ["b"])
    }

    func testAnImageThatIsBeingReplacedIsWaitedFor() async throws {
        let image = try XCTUnwrap(tart.vms.removeValue(forKey: "base-image"))
        let vm = makeVM()
        try await ask(vm, .clone(name: "a"))
        try await ask(vm, .run(name: "a", shares: []))
        tart.vms["base-image"] = image
        _ = try await address(vm, "a")

        tart.vms["base-image"] = nil
        try await ask(vm, .run(name: "a", shares: []))
        await assertFails(vm, .ip(name: "a"))
    }

    func testNothingBootsAfterClose() async throws {
        tart.blockNextSet()
        let vm = makeVM()
        try await ask(vm, .clone(name: "a"))
        try await ask(vm, .run(name: "a", shares: []))
        await tart.waitUntilSetParked()
        let closing = Task { await vm.close() }
        try await Task.sleep(for: .milliseconds(50))
        tart.releaseSet()
        await closing.value
        XCTAssertTrue(tart.runCalls.isEmpty)
        await assertFails(vm, .run(name: "a", shares: []))
        XCTAssertTrue(tart.runCalls.isEmpty)
    }

    func testTheRelayShellPassesBytesOnAndCanBeCancelled() async throws {
        let output = CollectedOutput()
        let shell = OutsideRunnerRelayShell(output: output)
        let result = try await shell.run(
            ["/bin/sh", "-c", #"cat; printf '\377\000\303' ; printf e >&2; exit 5"#], input: Data("in".utf8), cwd: nil,
            timeout: 30)
        XCTAssertEqual(result.exitCode, 5)
        XCTAssertEqual(output.stdout, Data("in".utf8) + Data([255, 0, 0xC3]))
        XCTAssertEqual(output.stderr, Data("e".utf8))

        let started = ContinuousClock.now
        let task = Task { try await shell.run(["/bin/sleep", "60"], input: Data(), cwd: nil, timeout: 90) }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        _ = await task.result
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(20))
    }

    // MARK: - Step boundaries

    /// A guest that changed its tools changed that VM alone: the same name started again is a new clone.
    func testANameStartedAgainGetsAFreshVM() async throws {
        let vm = makeVM()
        try await ask(vm, .clone(name: "a"))
        try await ask(vm, .run(name: "a", shares: []))
        let first = try await address(vm, "a")
        let deleted = tart.deleteCalls.count
        try await ask(vm, .run(name: "a", shares: []))
        let second = try await address(vm, "a")
        XCTAssertEqual(tart.cloneCalls.count, 2)
        XCTAssertEqual(tart.deleteCalls.count, deleted + 1, "the first VM is gone")
        // The earlier VM's address leads nowhere now.
        if first != second { await assertFails(vm, .ssh(ip: first, command: "id")) }
    }

    /// A step has two VMs at most. A third name is the next step, whose folders must be new.
    func testAThirdNameBeginsTheNextStep() async throws {
        let vm = makeVM()
        try await ask(vm, .list)
        for name in ["a", "b"] { try await ask(vm, .clone(name: name)) }
        try await ask(vm, .run(name: "b", shares: [scratch.share("cache")]))
        _ = try await address(vm, "b")
        await assertFails(vm, .clone(name: "c"))
        XCTAssertNil(tart.vms[scratch.spec.id], "the last step's VM is gone")
        await assertFails(vm, .run(name: "b", shares: [scratch.share("cache")]))
        try scratch.makeStepFolders()
        try await ask(vm, .clone(name: "c"))
        let names = await vm.names
        XCTAssertEqual(names, ["c"])
    }
}
