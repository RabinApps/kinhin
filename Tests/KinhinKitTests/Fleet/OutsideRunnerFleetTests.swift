import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The fleet's side of Bitbucket under `strict`: instances whose runner stays on this Mac.
final class OutsideRunnerFleetTests: XCTestCase {
    private let tart = FakeTart()
    private let outside = FakeOutsideRunners()
    private let ssh = FakeSSH()
    private let api = BitbucketAPIStub()

    override func setUp() {
        super.setUp()
        tart.strictMissing = true
        tart.seed(TartVM(name: "tahoe-base", source: "local", status: "stopped"))
        StubProtocol.handler = { [api] in api.answer($0) }
    }

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeConfig(alsoGitea: Bool = false) -> KinhinConfig {
        var config = makeTestConfig()
        config.isolation = nil
        config.hostRunsTart = true
        config.accounts = [.init(name: "bb", forge: .bitbucket, scope: "acme/widget")]
        if alsoGitea {
            config.accounts.append(.init(name: "gitea", forge: .gitea, scope: "acme", instance: "https://tea.example"))
        }
        return config
    }

    private func makeForge() -> BitbucketForge {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [StubProtocol.self]
        let credentials = BitbucketCredentials(token: "t", scope: "acme/widget")
        return BitbucketForge(
            credentials: ForgeCredentials(forge: .bitbucket, token: "t", scope: "acme/widget"), labels: [],
            client: BitbucketClient(credentials: credentials, session: URLSession(configuration: session)),
            scope: BitbucketScope(credentials: credentials), workspaceUUID: "{ws}", repositoryUUID: "{repo}",
            account: "bb", listTTL: 0)
    }

