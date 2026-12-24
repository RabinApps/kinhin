import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `runners_per_vm` under `strict`: how many runners a `strict` Tart VM gets, which accounts hold it down, which
/// instances are retired when it shrinks, and the removal of a finished runner's user while its siblings work.
final class StrictSharedGuestTests: XCTestCase {
    private func config(_ edit: (inout KinhinConfig) -> Void = { _ in }) -> KinhinConfig {
        var config = makeTestConfig(repo: "acme/widgets")
        config.isolation = nil
        config.runnersPerVM = 2
        edit(&config)
        return config
    }

    private func makeEngine(
        _ config: KinhinConfig, tart: FakeTart = FakeTart(), github: FakeGitHub = FakeGitHub(),
        store: FleetStore = makeTestStore(), ssh: SSHExecuting = FakeSSH(), watchdog: Watchdog = Watchdog(),
        macOS: @escaping @Sendable (String) async -> Bool = { _ in true }
    ) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20), watchdog: watchdog)
        dependencies.isMacOSGuest = macOS
        return FleetEngine(
            config: config, github: github, tart: tart, store: store, ssh: ssh, host: testHost,
            dependencies: dependencies)
    }

    // MARK: - Sizing

    func testRunnersPerVMDecidesInEveryMode() {
        for mode in [nil, IsolationMode.strict, .shared, .off] {
            let cfg = config { $0.isolation = mode }
            XCTAssertEqual(FleetEngine.effectiveRunnersPerVM(config: cfg), 2, "\(String(describing: mode))")
        }
        XCTAssertEqual(FleetEngine.effectiveRunnersPerVM(config: config { $0.runnersPerVM = 1 }), 1)
    }

    func testAnAccountThatCannotShareAStrictGuestHoldsTheWholeFleetAtOne() {
        for (forge, scaleSet, shares) in [
            (ForgeID.github, false, true), (.gitea, false, true), (.forgejo, false, true), (.github, true, false),
            (.gitlab, false, false), (.buildkite, false, false), (.azuredevops, false, false),
            (.bitbucket, false, false),
        ] {
            var account = AccountConfig(name: "a", forge: forge, scope: "acme/widgets")
            if scaleSet { account.scaleSet = .init(name: "kinhin") }
            XCTAssertEqual(account.supportsStrictSharedGuest, shares, "\(forge) scale set \(scaleSet)")
        }
        var cfg = config()
        cfg.accounts = [
            .init(name: "gh", forge: .github, scope: "acme/widgets"),
            .init(name: "lab", forge: .gitlab, scope: "acme/platform"),
        ]
        XCTAssertEqual(cfg.strictRunnersPerVMInForce, 1)
        XCTAssertEqual(cfg.accountsHoldingStrictToOneRunner.map(\.name), ["lab"])
        XCTAssertEqual(FleetEngine.effectiveRunnersPerVM(config: cfg), 1)
    }

    func testAStrictTartInstanceIsBuiltWithTheRunnersAndNoSudo() async throws {
        var cfg = config()
        cfg.runnerUserSudo = true
        let github = FakeGitHub()
        github.queueDepth = 1
        let engine = makeEngine(cfg, github: github)

        try await engine.reconcileOnce()
        try await waitUntil { await engine.status().records.first?.phase == .ready }

        let records = await engine.status().records
        let record = try XCTUnwrap(records.first)
        XCTAssertEqual(record.isolation, "strict")
        XCTAssertEqual(record.runners, 2)
        XCTAssertEqual(record.softnet, true)
        XCTAssertFalse(engine.route(forRecord: record.id).runnerUserSudo, "strict ignores runner_user_sudo")
        XCTAssertEqual(engine.route(forRecord: record.id).cacheAccess, .off)
        XCTAssertTrue(engine.sharesStrictGuest(record.id))
    }

    func testTheGuestsAdminPasswordIsReplacedBeforeAnyRunnerStarts() async throws {
        let github = FakeGitHub()
        github.queueDepth = 1
        let ssh = FakeSSH()
        let engine = makeEngine(config(), github: github, ssh: ssh)

        try await engine.reconcileOnce()
        try await waitUntil { await engine.status().records.first?.phase == .ready }

        let script = try XCTUnwrap(ssh.scripts.first { $0.contains("kinhin-r1") })
        let lock = try XCTUnwrap(script.range(of: "could not replace the password"))
        let user = try XCTUnwrap(script.range(of: "kinhin-r1"))
        XCTAssertLessThan(lock.lowerBound, user.lowerBound, "the lock comes before the first runner user")
    }

    func testASingleRunnerStrictGuestIsLeftAlone() async throws {
        var cfg = config()
        cfg.runnersPerVM = 1
        let github = FakeGitHub()
        github.queueDepth = 1
        let ssh = FakeSSH()
        let engine = makeEngine(cfg, github: github, ssh: ssh)

        try await engine.reconcileOnce()
        try await waitUntil { await engine.status().records.first?.phase == .ready }

        XCTAssertFalse(ssh.scripts.contains { $0.contains("could not replace the password") })
        let records = await engine.status().records
        XCTAssertEqual(records.first?.runners, 1)
    }

    // MARK: - Doctor

    func testDoctorReportsTheRunnersTheJobSlotsAndWhatHoldsThemDown() throws {
        var cfg = config()
        let posture = DoctorReportBuilder.isolationPosture(config: cfg)
        XCTAssertEqual(posture.runnersPerVM, 2)
        XCTAssertEqual(posture.runnersPerVMInForce, 2)
        XCTAssertEqual(posture.runnersPerVMHeldBy, [])
        let slots = try XCTUnwrap(DoctorReportBuilder.capacitySection(config: cfg, host: testHost))
        XCTAssertEqual(slots.jobSlots, slots.maxConcurrent * 2)
        XCTAssertFalse(slots.runnersPerVMIgnored)

        cfg.accounts = [.init(name: "lab", forge: .gitlab, scope: "acme/platform")]
        let held = DoctorReportBuilder.isolationPosture(config: cfg)
        XCTAssertEqual(held.runnersPerVMInForce, 1)
        XCTAssertEqual(held.runnersPerVMHeldBy, ["lab"])
        let ignored = try XCTUnwrap(DoctorReportBuilder.capacitySection(config: cfg, host: testHost))
        XCTAssertTrue(ignored.runnersPerVMIgnored)
        XCTAssertEqual(ignored.jobSlots, ignored.maxConcurrent)
    }

    func testDoctorHoldsALinuxTartFleetAtOne() {
        let cfg = config { $0.baseImage = TartBaseImage.defaultLinuxReference }
        XCTAssertEqual(cfg.runnersPerVMInForce, 1)
        var shared = cfg
        shared.isolation = .shared
        XCTAssertEqual(shared.runnersPerVMInForce, 2)
    }

    // MARK: - Where strict keeps one runner

    private func stamped(
        _ runtime: RuntimeID, image: String? = nil, in engine: FleetEngine
    ) async -> Int? {
        var record = VMRecord(id: "kinhin-x")
        record.runtimeID = runtime
        record.image = image
        record.platform = "github"
        await engine.readGuestKindIfNeeded(of: record)
        engine.stampIsolation(&record)
        return record.runners
    }

    func testOnlyAMacOSTartVMIsShared() async {
        for mode in [nil, IsolationMode.strict] {
            let engine = makeEngine(config { $0.isolation = mode }, macOS: { $0 != "linux-vm" })
            let base = await stamped(.tart, in: engine)
            XCTAssertEqual(base, 2)
            let linux = await stamped(.tart, image: "linux-vm", in: engine)
            XCTAssertEqual(linux, 1, "a local name that turns out to be Linux")
            for runtime in [RuntimeID.appleContainer, .docker, .host] {
                let runners = await stamped(runtime, in: engine)
                XCTAssertEqual(runners, 1, "\(runtime)")
            }
        }
        let shared = makeEngine(config { $0.isolation = .shared }, macOS: { _ in false })
        for runtime in [RuntimeID.tart, .appleContainer, .docker, .host] {
            let runners = await stamped(runtime, in: shared)
            XCTAssertEqual(runners, 2, "shared keeps runners_per_vm on \(runtime)")
        }
    }

    func testAnImageNobodyAskedAboutGetsOneRunner() {
        let engine = makeEngine(config())
        var record = VMRecord(id: "kinhin-x")
        record.runtimeID = .tart
        record.image = "never-read"
        record.platform = "github"
        engine.stampIsolation(&record)
        XCTAssertEqual(record.runners, 1)
    }

    func testASharedLinuxVMIsRetiredUnderStrict() async {
        let store = makeTestStore()
        store.upsert(record("kinhin-two", runners: 2))
        let engine = makeEngine(config(), store: store, macOS: { _ in false })
        await engine.refreshGuestKinds()
        await engine.retireUnfitInstances()
        await engine.settleDeletes()
        XCTAssertEqual(store.all.map(\.id), [])
    }

    // MARK: - Retiring

    private func record(_ id: String, runners: Int, mode: String = "strict") -> VMRecord {
        var record = VMRecord(id: id, phase: .ready)
        record.runtimeID = .tart
        record.isolation = mode
        record.runners = runners
        record.softnet = true
        return record
    }

    func testAnInstanceBuiltWithMoreRunnersThanTheKeyNowAllowsIsRetired() async {
        let store = makeTestStore()
        store.upsert(record("kinhin-two", runners: 2))
        store.upsert(record("kinhin-one", runners: 1))
        var cfg = config()
        cfg.runnersPerVM = 1
        let engine = makeEngine(cfg, store: store)
        await engine.retireUnfitInstances()
        await engine.settleDeletes()
        XCTAssertEqual(Set(store.all.map(\.id)), ["kinhin-one"])
    }

    func testAnInstanceWithinTheKeyIsKept() async {
        let store = makeTestStore()
        store.upsert(record("kinhin-two", runners: 2))
        let engine = makeEngine(config(), store: store)
        await engine.retireUnfitInstances()
        await engine.settleDeletes()
        XCTAssertEqual(Set(store.all.map(\.id)), ["kinhin-two"])
    }

    // MARK: - Finished runners

    func testFinishedCandidatesAreRunnersListedAtLeastOnceAndNoLongerListed() {
        let listed = [ForgeRunner(id: "2", name: "vm-r2", busy: true, online: true)]
        XCTAssertEqual(
            FleetEngine.finishedRunnerCandidates(
                expected: ["vm-r1", "vm-r2", "vm-r3"], wasListed: ["vm-r1", "vm-r2"], reaped: [], listed: listed),
            ["vm-r1"], "r2 is listed, and r3 never registered")
        XCTAssertEqual(
            FleetEngine.finishedRunnerCandidates(
                expected: ["vm-r1", "vm-r2", "vm-r3"], wasListed: ["vm-r1", "vm-r2", "vm-r3"], reaped: [],
                listed: listed),
            ["vm-r1", "vm-r3"], "r3 registered and finished between polls without ever being seen online")
        XCTAssertEqual(
            FleetEngine.finishedRunnerCandidates(
                expected: ["vm-r1", "vm-r2"], wasListed: ["vm-r1", "vm-r2"], reaped: ["vm-r1"], listed: listed), [],
            "a user is removed once")
    }

    /// A forge whose cached and fresh runner lists a test scripts apart.
    private typealias Forge = DeregisteredSlotWatchTests.ScriptedForge

    private let instance = "kinhin-sg1"
    private var slot1: String { "\(instance)-r1" }
    private var slot2: String { "\(instance)-r2" }

    private func busy(_ name: String, id: String) -> ForgeRunner {
        ForgeRunner(id: id, name: name, busy: true, online: true)
    }

    private func watch(
        mode: String = "strict", ssh: SSHExecuting, forge: Forge, watchdog: Watchdog = Watchdog()
    ) async throws -> (engine: FleetEngine, task: Task<Void, Error>) {
        let tart = FakeTart()
        let engine = makeEngine(config(), tart: tart, ssh: ssh, watchdog: watchdog)
        var record = record(instance, runners: 2, mode: mode)
        record.ip = "10.0.0.2"
        record.phase = .busy
        engine.store.upsert(record)
        tart.vms[instance] = TartVM(name: instance, source: "base", status: "running")
        let id = instance
        let task = Task { try await engine.awaitRunnerExit(id: id, forge: forge) }
        try await waitUntil(timeout: 5) { forge.cachedReads >= 2 }
        return (engine, task)
    }

    private func reapScripts(_ ssh: FakeSSH, index: Int) -> [String] {
        ssh.scripts.filter { $0 == RunnerBootstrap.reapRunnerUserScript(index: index) }
    }

    func testAFinishedRunnersUserIsRemovedWhileTheSiblingKeepsWorking() async throws {
        let forge = Forge()
        forge.set(
            cached: [busy(slot1, id: "1"), busy(slot2, id: "2")], fresh: [busy(slot1, id: "1"), busy(slot2, id: "2")])
        let ssh = FakeSSH()
        let (engine, task) = try await watch(ssh: ssh, forge: forge)
        defer { task.cancel() }

        forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot2, id: "2")])
        try await waitUntil(timeout: 5) { !reapScripts(ssh, index: 1).isEmpty }
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertEqual(reapScripts(ssh, index: 1).count, 1, "once")
        XCTAssertTrue(reapScripts(ssh, index: 2).isEmpty, "the runner still at work is never touched")
        XCTAssertTrue(engine.store.all.contains { $0.id == instance }, "the sibling's job keeps the VM")
    }

    func testARunnerListedButNeverSeenOnlineIsStillReapedWhenItFinishes() async throws {
        let forge = Forge()
        let offline = ForgeRunner(id: "1", name: slot1, busy: false, online: false)
        forge.set(cached: [offline, busy(slot2, id: "2")], fresh: [offline, busy(slot2, id: "2")])
        let ssh = FakeSSH()
        let (engine, task) = try await watch(ssh: ssh, forge: forge)
        defer { task.cancel() }

        // Runner 1 registered (listed, offline), its short job ended, and no poll ever caught it online.
        forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot2, id: "2")])
        try await waitUntil(timeout: 5) { !reapScripts(ssh, index: 1).isEmpty }
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertEqual(reapScripts(ssh, index: 1).count, 1, "once")
        XCTAssertTrue(reapScripts(ssh, index: 2).isEmpty, "the runner still at work is never touched")
        XCTAssertTrue(engine.store.all.contains { $0.id == instance }, "the sibling's job keeps the VM")
    }

    /// A cancelled reap must propagate as cancellation, not count as a failed removal and delete the VM after three
    /// tries.
    private final class CancellingSSH: SSHExecuting, Sendable {
        func exec(vm: String, user: String, ip: String, script: String, timeout: TimeInterval) async throws
            -> ShellResult
        {
            throw CancellationError()
        }

        func allowKeys(_ key: String) async throws {}
    }

    func testACancelledReapDoesNotCountAsAFailureAndDeleteTheVM() async throws {
        let forge = Forge()
        forge.set(
            cached: [busy(slot1, id: "1"), busy(slot2, id: "2")], fresh: [busy(slot1, id: "1"), busy(slot2, id: "2")])
        let (engine, task) = try await watch(ssh: CancellingSSH(), forge: forge)
        defer { task.cancel() }

        forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot2, id: "2")])
        let result = await task.result
        switch result {
        case .failure(let error):
            XCTAssertTrue(error is CancellationError, "\(error)")
        case .success:
            XCTFail("a cancelled reap was treated as a finished watch")
        }
        XCTAssertTrue(engine.store.all.contains { $0.id == instance }, "cancellation must not delete the VM")
    }

    func testAStaleListNeverRemovesARunnersUser() async throws {
        let forge = Forge()
        forge.set(
            cached: [busy(slot1, id: "1"), busy(slot2, id: "2")], fresh: [busy(slot1, id: "1"), busy(slot2, id: "2")])
        let ssh = FakeSSH()
        let (_, task) = try await watch(ssh: ssh, forge: forge)
        defer { task.cancel() }

        // The cached snapshot lost runner 1; the forge itself still lists it busy.
        let reads = forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot1, id: "1"), busy(slot2, id: "2")])
        try await waitUntil(timeout: 5) { forge.freshReads >= reads + 3 }

        XCTAssertTrue(ssh.scripts.allSatisfy { !$0.contains("kill -9 -1") }, "a busy job's processes were killed")
    }

    func testAUserThatCannotBeRemovedDeletesTheVM() async throws {
        let forge = Forge()
        forge.set(
            cached: [busy(slot1, id: "1"), busy(slot2, id: "2")], fresh: [busy(slot1, id: "1"), busy(slot2, id: "2")])
        let ssh = FakeSSH()
        let (engine, task) = try await watch(ssh: ssh, forge: forge)
        defer { task.cancel() }

        ssh.failWith = "a process would not die"
        forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot2, id: "2")])
        try await waitUntil(timeout: 5) { !engine.store.all.contains { $0.id == instance } }
        XCTAssertGreaterThanOrEqual(reapScripts(ssh, index: 1).count, 3, "tried again before giving up")
    }

    func testASharedNotStrictGuestKeepsItsUsersUntilTheGuestIsDeleted() async throws {
        let forge = Forge()
        forge.set(
            cached: [busy(slot1, id: "1"), busy(slot2, id: "2")], fresh: [busy(slot1, id: "1"), busy(slot2, id: "2")])
        let ssh = FakeSSH()
        let (_, task) = try await watch(mode: "shared", ssh: ssh, forge: forge)
        defer { task.cancel() }

        forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot2, id: "2")])
        let polled = forge.cachedReads
        try await waitUntil(timeout: 5) { forge.cachedReads >= polled + 5 }
        XCTAssertTrue(reapScripts(ssh, index: 1).isEmpty)
    }

    // MARK: - A runner no list ever showed

    /// The whole job fitted between two polls, or ran while no daemon was watching: a watch starts with nothing seen.
    func testARunnerNoListEverShowedIsReapedOnceItsGraceIsOver() async throws {
        let forge = Forge()
        forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot2, id: "2")])
        let ssh = FakeSSH()
        let (engine, task) = try await watch(
            ssh: ssh, forge: forge, watchdog: Watchdog(unlistedGrace: .milliseconds(200)))
        defer { task.cancel() }

        try await waitUntil(timeout: 5) { !reapScripts(ssh, index: 1).isEmpty }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(reapScripts(ssh, index: 1).count, 1, "once")
        XCTAssertTrue(reapScripts(ssh, index: 2).isEmpty, "the runner still at work is never touched")
        XCTAssertTrue(engine.store.all.contains { $0.id == instance }, "the sibling's job keeps the VM")
    }

    func testARunnerTheForgeHasNotListedYetIsLeftAloneDuringItsGrace() async throws {
        let forge = Forge()
        forge.set(cached: [busy(slot2, id: "2")], fresh: [busy(slot2, id: "2")])
        let ssh = FakeSSH()
        let (_, task) = try await watch(ssh: ssh, forge: forge, watchdog: Watchdog(unlistedGrace: .seconds(3600)))
        defer { task.cancel() }

        let polled = forge.cachedReads
        try await waitUntil(timeout: 5) { forge.cachedReads >= polled + 10 }
        XCTAssertTrue(reapScripts(ssh, index: 1).isEmpty)
    }

    func testARunnerOnlyTheFreshListShowsIsNotReapedAfterTheGrace() async throws {
        let forge = Forge()
        let both = [busy(slot1, id: "1"), busy(slot2, id: "2")]
        forge.set(cached: [busy(slot2, id: "2")], fresh: both)
        let ssh = FakeSSH()
        let (_, task) = try await watch(ssh: ssh, forge: forge, watchdog: Watchdog(unlistedGrace: .zero))
        defer { task.cancel() }

        try await waitUntil(timeout: 5) { forge.freshReads >= 5 }
        XCTAssertTrue(reapScripts(ssh, index: 1).isEmpty, "a busy job's processes were killed")
    }

    func testAfterARestartTheUserOfARunnerThatFinishedMeanwhileIsRemoved() async throws {
        let store = makeTestStore()
        var record = record(instance, runners: 2)
        record.ip = "10.0.0.2"
        record.phase = .busy
        store.upsert(record)
        let tart = FakeTart()
        tart.vms[instance] = TartVM(name: instance, source: "base", status: "running")
        let github = FakeGitHub()
        github.register(name: slot2, busy: true)
        let ssh = FakeSSH()
        let engine = makeEngine(
            config(), tart: tart, github: github, store: store, ssh: ssh, watchdog: Watchdog(unlistedGrace: .zero))

        await engine.recoverIfNeeded()
        try await waitUntil(timeout: 5) { !reapScripts(ssh, index: 1).isEmpty }
        XCTAssertTrue(reapScripts(ssh, index: 2).isEmpty)
        XCTAssertTrue(store.all.contains { $0.id == instance })
        await engine.detachKeepingInstances()
    }
}
