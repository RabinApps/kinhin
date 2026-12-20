import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `TartRuntime` for an instance whose runner stays on this Mac.
final class TartOutsideInstanceTests: XCTestCase {
    private let tart = FakeTart()
    private let outside = FakeOutsideRunners()
    private let ssh = FakeSSH()
    private let id = "kinhin-1717000000-0a1b2c3d"

    private func makeRuntime() -> TartRuntime {
        tart.strictMissing = true
        tart.seed(TartVM(name: "tahoe-base", source: "local", status: "stopped"))
        return TartRuntime(
            tart: tart, bootTimeout: { 30 }, ssh: ssh, cpuCount: { 6 }, memoryMB: { 12288 }, diskGB: { 90 },
            reserveDiskGB: { 25 }, outside: outside)
    }

    private func route(image: String = "tahoe-base") -> RepoRoute {
        RepoRoute(
            repo: "", image: image, ephemeral: true, bootTimeout: 42,
            isolation: IsolationPolicy.make(.strict, explicit: false), outsideRunner: true)
    }

    func testProvisionWritesTheSpecAndStartsNoVM() async throws {
        let runtime = makeRuntime()
        try await runtime.provision(id: id, route: route())
        let ip = try await runtime.awaitReady(id: id, timeout: 1)
        XCTAssertNil(ip)
        XCTAssertTrue(tart.cloneCalls.isEmpty && tart.runCalls.isEmpty)
        let spec = try XCTUnwrap(outside.specs[id])
        XCTAssertEqual([spec.cpu, spec.memoryMB, spec.diskGB, spec.bootTimeout], [6, 12288, 90, 42])
        XCTAssertEqual(spec.reserveDiskGB, 25)
        XCTAssertEqual(spec.image, "tahoe-base")
        XCTAssertTrue(spec.program.hasSuffix("host-runner/bitbucket-runner"), spec.program)
    }

    func testWhatIsMissingIsNamedBeforeAnythingIsWritten() async throws {
        let runtime = makeRuntime()
        for (missing, image, expected) in [
            ("the runner is gone: kinhin setup repair host-agent", "tahoe-base", "kinhin setup repair host-agent"),
            (nil, "nowhere", "kinhin image prepare"),
        ] as [(String?, String, String)] {
            outside.missing = missing
            do {
                try await runtime.provision(id: id, route: route(image: image))
                XCTFail("provisioned")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains(expected), error.localizedDescription)
            }
        }
        XCTAssertTrue(outside.events.isEmpty)
    }

    func testItsStateIsTheHelpersAndNotTheVMs() async throws {
        let runtime = makeRuntime()
        outside.seed(id)
        tart.seed(TartVM(name: "kinhin-vm", source: "local", status: "running"))
        var states = try await runtime.states(of: [id, "kinhin-vm", "kinhin-none"])
        XCTAssertEqual(states, [id: .running, "kinhin-vm": .running, "kinhin-none": .gone])
        // Between a step's clone and its boot the VM is stopped, and the instance is not.
        tart.seed(TartVM(name: id, source: "local", status: "stopped"))
        let during = try await runtime.state(id: id)
        XCTAssertEqual(during, .running)
        let ids = try await runtime.existingInstanceIDs()
        XCTAssertEqual(ids.filter { $0 == id }.count, 1, "its VM and its directory are one instance")

        outside.crash(id)
        states = try await runtime.states(of: [id])
        XCTAssertEqual(states, [id: .stopped])
    }

    func testAFailedListingOfTheDirectoriesIsNotNoInstances() async {
        let runtime = makeRuntime()
        outside.failListing = true
        do {
            _ = try await runtime.existingInstanceIDs()
            XCTFail("listed")
        } catch {}
    }

    func testNoScriptRunsForIt() async throws {
        let runtime = makeRuntime()
        outside.seed(id)
        do {
            _ = try await runtime.execRegistration(id, ip: "10.0.0.2", "id", timeout: 1)
            XCTFail("ran")
        } catch TartError.outsideRunnerUnavailable {}
        do {
            try await runtime.streamExec(id, ip: "10.0.0.2", "id", timeout: 1) { _ in }
            XCTFail("streamed")
        } catch StepLogStreamError.unsupported {}
        do {
            _ = try await runtime.registrationScript(
                forge: FakeGitea(), token: "", name: id, runnerCount: 1, route: route(), labels: nil)
            XCTFail("scripted")
        } catch TartError.outsideRunnerUnavailable {}
        XCTAssertTrue(ssh.scripts.isEmpty)
    }

    func testARepeatedRegistrationReplacesTheHelper() async throws {
        let runtime = makeRuntime()
        outside.seed(id)
        try await runtime.startOutsideRunner(id: id, runner: id, bundle: "new")
        XCTAssertEqual(outside.events, ["stop:\(id)", "start:\(id):\(id)"])
    }

    func testTeardownStopsTheHelperFirstAndCanBeRepeated() async throws {
        let runtime = makeRuntime()
        outside.seed(id)
        tart.seed(TartVM(name: id, source: "local", status: "running"))
        tart.failNext("delete", stderr: "busy")
        do {
            try await runtime.teardown(id: id)
            XCTFail("the VM is still there")
        } catch {}
        XCTAssertNotNil(outside.specs[id], "kept, so the retry still knows what it is")

        try await runtime.teardown(id: id)
        XCTAssertEqual(outside.events, ["stop:\(id)", "stop:\(id)", "remove:\(id)"])
        XCTAssertNil(tart.vms[id])
        try await runtime.teardown(id: id)
    }

    /// The real directories, with no helper started.
    func testTheRealOneKeepsItsStateOnDisk() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-outside-\(UUID().uuidString)")
        defer { XCTAssertNoThrow(try FileManager.default.removeItem(at: base)) }
        let live = LiveOutsideRunners(base: base)
        XCTAssertEqual(try live.existingIDs(), [])
        let spec = OutsideRunner.Spec(
            id: id, image: "tahoe-base", cpu: 4, memoryMB: 8192, diskGB: nil, tartPath: nil, bootTimeout: 42,
            program: "/nowhere")
        try live.prepare(spec)
        try live.prepare(spec)
        XCTAssertEqual(try live.existingIDs(), [id])
        XCTAssertTrue(live.owns(id))
        XCTAssertFalse(live.owns("kinhin-none"))
        XCTAssertFalse(live.isRunning(id: id))

        XCTAssertNil(try live.log(id: id, runner: id))
        let file = OutsideRunner.logFile(for: id, runner: id, in: base)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("new\n".utf8).write(to: file)
        XCTAssertEqual(try live.log(id: id, runner: id), Data("new\n".utf8))
        // What the helper rotated away still counts: a job's first line may be there.
        try Data("old\n".utf8).write(to: URL(fileURLWithPath: file.path + ".1"))
        XCTAssertEqual(try live.log(id: id, runner: id), Data("old\nnew\n".utf8))

        tart.seed(TartVM(name: id, source: "local", status: "stopped"))
        try await live.remove(id: id, tart: tart)
        try await live.remove(id: id, tart: tart)
        XCTAssertNil(tart.vms[id])
        XCTAssertEqual(try live.existingIDs(), [])
    }
}