    private func makeEngine(
        _ config: KinhinConfig, store: FleetStore = makeTestStore(),
        isMacOS: @escaping @Sendable (String) -> Bool = { _ in true },
        watchdog: Watchdog = Watchdog(livenessInterval: .milliseconds(20), idleGrace: .milliseconds(100)),
        containerShell: ShellRunning? = nil, served: Set<StepPairing>? = nil
    ) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "t" }, spawnStagger: .zero, exitWatchInterval: .milliseconds(20),
            watchdog: watchdog, runnerCacheTTL: .zero)
        dependencies.outsideRunners = outside
        dependencies.isMacOSGuest = { isMacOS($0) }
        dependencies.servedPairings = served
        // The fake shell stands in for the container CLI, so the CLI is there whether or not this host has it.
        dependencies.containerCLIExists = { _ in true }
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: tart, store: store, ssh: ssh, host: testHost,
            containerShell: containerShell, dependencies: dependencies)
        let forge = makeForge()
        let gitea = FakeGitea()
        engine.forgeState.withLock {
            $0.byPlatform = ["bb": forge]
            if config.accounts.contains(where: { $0.name == "gitea" }) { $0.byPlatform["gitea"] = gitea }
        }
        addTeardownBlock {
            for task in engine.lifecycleTasks.withLock({ Array($0.values) }) { task.cancel() }
        }
        return engine
    }

    private func record(_ id: String, phase: VMPhase = .ready, outside: Bool = true, account: String? = "bb")
        -> VMRecord
    {
        var record = VMRecord(id: id, phase: phase)
        record.runtimeID = .tart
        record.platform = account
        record.isolation = IsolationMode.strict.rawValue
        record.runners = 1
        record.outsideRunner = outside ? true : nil
        return record
    }

    private static let idle = "[2026-12-19 21:27:25,959] Runner starting.\n"
    private static let worked =
        idle + """
            [2026-12-19 21:27:31,271] Executing step. StepId{stepUuid={2}}
            [2026-12-19 21:28:34,663] Completing step with result Result{status=PASSED, error=None}.
            [2026-12-19 21:28:34,844] Finished executing step. StepId{stepUuid={2}}

            """

    // MARK: - Apple container steps

    private func containerConfig() -> KinhinConfig {
        var config = makeConfig()
        config.hostRunsTart = false
        config.container = .init(image: "bb-steps", cpus: 3, memoryGB: 6)
        config.minRunners = 1
        config.maxRunners = 1
        return config
    }

    /// With the pairing served, an Apple container pool serves the account: its instance counts against the container
    /// pool, keeps its runner on this Mac, and its helper is told to make containers.
    func testWithContainerStepsAContainerPoolStartsARunnerOutside() async throws {
        let shell = ContainerFakingShell()
        shell.setImages(["bb-steps:latest"])
        let engine = makeEngine(containerConfig(), containerShell: shell, served: StepPairings.liveTested)
        XCTAssertNil(engine.strictRefusal(runtime: .appleContainer, pool: nil, account: "bb"))
        XCTAssertNotNil(engine.strictRefusal(runtime: .docker, pool: nil, account: "bb"))
        try await engine.reconcileOnce()
        try await waitUntil { engine.store.all.first?.phase == .ready }

        let made = try XCTUnwrap(engine.store.all.first)
        XCTAssertEqual(made.runtimeID, .appleContainer)
        XCTAssertEqual(made.outsideRunner, true)
        XCTAssertEqual(made.runners, 1)
        XCTAssertEqual(outside.events, ["prepare:\(made.id)", "start:\(made.id):\(made.id)"])
        let spec = try XCTUnwrap(outside.specs[made.id])
        XCTAssertEqual(spec.environment, .appleContainer)
        XCTAssertEqual(spec.image, "bb-steps")
        XCTAssertFalse(shell.argvSnapshot().contains { $0.dropFirst().first == "run" }, "no container between steps")
        XCTAssertTrue(tart.cloneCalls.isEmpty && tart.runCalls.isEmpty)
    }

    /// Without the pairing (a build from before its live run): the same fleet starts nothing for the account, and says
    /// why.
    func testWithoutContainerStepsAContainerPoolServesNoBitbucketAccount() async throws {
        let shell = ContainerFakingShell()
        shell.setImages(["bb-steps:latest"])
        let macOSOnly: Set<StepPairing> = [.bitbucketMacOSTart]
        let engine = makeEngine(containerConfig(), containerShell: shell, served: macOSOnly)
        XCTAssertEqual(engine.strictForgeRefusal(account: "bb"), .outsideRunnerWithoutPool(served: macOSOnly))
        XCTAssertNotNil(engine.strictRefusal(runtime: .appleContainer, pool: nil, account: "bb"))
        try await engine.reconcileOnce()
        XCTAssertTrue(engine.store.all.isEmpty)
        XCTAssertTrue(outside.events.isEmpty)
    }

    func testTheScalePlanLetsContainersServeOnlyWhenTheyMay() {
        var input = ScalePlan.Input(
            records: [], demand: [:], attached: ["bb", "gh"], maxRunners: 2, capacityCap: 2,
            existingPools: [.tart, .appleContainer], defaultRuntime: .tart)
        input.outsideRunners = ["bb": []]
        XCTAssertEqual(input.accounts(servedBy: .appleContainer, image: ""), ["gh"])
        XCTAssertEqual(input.accounts(servedBy: .tart, image: ""), ["bb", "gh"])
        input.outsideRunnersInContainers = true
        XCTAssertEqual(input.accounts(servedBy: .appleContainer, image: ""), ["bb", "gh"])
        XCTAssertEqual(input.accounts(servedBy: .docker, image: ""), ["gh"])
    }

    /// An outside runner whose steps run in Apple containers takes the container pool's CPU and memory, never a Tart
    /// VM slot, so the shared container budget can stop the next one.
    func testAnOutsideContainerInstanceCountsAgainstTheContainerBudget() {
        var record = VMRecord(id: "kinhin-1", phase: .ready)
        record.runtimeID = .appleContainer
        record.pool = "linux"
        record.platform = "bb"
        record.isolation = IsolationMode.strict.rawValue
        record.runners = 1
        record.outsideRunner = true
        var input = ScalePlan.Input(
            records: [record], demand: [:], attached: ["bb"], maxRunners: 4, capacityCap: 4,
            existingPools: [.appleContainer], defaultRuntime: .appleContainer)
        input.containerPools = ["linux": .init(cpus: 2, memoryGB: 7)]
        input.defaultContainerPool = "linux"
        input.containerBudget = .init(cpu: 4, memoryGB: 14)
        XCTAssertEqual(ScalePlan.pool(of: record, input: input), .appleContainer)
        XCTAssertEqual(ScalePlan.containerUsage(records: [record], input: input), .init(cpu: 2, memoryGB: 7))
        XCTAssertTrue(ScalePlan.containerPoolFits("linux", records: [record], input: input))
        input.containerBudget = .init(cpu: 2, memoryGB: 7)
        XCTAssertFalse(ScalePlan.containerPoolFits("linux", records: [record], input: input))
    }

    // MARK: - Starting

    func testAFloorStartsOneRunnerOutsideAndNoVM() async throws {
        var config = makeConfig()
        config.minRunners = 1
        config.maxRunners = 1
        config.warmPool = 1
        config.runnersPerVM = 3
        let engine = makeEngine(config)
        try await engine.reconcileOnce()
        try await waitUntil { engine.store.all.first?.phase == .ready }

        let made = try XCTUnwrap(engine.store.all.first)
        XCTAssertEqual(engine.store.all.count, 1)
        XCTAssertEqual(made.outsideRunner, true)
        XCTAssertEqual(made.runners, 1)
        XCTAssertEqual(made.isolation, "strict")
        XCTAssertEqual(outside.events, ["prepare:\(made.id)", "start:\(made.id):\(made.id)"])
        XCTAssertEqual(outside.bundles, ["{ws}|{repo}|{r-\(made.id)}|client|s3cr3t-oauth-value"])
        XCTAssertTrue(tart.cloneCalls.isEmpty && tart.runCalls.isEmpty && ssh.scripts.isEmpty)
        XCTAssertFalse(LogRedactor.redact("x s3cr3t-oauth-value y").contains("s3cr3t"))

        // Idle, it stays: no pass, sweep or liveness check takes it for a dead VM, and none starts another.
        outside.setLog(Self.idle, of: made.id)
        for _ in 0..<3 {
            try await engine.reconcileOnce()
            await engine.sweepOrphans()
            await engine.sweepUnwatchedRecords(now: Date().addingTimeInterval(3600))
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(engine.store.all.map(\.id), [made.id])
        XCTAssertEqual(outside.events.count, 2, "\(outside.events)")
    }

    func testAMissingPrerequisiteFailsTheStartWithItsRepair() async throws {
        outside.missing = "the Bitbucket runner is not installed on this Mac: kinhin setup repair host-agent"
        var config = makeConfig()
        config.minRunners = 1
        let engine = makeEngine(config)
        try await engine.reconcileOnce()
        try await waitUntil { engine.store.all.first?.phase == .failed }
        XCTAssertTrue(engine.store.all[0].error?.contains("kinhin setup repair host-agent") == true)
        XCTAssertTrue(api.created.isEmpty, "no runner is made on Bitbucket first")
    }

    func testALinuxGuestIsRefusedOnceTartSaysSo() async throws {
        var config = makeConfig()
        config.minRunners = 1
        let engine = makeEngine(config, isMacOS: { _ in false })
        try await engine.reconcileOnce()
        XCTAssertTrue(engine.store.all.isEmpty)
        XCTAssertEqual(engine.strictForgeRefusal(account: "bb"), .outsideRunnerOnLinuxVM)
    }

    // MARK: - The end of a job

    func testAWorkedRunnerGoesWithItsHelperVMAndDirectory() async throws {
        let engine = makeEngine(makeConfig())
        outside.seed("kinhin-1", log: Self.worked)
        tart.seed(TartVM(name: "kinhin-1", source: "local", status: "stopped"))
        api.add("kinhin-1")
        engine.store.upsert(record("kinhin-1"))
        engine.resumeLifecycle(for: engine.store.all[0])
        try await waitUntil { engine.store.all.isEmpty }
        XCTAssertEqual(outside.events, ["stop:kinhin-1", "remove:kinhin-1"])
        XCTAssertNil(tart.vms["kinhin-1"])
        XCTAssertTrue(ssh.scripts.isEmpty, "its log is read on this Mac")
    }

    func testAWorkedRunnerWaitsForItsReplacement() async throws {
        var config = makeConfig()
        config.minRunners = 1
        config.maxRunners = 2
        let engine = makeEngine(config)
        outside.seed("kinhin-1", log: Self.worked)
        api.add("kinhin-1")
        engine.store.upsert(record("kinhin-1"))
        engine.resumeLifecycle(for: engine.store.all[0])
        try await waitUntil { engine.store.all.first?.retiring == true }
        XCTAssertTrue(outside.events.isEmpty)

        try await engine.reconcileOnce()
        try await waitUntil { !engine.store.all.contains { $0.id == "kinhin-1" } }
        let left = try XCTUnwrap(engine.store.all.first)
        XCTAssertEqual(left.outsideRunner, true)
        let started = try XCTUnwrap(outside.events.firstIndex(of: "start:\(left.id):\(left.id)"))
        XCTAssertLessThan(started, try XCTUnwrap(outside.events.firstIndex(of: "stop:kinhin-1")))
    }

    func testACrashedHelperIsCleanedUp() async throws {
        let engine = makeEngine(makeConfig())
        outside.seed("kinhin-1", log: Self.idle)
        api.add("kinhin-1")
        engine.store.upsert(record("kinhin-1"))
        outside.crash("kinhin-1")
        engine.resumeLifecycle(for: engine.store.all[0])
        try await waitUntil { engine.store.all.isEmpty }
        XCTAssertNil(outside.specs["kinhin-1"])
    }

    // MARK: - Restart

    func testARestartKeepsAnIdleInstanceWithNoVM() async throws {
        var config = makeConfig()
        config.minRunners = 1
        let store = makeTestStore()
        store.upsert(record("kinhin-1"))
        outside.seed("kinhin-1", log: Self.idle)
        api.add("kinhin-1")
        let engine = makeEngine(config, store: store)
        await engine.recoverIfNeeded()
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.map(\.id), ["kinhin-1"])
        XCTAssertTrue(outside.events.isEmpty, "\(outside.events)")
    }

    func testALostRecordIsStillKnownAsOutsideAndRemovedWhole() async throws {
        outside.seed("kinhin-1717000000-0a1b2c3d")
        let engine = makeEngine(makeConfig())
        await engine.recoverIfNeeded()
        try await waitUntil { engine.store.all.isEmpty && self.outside.specs.isEmpty }
        XCTAssertEqual(
            outside.events, ["stop:kinhin-1717000000-0a1b2c3d", "remove:kinhin-1717000000-0a1b2c3d"])
    }

    // MARK: - Who may use what

    func testWarmAndOutsideInstancesAreNotExchanged() {
        let engine = makeEngine(makeConfig(alsoGitea: true))
        let warm = record("kinhin-warm", phase: .warm, outside: false, account: nil)
        XCTAssertFalse(engine.satisfiesIsolation(warm, account: "bb"))
        XCTAssertTrue(engine.satisfiesIsolation(warm, account: "gitea"))
        XCTAssertTrue(engine.satisfiesIsolation(warm, account: nil))
        let mine = record("kinhin-1")
        XCTAssertTrue(engine.satisfiesIsolation(mine, account: "bb"))
        XCTAssertFalse(engine.satisfiesIsolation(mine, account: "gitea"))
        XCTAssertFalse(engine.satisfiesIsolation(mine, account: nil))

        let alone = makeEngine(makeConfig())
        XCTAssertFalse(alone.satisfiesIsolation(warm, account: nil), "nobody is left to claim it")
    }

    func testAnIsolationEditRetiresOnlyWhatIsTooWeak() {
        var shared = makeConfig()
        shared.isolation = .shared
        var ordinary = record("kinhin-2", outside: false)
        ordinary.isolation = "shared"
        XCTAssertFalse(makeEngine(makeConfig()).satisfiesIsolation(ordinary, account: "bb"))
        let engine = makeEngine(shared)
        XCTAssertTrue(engine.satisfiesIsolation(ordinary, account: "bb"))
        XCTAssertTrue(engine.satisfiesIsolation(record("kinhin-1"), account: "bb"), "it may finish where it is")
        var fresh = record("kinhin-3", outside: false)
        engine.stampIsolation(&fresh)
        XCTAssertNil(fresh.outsideRunner)
    }

    func testThePlanLeavesWarmInstancesAndOtherRuntimesAlone() {
        var config = makeConfig(alsoGitea: true)
        config.container = .init(image: "kinhin-ci")
        config.runtimes = .init(defaultRuntime: .appleContainer)
        config.warmPool = 1
        config.maxRunners = 4
        // Without container steps: bb's container demand is not its to use.
        let engine = makeEngine(config, served: [.bitbucketMacOSTart])
        engine.store.upsert(record("kinhin-warm", phase: .warm, outside: false, account: nil))
        var demand = FleetEngine.Demand()
        demand.byForgePool = ["bb": [.tart: 1, .appleContainer: 2, .docker: 1, .host: 1]]
        let attached = engine.forgeState.withLock { Array($0.byPlatform.values) }
        let input = engine.scalePlanInput(demand: demand, attached: attached)
        XCTAssertEqual(input.demand["bb"], [.tart: 1])
        XCTAssertEqual(input.accounts(servedBy: .appleContainer, image: ""), ["gitea"])
        XCTAssertEqual(input.accounts(servedBy: .tart, image: ""), ["bb", "gitea"])
        let plan = ScalePlan.make(input)
        XCTAssertEqual(plan.slots.map(\.account), ["bb"])
        XCTAssertEqual(plan.claims, [])

        let alone = makeEngine(makeConfig())
        XCTAssertEqual(alone.scalePlanInput(demand: .init(), attached: [makeForge()]).warmPool, [:])
    }

    /// Containers are preferred for a general name, but an account that cannot use them must not be sent there: without
    /// container steps, strict Bitbucket's job goes to a Tart VM; with them (the default), to a container too.
    func testAGeneralNameGoesToATartVMWithoutContainerSteps() async {
        var config = makeConfig(alsoGitea: true)
        config.container = .init(image: "kinhin-ci")
        config.runtimes = .init()
        config.placement.enabled = true
        let job = ForgeJob(name: "build", runnerName: nil, repository: nil, labels: ["kinhin"])
        let without = makeEngine(config, served: [.bitbucketMacOSTart])
        let placed = await without.placeGeneralJobs(
            [[job], [job]], accounts: ["bb", "gitea"], routerState: without.router.snapshot)
        XCTAssertEqual(placed.jobs.map { $0.first?.runtimeHint }, [.tart, .appleContainer])
        let with = makeEngine(config)
        let served = await with.placeGeneralJobs(
            [[job], [job]], accounts: ["bb", "gitea"], routerState: with.router.snapshot)
        XCTAssertEqual(served.jobs.map { $0.first?.runtimeHint }, [.appleContainer, .appleContainer])
    }

    func testToolchainsAreNotAddedToItsPassingVM() {
        let target = ToolchainAdd.Target(
            kind: .defaultImage, platform: .macOS, title: "", prepareCommand: "", imageName: "", existing: .init())
        let found = ToolchainAdd.instances(of: target, records: [record("kinhin-1")], config: makeConfig())
        XCTAssertTrue(found.running.isEmpty)
        XCTAssertEqual(found.skipped.map(\.id), ["kinhin-1"])
    }

    func testJobsForALinuxImageLeaveTheDemand() {
        var input = ScalePlan.Input(
            records: [], demand: ["bb": [.tart: 5]], attached: ["bb"], maxRunners: 4, capacityCap: 4,
            existingPools: [.tart], defaultRuntime: .tart)
        input.perAccount.images = ["bb": ["linux": 2, "mac": 1]]
        input.imageDemand = ["linux": 3, "mac": 1]
        input.exclude(tartImage: "linux", account: "bb")
        XCTAssertEqual(input.demand["bb"]?[.tart], 3)
        XCTAssertEqual(input.imageDemand, ["linux": 1, "mac": 1])
        input.exclude(tartImage: "", account: "bb")
        XCTAssertEqual(input.demand["bb"]?[.tart], 1)
        input.exclude(tartImage: "mac", account: "bb")
        XCTAssertNil(input.demand["bb"]?[.tart])
    }

    func testDiskOfTheNextStepIsCountedWhileNoVMExists() {
        let engine = makeEngine(makeConfig())
        engine.store.upsert(record("kinhin-1"))
        let needed = engine.unclonedOutsideDiskGB(listed: [])
        XCTAssertGreaterThan(needed, 0)
        let vm = TartVM(name: "kinhin-1", source: "local", status: "running")
        XCTAssertEqual(engine.unclonedOutsideDiskGB(listed: [vm]), 0)
    }

    func testOldRecordsDecodeWithoutTheField() throws {
        var data = try JSONEncoder().encode(record("kinhin-1"))
        XCTAssertEqual(try JSONDecoder().decode(VMRecord.self, from: data).outsideRunner, true)
        data = try JSONEncoder().encode(record("kinhin-1", outside: false))
        XCTAssertNil(try JSONDecoder().decode(VMRecord.self, from: data).outsideRunner)
    }

    // MARK: - The log

    func testTheLogIsReadLikeTheGuestScriptReadsIt() throws {
        let forge = makeForge()
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        XCTAssertEqual(forge.guestJobs(fromLog: Data(Self.idle.utf8), timeZone: utc), GuestJobs(ranJob: false))
        let jobs = try XCTUnwrap(forge.guestJobs(fromLog: Data(Self.worked.utf8), timeZone: utc))
        XCTAssertEqual(jobs.lastOutcome?.result, .success)
        XCTAssertEqual(
            try XCTUnwrap(jobs.lastOutcome?.startedAt).timeIntervalSince1970, 1_797_715_651.271, accuracy: 0.01)
        // A step's own output cannot pass for the runner's, nor can bytes that are no text.
        var noise = Data([0xff, 0xfe, 0x0a])
        noise.append(Data("KINHIN-RUNNER-LOG\n[x] echo Executing step.\nExecuting step.\n".utf8))
        XCTAssertEqual(forge.guestJobs(fromLog: noise, timeZone: utc), GuestJobs(ranJob: false))
    }
}

