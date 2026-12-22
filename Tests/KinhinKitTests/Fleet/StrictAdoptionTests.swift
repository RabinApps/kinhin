import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A restart in the middle of a `strict` instance's registration: its one job may have run meanwhile, so the guest is
/// deleted rather than registered again for another job.
final class StrictAdoptionTests: XCTestCase {
    private let id = "kinhin-t1"

    /// Recovers one instance in `phase`, with `runners` of its names listed on the forge.
    private func recover(
        _ phase: VMPhase, isolation: IsolationMode, runners: Int = 1, listed: [String] = [], busy: Bool = false
    ) async -> (engine: FleetEngine, ssh: FakeSSH) {
        let store = makeTestStore()
        var record = VMRecord(id: id, phase: phase)
        record.runtimeID = .tart
        record.isolation = isolation.rawValue
        record.softnet = true
        record.runnerSudo = false
        record.runners = runners
        record.ip = "10.0.0.2"
        store.upsert(record)
        let tart = FakeTart()
        tart.vms[id] = TartVM(name: id, source: "tahoe-base", status: "running")
        let github = FakeGitHub()
        for name in listed { github.register(name: name, busy: busy) }
        var config = makeTestConfig(repo: "acme/widgets")
        config.isolation = isolation
        config.runnersPerVM = runners
        let ssh = FakeSSH()
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, lifecycleDrainTimeout: .milliseconds(200))
        dependencies.isMacOSGuest = { _ in true }
        let engine = FleetEngine(
            config: config, github: github, tart: tart, store: store, ssh: ssh, host: testHost,
            dependencies: dependencies)
        await engine.recoverIfNeeded()
        return (engine, ssh)
    }

    private func isGone(_ engine: FleetEngine) -> Bool { !engine.store.all.contains { $0.id == id } }

    func testAGuestWhoseRegistrationHadStartedIsDeletedWhenItsRunnerIsGone() async throws {
        let (engine, ssh) = await recover(.registering, isolation: .strict)
        try await waitUntil(timeout: 5) { self.isGone(engine) }
        XCTAssertTrue(ssh.scripts.isEmpty, "registered again after a job may have run")
        await engine.detachKeepingInstances()
    }

    func testAGuestWithOnlySomeRunnersLeftIsDeleted() async throws {
        let (engine, ssh) = await recover(
            .registering, isolation: .strict, runners: 2, listed: ["kinhin-t1-r1"])
        try await waitUntil(timeout: 5) { self.isGone(engine) }
        XCTAssertTrue(ssh.scripts.isEmpty)
        await engine.detachKeepingInstances()
    }

    func testAGuestWithABusyRunnerLeftIsWatched() async throws {
        let (engine, ssh) = await recover(
            .registering, isolation: .strict, runners: 2, listed: ["kinhin-t1-r1"], busy: true)
        XCTAssertFalse(isGone(engine))
        XCTAssertEqual(engine.store.all.first?.phase, .busy)
        XCTAssertTrue(ssh.scripts.isEmpty)
        await engine.detachKeepingInstances()
    }

    func testAGuestThatNeverBeganToRegisterIsRegistered() async throws {
        for phase in [VMPhase.cloning, .booting] {
            let (engine, ssh) = await recover(phase, isolation: .strict)
            try await waitUntil(timeout: 5) { !ssh.scripts.isEmpty }
            XCTAssertFalse(isGone(engine), "\(phase)")
            await engine.detachKeepingInstances()
        }
    }

    func testASharedGuestIsStillRegisteredAgain() async throws {
        let (engine, ssh) = await recover(.registering, isolation: .shared)
        try await waitUntil(timeout: 5) { !ssh.scripts.isEmpty }
        XCTAssertFalse(isGone(engine))
        await engine.detachKeepingInstances()
    }
}
