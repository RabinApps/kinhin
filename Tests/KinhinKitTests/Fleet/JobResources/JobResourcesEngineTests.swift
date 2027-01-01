import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A job's size from its labels through a real pass: the instance it starts, the labels its runner registers with, what
/// the queue says of a size that cannot be had, and a restart.
final class JobResourcesEngineTests: XCTestCase {
    private func makeEngine(
        _ github: FakeGitHub, tart: FakeTart = FakeTart(), store: FleetStore = makeTestStore(),
        ssh: FakeSSH = FakeSSH(),
        shell: DockerFakingShell? = nil, configure: (inout KinhinConfig) -> Void = { _ in }
    ) -> FleetEngine {
        var config = makeTestConfig()
        config.jobResources = .init(enabled: true)
        if shell != nil { config.docker = .init(image: "ghcr.io/acme/kinhin-ci-linux", cpus: 2, memoryGB: 4) }
        configure(&config)
        return FleetEngine(
            config: config, github: github, tart: tart, store: store, ssh: ssh, host: testHost,
            containerShell: shell ?? DockerFakingShell(),
            dependencies: .init(tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20)))
    }

    private func queue(_ labels: String..., count: Int = 1) -> FakeGitHub {
        let github = FakeGitHub()
        github.queueExtraLabels = labels
        github.queueDepth = count
        return github
    }

    private func ready(_ engine: FleetEngine) async throws -> VMRecord {
        try await waitUntil(timeout: 10) { await engine.status().records.contains { $0.phase == .ready } }
        let records = await engine.status().records
        return try XCTUnwrap(records.first { $0.phase == .ready })
    }

    func testATartVMIsSetToTheSizeAndItsRunnerCarriesTheLabels() async throws {
        let (tart, ssh) = (FakeTart(), FakeSSH())
        let engine = makeEngine(queue("kinhin-cpu-6", "kinhin-memory-12gb"), tart: tart, ssh: ssh) {
            $0.runnersPerVM = 2
        }
        try await engine.reconcileOnce()
        let record = try await ready(engine)
        XCTAssertEqual(record.requested, .init(cpus: 6, memoryGB: 12))
        XCTAssertEqual(
            [record.cpus, record.memoryGB, record.runners] as [Int?], [6, 12, 1], "one runner whatever runners_per_vm")
        XCTAssertEqual(tart.setCalls.map(\.cpu), [6])
        XCTAssertEqual(tart.setCalls.map(\.memoryMB), [12 * 1024])
        XCTAssertEqual(
            engine.poolLabels(for: record).map { Array($0.suffix(2)) }, ["kinhin-cpu-6", "kinhin-memory-12gb"])
        XCTAssertTrue(ssh.scripts.contains { $0.contains("kinhin-cpu-6,kinhin-memory-12gb") })
        try await engine.reconcileOnce()
        let after = await engine.status().records
        XCTAssertEqual(after.count, 1, "its job has its instance")
    }

    func testADockerContainerGetsTheLimits() async throws {
        let shell = DockerFakingShell()
        let engine = makeEngine(queue("kinhin-memory-6gb"), shell: shell)
        try await engine.reconcileOnce()
        _ = try await ready(engine)
        let run = try XCTUnwrap(shell.argvSnapshot().first { $0.contains("run") && $0.contains("--cpus") })
        func value(_ flag: String) -> String? { run.firstIndex(of: flag).map { run[$0 + 1] } }
        XCTAssertEqual(value("--cpus"), "2", "the configured half")
        XCTAssertEqual(value("--memory"), "6144M")
    }

    func testARequestThatCannotBeMetStartsNothingAndSaysWhy() async throws {
        for (label, reason) in [
            ("kinhin-cpu-64", "tart may use"), ("kinhin-cpu-lots", "write it like kinhin-cpu-4"),
            ("kinhin-memory-1gb", "too little"),
        ] {
            let tart = FakeTart()
            let engine = makeEngine(queue(label), tart: tart)
            try await engine.reconcileOnce()
            let status = await engine.status()
            XCTAssertEqual(status.records, [], label)
            XCTAssertEqual(tart.cloneCalls.count, 0, label)
            XCTAssertEqual(status.queueDepth, 1, "it still waits")
            XCTAssertTrue(status.queuedJobs?.first?.unservable?.contains(reason) == true, label)
            XCTAssertTrue(status.imageNotice?.contains(reason) == true, label)
        }
    }

    func testTheQueueListsTheSize() async throws {
        let engine = makeEngine(queue("kinhin-cpu-6"))
        try await engine.reconcileOnce()
        let entry = await engine.status().queuedJobs?.first
        XCTAssertEqual(entry?.resources, .init(cpus: 6))
        XCTAssertNil(entry?.unservable)
    }

    func testOffTheLabelsMeanNothing() async throws {
        let tart = FakeTart()
        let engine = makeEngine(queue("kinhin-cpu-6"), tart: tart) { $0.jobResources = .off }
        try await engine.reconcileOnce()
        let record = try await ready(engine)
        XCTAssertNil(record.requested)
        XCTAssertEqual(tart.setCalls.map(\.cpu), [KinhinConfig.VM.default.cpuCount])
        let entry = await engine.status().queuedJobs?.first
        XCTAssertNil(entry?.resources)
    }

    /// A VM cloned but not yet booted when the daemon stopped starts with its job's size, not the configured one.
    func testARestartKeepsTheSize() async throws {
        let (tart, store) = (FakeTart(), makeTestStore())
        tart.vms["kinhin-1717000000-a1b2"] = TartVM(
            name: "kinhin-1717000000-a1b2", source: "tahoe-base", status: "stopped")
        var record = VMRecord(id: "kinhin-1717000000-a1b2", phase: .cloning)
        record.platform = "github"
        record.runtimeID = .tart
        record.isolation = "shared"
        record.take(.init(request: .init(cpus: 6), of: .init(cpu: 6, memoryGB: 10)))
        store.upsert(record)
        let engine = makeEngine(queue("kinhin-cpu-6"), tart: tart, store: store)
        await engine.recoverIfNeeded()
        let recovered = try await ready(engine)
        XCTAssertEqual([recovered.cpus, recovered.memoryGB] as [Int?], [6, 10])
        XCTAssertEqual(tart.setCalls.map(\.cpu), [6])
        XCTAssertEqual(tart.setCalls.map(\.memoryMB), [10 * 1024])
    }

    func testAnIdleSizedInstanceGoesWhenItsJobIsGone() async throws {
        let github = queue("kinhin-cpu-6")
        let engine = makeEngine(github)
        try await engine.reconcileOnce()
        _ = try await ready(engine)
        github.queueDepth = 0
        try await waitUntil(timeout: 15) {
            // The pass throws only when cancelled.
            _ = try? await engine.reconcileOnce()
            return await engine.status().records.isEmpty
        }
    }

    func testARecordKeepsItsRequestOnDiskAndAnOldOneHasNone() throws {
        var record = VMRecord(id: "kinhin-1")
        record.take(.init(request: .init(cpus: 6), of: .init(cpu: 6, memoryGB: 8)))
        let decoded = try JSONDecoder().decode(VMRecord.self, from: JSONEncoder().encode(record))
        XCTAssertEqual(decoded, record)
        let plain = try JSONEncoder().encode(VMRecord(id: "kinhin-1"))
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("requested"))
        XCTAssertNil(try JSONDecoder().decode(VMRecord.self, from: plain).requestedSize)
    }

    /// General names pick the target, and the size narrows them to one that can give it.
    func testPlacementSendsASizedJobWhereItFits() async throws {
        let shell = DockerFakingShell()
        let engine = makeEngine(queue("kinhin", "kinhin-cpu-5"), shell: shell) {
            $0.placement = .init(enabled: true)
            $0.runtimes = .init(defaultRuntime: .tart, budget: ["docker": 0.25])
        }
        try await engine.reconcileOnce()
        let record = try await ready(engine)
        XCTAssertEqual(record.runtimeID, .tart, "Docker's quarter has too few CPUs, though it is preferred")
        XCTAssertEqual(record.cpus, 5)
    }

    /// Its own instance fills Docker, which must not send the job on to Tart while it waits for its runner.
    func testASizedJobStaysWhereItsInstanceIs() async throws {
        let shell = DockerFakingShell()
        let engine = makeEngine(queue("kinhin", "kinhin-cpu-2"), shell: shell) {
            $0.placement = .init(enabled: true)
            $0.docker?.maxSlots = 1
        }
        try await engine.reconcileOnce()
        let first = try await ready(engine)
        XCTAssertEqual(first.runtimeID, .docker)
        try await engine.reconcileOnce()
        let after = await engine.status().records.filter { $0.phase != .deleting }
        XCTAssertEqual(after.map(\.id), [first.id])
    }
}
