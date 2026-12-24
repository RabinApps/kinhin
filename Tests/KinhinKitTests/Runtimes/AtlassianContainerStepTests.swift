import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Atlassian's runner over Apple containers: the same `tart` and `sshpass` calls as over Tart VMs, each step in a fresh
/// container, and none at all while `strict` does not serve that pairing.
final class AtlassianContainerStepTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private var shell: FakeShell!
    private var streamed: FakeShell!

    override func setUpWithError() throws {
        scratch = try OutsideRunnerScratch(diskGB: 80)
        try scratch.makeStepFolders()
        shell = FakeShell()
        shell.scriptedResponses = AppleContainerStepEnvironmentTests.answers(uname: "Linux")
        streamed = FakeShell()
    }

    override func tearDown() { scratch?.remove() }

    private func makeFrontEnd(served: Bool) -> AtlassianTartFrontEnd {
        var disk = OutsideRunnerDiskLimit(scratch.spec, layout: scratch.layout)
        disk.volumeSpace = { _, _ in 80 << 30 }
        return AtlassianTartFrontEnd(
            spec: scratch.spec, shares: scratch.shares,
            environment: AppleContainerStepEnvironmentTests.environment(shell, streamed: streamed),
            tools: .init(
                disk: disk, interval: .milliseconds(5),
                serves: { $0 == .bitbucketAppleContainer ? served : StepPairings.serves($0) }))
    }

    @discardableResult
    private func ask(_ frontEnd: AtlassianTartFrontEnd, _ request: OutsideRunnerRequest) async throws -> String {
        let output = CollectedOutput()
        _ = try await frontEnd.perform(request, output: output)
        return output.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One step as Atlassian's scripts make it, with a command in the build container.
    private func step(_ frontEnd: AtlassianTartFrontEnd, prefix: String) async throws -> String {
        try await ask(frontEnd, .list)
        for name in ["\(prefix)_clone", "\(prefix)_build"] { try await ask(frontEnd, .clone(name: name)) }
        try await ask(frontEnd, .run(name: "\(prefix)_build", shares: ["build", "tmp"].map(scratch.share)))
        let ip = try await ask(frontEnd, .ip(name: "\(prefix)_build"))
        try await ask(frontEnd, .ssh(ip: ip, command: "cd /x && it's"))
        try await ask(frontEnd, .stop(name: "\(prefix)_build"))
        try await ask(frontEnd, .delete(names: ["\(prefix)_clone", "\(prefix)_build"]))
        return ip
    }

    private var starts: [[String]] { shell.calls.filter { $0.contains("--detach") } }
    private var deletes: [[String]] { shell.calls.filter { $0.prefix(3) == [shell.bin, "delete", "--force"] } }

    func testAStepRunsInAContainerPreparedAsALinuxGuest() async throws {
        let frontEnd = makeFrontEnd(served: true)
        let ip = try await step(frontEnd, prefix: "u")
        XCTAssertEqual(ip, "192.0.2.1")
        XCTAssertEqual(starts.count, 1)
        let argv = try XCTUnwrap(starts.first)
        let work = scratch.shares.runnerWork.path
        XCTAssertTrue(argv.contains("\(work)/build:/Volumes/My Shared Files/build"), "\(argv)")
        XCTAssertTrue(argv.contains("\(scratch.layout.guestTemporary.path):/Volumes/My Shared Files/tmp"), "a copy")
        // The Linux preparation, with the chmod wrapper and without Tart's virtiofs mount, then the command as sshd
        // would run it.
        let scripts = shell.calls.compactMap { call in call.firstIndex(of: "<stdin>").map { call[$0 + 1] } }
        let prepared = try XCTUnwrap(scripts.first { $0.hasPrefix("failed()") })
        XCTAssertEqual(prepared, OutsideRunnerLinuxGuest.script(mounting: ""))
        XCTAssertTrue(prepared.contains(OutsideRunnerLinuxGuest.chmodWrapperPath))
        XCTAssertFalse(prepared.contains("virtiofs"))
        XCTAssertEqual(streamed.calls.last?.last, "exec /bin/zsh -c 'cd /x && it'\\''s' </dev/null\n")
        XCTAssertFalse(deletes.isEmpty, "deleted at the end of the step")
    }

    func testTwoStepsGetTwoFreshContainers() async throws {
        let frontEnd = makeFrontEnd(served: true)
        let first = try await step(frontEnd, prefix: "u1")
        try scratch.makeStepFolders()
        let deletedAfterFirst = deletes.count
        let second = try await step(frontEnd, prefix: "u2")
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(starts.count, 2)
        XCTAssertGreaterThan(deletedAfterFirst, 0)
        // The second container starts only after the first was deleted.
        let calls = shell.calls
        let secondStart = try XCTUnwrap(calls.lastIndex { $0.contains("--detach") })
        let firstDelete = try XCTUnwrap(calls.firstIndex { $0.prefix(3) == [shell.bin, "delete", "--force"] })
        XCTAssertLessThan(firstDelete, secondStart)
        // The first step's address is no longer this runner's container.
        do {
            try await ask(frontEnd, .ssh(ip: first, command: "true"))
            XCTFail("reached the old step")
        } catch {}
    }

    func testOnlyThisRunnersContainerIsReached() async throws {
        let frontEnd = makeFrontEnd(served: true)
        try await ask(frontEnd, .list)
        try await ask(frontEnd, .clone(name: "u_build"))
        try await ask(frontEnd, .run(name: "u_build", shares: [scratch.share("build")]))
        _ = try await ask(frontEnd, .ip(name: "u_build"))
        for other in ["192.0.2.9", "192.168.64.1", "127.0.0.1"] {
            do {
                try await ask(frontEnd, .ssh(ip: other, command: "true"))
                XCTFail("\(other) was reached")
            } catch {}
        }
    }

    /// The gate: until a live run has passed, no container is made for a step.
    func testNoContainerStartsWhileContainerStepsAreOff() async throws {
        let frontEnd = makeFrontEnd(served: false)
        try await ask(frontEnd, .list)
        try await ask(frontEnd, .clone(name: "u_build"))
        try await ask(frontEnd, .run(name: "u_build", shares: [scratch.share("build")]))
        do {
            _ = try await ask(frontEnd, .ip(name: "u_build"))
            XCTFail("an address was given")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Apple containers only once"), error.localizedDescription)
            XCTAssertTrue(error.localizedDescription.contains("live run"), error.localizedDescription)
        }
        XCTAssertTrue(starts.isEmpty)
        XCTAssertFalse(shell.calls.contains { $0.contains("image") && $0.contains("list") }, "not even prepared")
    }

    func testAnImageWithoutWhatTheRunnerNeedsFailsTheStepWithItsReason() async throws {
        shell.scriptedResponses =
            [
                ScriptedResponse(
                    whenContains: "failed()",
                    ShellResult(exitCode: 1, stdout: "", stderr: "kinhin: the image lacks rsync, which ..."))
            ] + AppleContainerStepEnvironmentTests.answers(uname: "Linux")
        let frontEnd = makeFrontEnd(served: true)
        try await ask(frontEnd, .list)
        try await ask(frontEnd, .clone(name: "u_build"))
        try await ask(frontEnd, .run(name: "u_build", shares: [scratch.share("build")]))
        do {
            _ = try await ask(frontEnd, .ip(name: "u_build"))
            XCTFail("an address was given")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("lacks rsync"), error.localizedDescription)
        }
        XCTAssertTrue(streamed.calls.isEmpty, "no command of the step ran")
    }
}

extension FakeShell {
    fileprivate var bin: String { "/usr/local/bin/container" }
}
