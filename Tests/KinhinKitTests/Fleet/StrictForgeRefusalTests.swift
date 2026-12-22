import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `strict` starts no runner for an account it cannot serve. Here that is Bitbucket with a Linux image only: its runner
/// stays outside the guest, which needs a macOS one.
final class StrictForgeRefusalTests: XCTestCase {
    private func config(_ accounts: [AccountConfig], isolation: IsolationMode? = nil) -> KinhinConfig {
        var config = makeTestConfig()
        config.isolation = isolation
        config.accounts = accounts
        config.hostRunsTart = true
        config.baseImage = "ghcr.io/cirruslabs/ubuntu:latest"
        return config
    }

    private let bitbucket = AccountConfig(name: "gitea", forge: .bitbucket, scope: "acme/web")
    private let azure = AccountConfig(
        name: "ado", forge: .azuredevops, scope: "Default", instance: "https://dev.azure.com/acme")

    private func refused(_ config: KinhinConfig) -> [String] {
        config.strictRefusedEntries(isMacOSHost: true).map(\.key)
    }

    func testOnlyBitbucketIsRefused() {
        XCTAssertEqual(refused(config([bitbucket, azure])), ["accounts.gitea"], "Azure DevOps holds its jobs")
        XCTAssertTrue(refused(config([bitbucket, azure], isolation: .shared)).isEmpty)
        XCTAssertTrue(refused(config([bitbucket, azure], isolation: .off)).isEmpty)
    }

    func testPerRepositoryOverridesAreHonored() {
        var loosened = config([bitbucket])
        loosened.projects = [.init(pattern: "acme/web", isolation: .shared)]
        XCTAssertTrue(refused(loosened).isEmpty, "the one repository this account serves is shared")

        var tightened = config([bitbucket], isolation: .shared)
        tightened.projects = [.init(pattern: "acme/web", isolation: .strict)]
        XCTAssertEqual(refused(tightened), ["accounts.gitea"])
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
        var sharedBitbucket = bitbucket
        sharedBitbucket.isolation = .shared
        XCTAssertTrue(refused(config([sharedBitbucket], isolation: .strict)).isEmpty)
        var routed = config([sharedBitbucket])
        routed.projects = [.init(pattern: "acme/web", isolation: .strict)]
        XCTAssertEqual(refused(routed), ["accounts.gitea"], "a project for the one repository wins")
    }

    private func makeEngine(_ config: KinhinConfig, github: FakeGitHub = FakeGitHub()) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20))
        dependencies.isMacOSGuest = { _ in false }
        let engine = FleetEngine(
            config: config, github: github, tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            dependencies: dependencies)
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
