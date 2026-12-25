import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The fleet's side of Bitbucket under `strict` on a Linux host: a Docker pool serves the account with its runner kept
/// outside, once that pairing is served, and never on macOS.
final class OutsideRunnerDockerFleetTests: XCTestCase {
    private let tart = FakeTart()
    private let outside = FakeOutsideRunners()
    private let api = BitbucketAPIStub()
    private static let withDocker = StepPairings.liveTested.union([.bitbucketDocker])

    override func setUp() {
        super.setUp()
        tart.strictMissing = true
        StubProtocol.handler = { [api] in api.answer($0) }
    }

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func config() -> KinhinConfig {
        var config = makeTestConfig()
        config.isolation = nil
        config.hostRunsTart = false
        config.accounts = [.init(name: "bb", forge: .bitbucket, scope: "acme/widget")]
        config.docker = .init(image: "bb-steps", cpus: 3, memoryGB: 6, diskGB: 2)
        config.minRunners = 1
        config.maxRunners = 1
        return config
    }

    private func dockerShell() -> FakeShell {
        let shell = FakeShell()
        shell.scriptedResponses =
            DockerStepEnvironmentTests.answers(uname: "Linux") + [
                ScriptedResponse(
                    whenContainsAll: ["info", "--format"], ShellResult(exitCode: 0, stdout: "27.0\n", stderr: ""))
            ]
        return shell
    }

    private func makeEngine(served: Set<StepPairing>, isMacOSHost: Bool, shell: FakeShell) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "t" }, spawnStagger: .zero, exitWatchInterval: .milliseconds(20),
            watchdog: Watchdog(livenessInterval: .milliseconds(20), idleGrace: .milliseconds(100)),
            runnerCacheTTL: .zero)
        dependencies.outsideRunners = outside
        dependencies.isMacOSGuest = { _ in true }
        dependencies.servedPairings = served
        dependencies.isMacOSHost = isMacOSHost
        // The fake shell stands in for the docker CLI, so the CLI is there whether or not this host has it.
        dependencies.dockerCLIExists = { _ in true }
        let engine = FleetEngine(
            config: config(), github: FakeGitHub(), tart: tart, store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            containerShell: shell, dependencies: dependencies)
        let forge = makeForge()
        engine.forgeState.withLock { $0.byPlatform = ["bb": forge] }
        addTeardownBlock {
            for task in engine.lifecycleTasks.withLock({ Array($0.values) }) { task.cancel() }
        }
        return engine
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

    /// With the pairing served on a Linux host, the Docker pool serves the account: its instance counts against Docker,
    /// keeps its runner outside, and its helper is told to make Docker containers.
    func testOnALinuxHostADockerPoolStartsARunnerOutside() async throws {
        let shell = dockerShell()
        let engine = makeEngine(served: Self.withDocker, isMacOSHost: false, shell: shell)
        XCTAssertNil(engine.strictForgeRefusal(account: "bb"))
        XCTAssertNil(engine.strictRefusal(runtime: .docker, pool: nil, account: "bb"))
        XCTAssertTrue(engine.keepsRunnerOutside(runtime: .docker, account: "bb"))
        try await engine.reconcileOnce()
        try await waitUntil { engine.store.all.first?.phase == .ready }

        let made = try XCTUnwrap(engine.store.all.first)
        XCTAssertEqual(made.runtimeID, .docker)
        XCTAssertEqual(made.outsideRunner, true)
        XCTAssertEqual(made.runners, 1)
        XCTAssertEqual(outside.events, ["prepare:\(made.id)", "start:\(made.id):\(made.id)"])
        let spec = try XCTUnwrap(outside.specs[made.id])
        XCTAssertEqual(spec.environment, .docker)
        XCTAssertEqual(spec.image, "bb-steps")
        XCTAssertEqual(spec.diskGB, 2, "docker.disk_gb sizes the steps' folders")
        // Its runner takes Linux steps meant for the Docker pool, as an Apple container's takes its pool's.
        let labels = try XCTUnwrap(api.labels[made.id])
        XCTAssertEqual(Array(labels.prefix(2)), ["self.hosted", "linux.shell"])
        XCTAssertTrue(labels.contains("kinhin.docker"), "\(labels)")
        XCTAssertFalse(shell.calls.contains { $0.dropFirst().first == "run" }, "no container between steps")

        // Its teardown goes to the Docker runtime: the helper, then the step's container, then the directory.
        await engine.deleteVMRecord(id: made.id, reason: "test")
        XCTAssertEqual(outside.events.suffix(2), ["stop:\(made.id)", "remove:\(made.id)"])
        XCTAssertTrue(shell.calls.contains { $0.dropFirst().first == "rm" && $0.last == made.id }, "\(shell.calls)")
    }

    /// The same fleet on macOS, where every container shares one VM, starts nothing for the account, and says why.
    func testOnMacOSTheDockerPoolServesNoBitbucketAccount() async throws {
        let engine = makeEngine(served: Self.withDocker, isMacOSHost: true, shell: dockerShell())
        XCTAssertNotNil(engine.strictForgeRefusal(account: "bb"))
        XCTAssertNotNil(engine.strictRefusal(runtime: .docker, pool: nil, account: "bb"))
        XCTAssertFalse(engine.keepsRunnerOutside(runtime: .docker, account: "bb"))
        try await engine.reconcileOnce()
        XCTAssertTrue(engine.store.all.isEmpty)
        XCTAssertTrue(outside.events.isEmpty)
    }

    /// Without the pairing (a build from before its live run, or without the trial switch): nothing on Linux either.
    func testWithoutThePairingADockerPoolServesNoBitbucketAccount() async throws {
        let engine = makeEngine(served: StepPairings.liveTested, isMacOSHost: false, shell: dockerShell())
        XCTAssertEqual(
            engine.strictForgeRefusal(account: "bb"),
            .outsideRunnerWithoutPool(served: StepPairings.liveTested, isMacOSHost: false))
        try await engine.reconcileOnce()
        XCTAssertTrue(engine.store.all.isEmpty)
        XCTAssertTrue(outside.events.isEmpty)
    }

    func testTheScalePlanLetsDockerServeOnlyWhenItMay() {
        var input = ScalePlan.Input(
            records: [], demand: [:], attached: ["bb", "gh"], maxRunners: 2, capacityCap: 2,
            existingPools: [.docker], defaultRuntime: .docker)
        input.outsideRunners = ["bb": []]
        XCTAssertEqual(input.accounts(servedBy: .docker, image: ""), ["gh"])
        input.outsideRunnersOnDocker = true
        XCTAssertEqual(input.accounts(servedBy: .docker, image: ""), ["bb", "gh"])
        XCTAssertEqual(input.accounts(servedBy: .appleContainer, image: ""), ["gh"])
        XCTAssertEqual(input.accounts(servedBy: .host, image: ""), ["gh"])
    }
}
