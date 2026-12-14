import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Azure DevOps and Bitbucket cannot keep a job's credential from taking another job: `strict` starts no runner.
final class StrictForgeRefusalTests: XCTestCase {
    private func config(_ accounts: [AccountConfig], isolation: IsolationMode? = nil) -> KinhinConfig {
        var config = makeTestConfig()
        config.isolation = isolation
        config.accounts = accounts
        return config
    }

    private let bitbucket = AccountConfig(name: "gitea", forge: .bitbucket, scope: "acme/web")
    private let azure = AccountConfig(
        name: "ado", forge: .azuredevops, scope: "Default", instance: "https://dev.azure.com/acme")

    private func refused(_ config: KinhinConfig) -> [String] {
        config.strictRefusedEntries(isMacOSHost: true).map(\.key)
    }

    func testOnlyAzureDevOpsAndBitbucketAreRefused() {
        XCTAssertEqual(
            ForgeID.allCases.filter { StrictRefusal.forge($0) != nil }, [.azuredevops, .bitbucket])
        XCTAssertEqual(refused(config([bitbucket, azure])), ["accounts.gitea", "accounts.ado"])
        XCTAssertTrue(refused(config([bitbucket, azure], isolation: .shared)).isEmpty)
        XCTAssertTrue(refused(config([bitbucket, azure], isolation: .off)).isEmpty)
    }

    func testPerRepositoryOverridesAreHonored() {
        var loosened = config([bitbucket])
        loosened.projects = [.init(pattern: "acme/web", isolation: .shared)]
        XCTAssertTrue(refused(loosened).isEmpty, "the one repository this account serves is shared")

        var tightened = config([azure], isolation: .shared)
        tightened.projects = [.init(pattern: "acme/secret", isolation: .strict)]
        XCTAssertEqual(refused(tightened), ["accounts.ado"], "a pool covers many repositories")
    }

    func testAnAccountCanBeSharedWhileTheFleetStaysStrict() {
        var sharedAzure = azure
        sharedAzure.isolation = .shared
        let github = AccountConfig(name: "github", forge: .github, scope: "acme/widgets")
        let cfg = config([github, sharedAzure, bitbucket])
        XCTAssertEqual(refused(cfg), ["accounts.gitea"], "only the account that did not opt in is refused")
        XCTAssertEqual(FleetEngine.requiredMode(config: cfg, account: "ado"), .shared)
        XCTAssertEqual(FleetEngine.requiredMode(config: cfg, account: "github"), .strict)
    }

    func testAnAccountOptInBeatsTheFleetAndAStricterProjectStillWins() {
        var sharedAzure = azure
        sharedAzure.isolation = .shared
        XCTAssertTrue(refused(config([sharedAzure], isolation: .strict)).isEmpty)

        var tightened = config([sharedAzure])
        tightened.projects = [.init(pattern: "acme/secret", isolation: .strict)]
        XCTAssertEqual(refused(tightened), ["accounts.ado"])

        var sharedBitbucket = bitbucket
        sharedBitbucket.isolation = .shared
        XCTAssertTrue(refused(config([sharedBitbucket])).isEmpty)
        var routed = config([sharedBitbucket])
        routed.projects = [.init(pattern: "acme/web", isolation: .strict)]
        XCTAssertEqual(refused(routed), ["accounts.gitea"], "a project for the one repository wins")
    }

    private func makeEngine(_ config: KinhinConfig, github: FakeGitHub = FakeGitHub()) -> FleetEngine {
        let engine = FleetEngine(
            config: config, github: github, tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            dependencies: .init(tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20)))
        // The refusal is read from the config's account, so the shared Gitea fake can stand in for its forge.
        let forge = FakeGitea()
        forge.queueDepth = 1
        engine.forgeState.withLock { $0.byPlatform["gitea"] = forge }
        return engine
    }

    func testNoRunnerStartsAndTheStatusNamesTheAccount() async throws {
        var cfg = config([bitbucket])
        cfg.minRunners = 2
        cfg.warmPool = 1
        let engine = makeEngine(cfg)

        try await engine.reconcileOnce()

        let status = await engine.status()
        XCTAssertTrue(status.records.isEmpty, "\(status.records)")
        XCTAssertEqual(status.queueDepth, 1, "the job is shown as waiting")
        let alert = try XCTUnwrap(status.alerts?.first { $0.source == "isolation" })
        XCTAssertTrue(alert.message.contains("accounts.gitea"), alert.message)
        XCTAssertTrue(alert.message.contains("isolation: shared"), alert.message)
    }

    func testAnotherAccountStillGetsItsRunners() async throws {
        var cfg = config([.init(name: "github", forge: .github, scope: "acme/widgets"), bitbucket])
        cfg.minRunners = 1
        let engine = makeEngine(cfg)

        try await engine.reconcileOnce()

        let records = await engine.status().records
        XCTAssertEqual(records.map(\.platform), ["github"])
    }

    func testIdleInstancesOfARefusedAccountAreRetired() async throws {
        let engine = makeEngine(config([bitbucket]))
        for (name, runtime) in [("kinhin-vm", RuntimeID.tart), ("kinhin-host", .host)] {
            var record = VMRecord(id: name, phase: .ready)
            record.platform = "gitea"
            record.runtimeID = runtime
            record.isolation = runtime == .host ? nil : IsolationMode.strict.rawValue
            engine.store.upsert(record)
        }

        try await engine.reconcileOnce()

        try await waitUntil(timeout: 10) { engine.store.all.isEmpty }
    }
}
