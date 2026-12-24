import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A `strict` Gitea runner is registered ephemeral: the server removes it when its job ends, and the engine says so
/// when a server cannot.
final class OneJobRunnerTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    /// `limitsToOneJob`: what the server's release said (nil: it was not read).
    private func makeForge(listed: [String], busy: Bool = false, limitsToOneJob: Bool? = true) -> GiteaForge {
        let items = listed.enumerated().map {
            "{\"id\":\($0.offset + 1),\"name\":\"\($0.element)\",\"status\":\"online\",\"busy\":\(busy)}"
        }
        let body = Data("{\"total_count\":\(items.count),\"runners\":[\(items.joined(separator: ","))]}".utf8)
        StubProtocol.handler = { _ in (200, body, [:]) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let credentials = GiteaCredentials(token: "gt", scope: "acme/api", instance: "https://gitea.example.com")
        let forge = GiteaForge(
            credentials: .gitea(token: "gt", scope: "acme/api", instance: "https://gitea.example.com"),
            labels: ["kinhin"],
            client: GiteaClient(credentials: credentials, session: URLSession(configuration: config)),
            registrationToken: "rt")
        forge.oneJobSupport.record(limitsToOneJob)
        return forge
    }

    private func makeEngine(
        oneJobDirectory: URL? = nil, isolation: IsolationMode = .shared, container: Bool = false
    ) -> FleetEngine {
        var config = makeTestConfig()
        config.isolation = isolation
        if container { config.container = .init(image: "kinhin-ci-linux") }
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "t" }, exitWatchInterval: .milliseconds(20),
            watchdog: Watchdog(livenessInterval: .seconds(3600), idleGrace: .milliseconds(100)),
            runnerCacheTTL: .zero)
        dependencies.oneJobDirectory = oneJobDirectory
        return FleetEngine(
            config: config, github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: dependencies)
    }

    private func add(
        _ id: String, isolation: IsolationMode, runtime: RuntimeID = .tart, to engine: FleetEngine
    ) {
        var record = VMRecord(id: id, phase: .ready)
        record.runtimeID = runtime
        record.isolation = isolation.rawValue
        engine.store.upsert(record)
    }

    private func isGone(_ id: String, engine: FleetEngine) -> Bool {
        !engine.store.all.contains { $0.id == id }
    }

    /// The whole job can fit between two polls: the server has already removed the runner when the watch first looks.
    func testStrictRunnerGoneBeforeAnyPollSawItFinishesTheInstance() async throws {
        let engine = makeEngine()
        let forge = makeForge(listed: [])
        add("kinhin-one", isolation: .strict, to: engine)
        let task = Task { try await engine.awaitRunnerExit(id: "kinhin-one", forge: forge) }
        defer { task.cancel() }

        try await waitUntil(timeout: 10) { self.isGone("kinhin-one", engine: engine) }
    }

    /// Only a one-job runner reads "not listed" as finished; a shared one waits for the registration deadline.
    func testSharedRunnerNeverSeenIsNotReadAsFinished() async throws {
        let engine = makeEngine()
        let forge = makeForge(listed: [])
        add("kinhin-shared", isolation: .shared, to: engine)
        let task = Task { try await engine.awaitRunnerExit(id: "kinhin-shared", forge: forge) }
        defer { task.cancel() }

        try await Task.sleep(for: .milliseconds(600))
        XCTAssertFalse(isGone("kinhin-shared", engine: engine))
    }

    /// A listed, busy strict runner is mid-job: nothing is read as finished.
    func testStrictRunnerListedBusyIsKept() async throws {
        let engine = makeEngine()
        let forge = makeForge(listed: ["kinhin-busy"], busy: true)
        add("kinhin-busy", isolation: .strict, to: engine)
        let task = Task { try await engine.awaitRunnerExit(id: "kinhin-busy", forge: forge) }
        defer { task.cancel() }

        try await Task.sleep(for: .milliseconds(600))
        XCTAssertFalse(isGone("kinhin-busy", engine: engine))
    }

    func testUnenforcedRegistrationIsRecordedForTheDoctorUntilAnEnforcedOne() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-onejob-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }  // best-effort scratch cleanup
        let engine = makeEngine(oneJobDirectory: directory)
        let forge = makeForge(listed: [])
        add("kinhin-a", isolation: .strict, to: engine)
        add("kinhin-b", isolation: .shared, to: engine)

        engine.noteOneJobEnforcement("kinhin-b", forge: forge, stderr: RunnerBootstrap.oneJobRefusedNote)
        XCTAssertFalse(
            OneJobEnforcement.isUnenforced(account: forge.account, in: directory), "shared promises nothing")

        engine.noteOneJobEnforcement("kinhin-a", forge: forge, stderr: RunnerBootstrap.oneJobRefusedNote)
        XCTAssertTrue(OneJobEnforcement.isUnenforced(account: forge.account, in: directory))

        var config = makeTestConfig()
        config.accounts = [AccountConfig(name: forge.account, forge: .gitea, scope: "acme/api")]
        config.isolation = .strict
        XCTAssertEqual(
            DoctorReportBuilder.oneJobUnenforcedAccounts(config: config, directory: directory), [forge.account])
        let warnings = DoctorReportBuilder.securitySection(config: config, oneJobUnenforced: [forge.account])?.warnings
        XCTAssertTrue(warnings?.contains { $0.contains("cannot limit a runner to one job") } ?? false)
        config.isolation = .shared
        XCTAssertEqual(DoctorReportBuilder.oneJobUnenforcedAccounts(config: config, directory: directory), [])

        engine.noteOneJobEnforcement("kinhin-a", forge: forge, stderr: "")
        XCTAssertFalse(OneJobEnforcement.isUnenforced(account: forge.account, in: directory), "server upgraded")
    }

    func testServerReleaseSaysWhetherARunnerCanBeHeldToOneJob() {
        let cases: [(String, ForgeID, Bool?)] = [
            ("1.23.8", .gitea, false), ("1.24.0", .gitea, true), ("1.26.4", .gitea, true),
            ("1.25.0+rc1-3-gabc", .gitea, true), ("11.0.3+gitea-1.22.0", .forgejo, false),
            ("14.0.0+gitea-1.22.0", .forgejo, false), ("15.0.0+gitea-1.22.0", .forgejo, true),
            ("11.0.3+gitea-1.22.0", .gitea, false), ("1.24.0", .forgejo, true), ("main", .gitea, nil),
            ("28.5.0", .gitea, true), ("11.0.3", .gitea, nil),
        ]
        for (version, forge, expected) in cases {
            XCTAssertEqual(
                GiteaOneJobSupport.limitsRunnersToOneJob(version: version, forge: forge), expected, version)
        }
    }

    func testStrictRefusesAServerThatCannotHoldARunnerToOneJob() {
        let engine = makeEngine(isolation: .strict)
        let forge = makeForge(listed: [])
        let account = engine.config.accounts[0].name
        engine.forgeState.withLock { $0.byPlatform = [account: forge] }
        XCTAssertNil(engine.strictForgeRefusal(account: account))

        forge.markRunnersNotLimitedToOneJob()

        XCTAssertEqual(engine.strictForgeRefusal(account: account), .oneJobServer())
        XCTAssertTrue(StrictRefusal.oneJobServer().remedy.hasPrefix("Add an Apple container pool"))
        XCTAssertEqual(engine.strictForgeRefusal(account: nil), .oneJobServer())
        add("kinhin-idle", isolation: .strict, to: engine)
        XCTAssertFalse(engine.satisfiesIsolation(engine.store.all[0], account: account))
    }

    /// A `strict` container hides the runner's credential from its job (`RunnerBootstrap+GiteaCredential.swift`), so
    /// such a server is served there, and only there: in a VM the job can be root, on the host it is the runner's user.
    func testStrictServesAServerThatCannotHoldARunnerToOneJobOnlyInAContainer() {
        let engine = makeEngine(isolation: .strict, container: true)
        let forge = makeForge(listed: [])
        let account = engine.config.accounts[0].name
        engine.forgeState.withLock { $0.byPlatform = [account: forge] }
        XCTAssertNil(engine.oneJobVMRefusal(runtime: .tart, account: account))

        forge.markRunnersNotLimitedToOneJob()

        XCTAssertNil(engine.strictForgeRefusal(account: account))
        XCTAssertEqual(engine.oneJobVMRefusal(runtime: .tart, account: account), .oneJobServerInVM(on: .tart))
        XCTAssertEqual(engine.oneJobVMRefusal(runtime: .host, account: account), .oneJobServerInVM(on: .host))
        XCTAssertNil(engine.oneJobVMRefusal(runtime: .appleContainer, account: account))
        XCTAssertEqual(
            engine.strictRefusal(runtime: .tart, pool: nil, account: account), .oneJobServerInVM(on: .tart))
        XCTAssertNil(engine.strictRefusal(runtime: .appleContainer, pool: nil, account: account))
        add("kinhin-vm", isolation: .strict, to: engine)
        XCTAssertFalse(engine.satisfiesIsolation(engine.store.all[0], account: account))
    }

    /// A release kinhin could not read (the version request failed, or a build it cannot parse) counts as an old one:
    /// no VM or host runner registers with credentials that might outlive its job. A container still serves it.
    func testStrictRefusesVMsOfAServerWhoseReleaseWasNotRead() {
        let engine = makeEngine(isolation: .strict, container: true)
        let account = engine.config.accounts[0].name
        engine.forgeState.withLock { $0.byPlatform = [account: makeForge(listed: [], limitsToOneJob: nil)] }

        XCTAssertNil(engine.strictForgeRefusal(account: account), "a strict container serves it")
        let refusal = engine.oneJobVMRefusal(runtime: .tart, account: account)
        XCTAssertEqual(refusal, .oneJobServerInVM(on: .tart, releaseUnread: true))
        XCTAssertTrue(refusal?.errorDescription?.contains("could not read this server's release") ?? false)
        XCTAssertEqual(
            engine.oneJobVMRefusal(runtime: .host, account: account), .oneJobServerInVM(on: .host, releaseUnread: true))
        XCTAssertNil(engine.oneJobVMRefusal(runtime: .appleContainer, account: account))
        add("kinhin-vm", isolation: .strict, to: engine)
        XCTAssertFalse(engine.satisfiesIsolation(engine.store.all[0], account: account))
    }

    func testStrictRefusesAServerWhoseReleaseWasNotReadWithoutAStrictContainer() {
        let engine = makeEngine(isolation: .strict)
        let account = engine.config.accounts[0].name
        engine.forgeState.withLock { $0.byPlatform = [account: makeForge(listed: [], limitsToOneJob: nil)] }

        XCTAssertEqual(engine.strictForgeRefusal(account: account), .oneJobServer(releaseUnread: true))
    }

    /// `shared` promises nothing about one job, so an unread release changes nothing there.
    func testSharedIgnoresAnUnreadRelease() {
        let engine = makeEngine(isolation: .shared)
        let account = engine.config.accounts[0].name
        engine.forgeState.withLock { $0.byPlatform = [account: makeForge(listed: [], limitsToOneJob: nil)] }

        XCTAssertNil(engine.strictForgeRefusal(account: account))
        XCTAssertNil(engine.oneJobVMRefusal(runtime: .tart, account: account))
    }

    /// A forge whose release does not decide (anything but Gitea and Forgejo) keeps its VMs with no answer at all.
    func testAForgeWithoutAReleaseCheckIsNotRefused() {
        let engine = makeEngine(isolation: .strict)
        let account = engine.config.accounts[0].name
        engine.forgeState.withLock { $0.byPlatform = [account: DualForgeTests.FakeGitea()] }

        XCTAssertFalse(engine.oneJobUnconfirmed(account: account))
        XCTAssertNil(engine.oneJobVMRefusal(runtime: .tart, account: account))
    }

    func testAnUnreadReleaseIsAskedAgainSoonerThanAnOldOne() async throws {
        let support = GiteaOneJobSupport(recheckAfter: .seconds(3600), recheckUnreadAfter: .milliseconds(50))
        support.record(nil)
        XCTAssertFalse(support.needsRecheck)
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertTrue(support.needsRecheck)

        support.record(false)
        XCTAssertFalse(support.needsRecheck, "an old server waits the long interval")
        support.record(true)
        XCTAssertFalse(support.needsRecheck, "a confirmed one is never asked again")
    }

    func testAServerThatCanHoldARunnerToOneJobKeepsItsVMs() {
        let engine = makeEngine(isolation: .strict, container: true)
        let account = engine.config.accounts[0].name
        engine.forgeState.withLock { $0.byPlatform = [account: makeForge(listed: [])] }
        XCTAssertNil(engine.oneJobVMRefusal(runtime: .tart, account: account))
        XCTAssertNil(engine.oneJobVMRefusal(runtime: .host, account: account))
    }

    /// The watch reads "not listed" as "gone", so the list must be complete.
    func testRunnerListFollowsEveryPage() async throws {
        StubProtocol.handler = { request in
            let page = request.url?.query?.contains("page=2") == true ? 2 : 1
            return (
                200, Data("{\"total_count\":2,\"runners\":[{\"id\":\(page),\"name\":\"r\(page)\"}]}".utf8), [:]
            )
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GiteaClient(
            credentials: GiteaCredentials(token: "gt", scope: "acme/api", instance: "https://gitea.example.com"),
            session: URLSession(configuration: config))

        let names = try await client.listRunners().map(\.name)

        XCTAssertEqual(names, ["r1", "r2"])
    }
}