/// Bitbucket's runner endpoints over `StubProtocol`: what is created is online and idle until deleted.
final class BitbucketAPIStub: Sendable {
    private let runners = Locked<[String]>([])
    private let labelsByName = Locked<[String: [String]]>([:])
    var created: [String] { runners.withLock { $0 } }
    /// The labels each runner was created with.
    var labels: [String: [String]] { labelsByName.withLock { $0 } }
    func add(_ name: String) { runners.withLock { $0.append(name) } }

    func answer(_ request: URLRequest) -> (Int, Data, [String: String]) {
        guard let path = request.url?.path, path.contains("pipelines-config/runners") else {
            return (200, Data(#"{"values":[]}"#.utf8), [:])
        }
        func json(_ name: String) -> String {
            #"{"uuid":"{r-\#(name)}","name":"\#(name)","labels":[],"state":{"status":"ONLINE"},"#
                + #""oauth_client":{"id":"client","secret":"s3cr3t-oauth-value"}}"#
        }
        switch request.httpMethod {
        case "POST":
            let (name, labels) = Self.created(by: request)
            add(name)
            labelsByName.withLock { $0[name] = labels }
            return (201, Data(json(name).utf8), [:])
        case "DELETE":
            runners.withLock { $0.removeAll { path.contains("{r-\($0)}") } }
            return (204, Data(), [:])
        default:
            return (200, Data(#"{"values":[\#(created.map(json).joined(separator: ","))]}"#.utf8), [:])
        }
    }

    private static func created(by request: URLRequest) -> (name: String, labels: [String]) {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
                body.append(contentsOf: buffer[..<count])
            }
        }
        struct Create: Decodable {
            let name: String
            let labels: [String]?
        }
        let create = try? JSONDecoder().decode(Create.self, from: body)
        return (create?.name ?? "?", create?.labels ?? [])
    }
}
