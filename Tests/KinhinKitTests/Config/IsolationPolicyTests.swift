import XCTest

@testable import KinhinKit

/// What each isolation mode forbids, and which mode a job gets.
final class IsolationPolicyTests: XCTestCase {
    func testStrictForcesTheTightestSettings() {
        let policy = IsolationPolicy.make(.strict, explicit: true)
        XCTAssertEqual(policy.maxRunnersPerVM, 1)
        XCTAssertTrue(policy.requiresSoftnet)
        XCTAssertEqual(policy.cache, .off)
        XCTAssertFalse(policy.runnerUserSudo)
        XCTAssertFalse(policy.dockerGroup)
        XCTAssertTrue(policy.hardenContainers)
        XCTAssertEqual(policy.effectiveRunnersPerVM(4), 1)
        XCTAssertTrue(policy.effectiveSoftnet(nil))
        XCTAssertTrue(policy.effectiveSoftnet(false))
    }

    func testStrictHostsAsManyRunnersAsItIsToldAndStaysStrictOtherwise() {
        let policy = IsolationPolicy.make(.strict, explicit: true, strictRunnersPerVM: 3)
        XCTAssertEqual(policy.maxRunnersPerVM, 3)
        XCTAssertEqual(policy.effectiveRunnersPerVM(3), 3)
        XCTAssertEqual(policy.effectiveRunnersPerVM(1), 1, "what it was made with is a cap, not a count")
        XCTAssertEqual(policy.effectiveRunnersPerVM(5), 3)
        XCTAssertTrue(policy.sharesStrictGuest)
        XCTAssertTrue(policy.requiresSoftnet)
        XCTAssertFalse(policy.runnerUserSudo)
        XCTAssertFalse(policy.dockerGroup)
        XCTAssertEqual(policy.cache, .off)
        XCTAssertFalse(IsolationPolicy.make(.strict, explicit: true).sharesStrictGuest)
        XCTAssertFalse(IsolationPolicy.make(.shared, explicit: true, strictRunnersPerVM: 3).sharesStrictGuest)
        XCTAssertEqual(IsolationPolicy.make(.shared, explicit: true, strictRunnersPerVM: 3).effectiveRunnersPerVM(2), 2)
    }

    func testSharedKeepsTodaysBehaviourWithASeededCache() {
        let policy = IsolationPolicy.make(.shared, explicit: true)
        XCTAssertNil(policy.maxRunnersPerVM)
        XCTAssertFalse(policy.requiresSoftnet)
        XCTAssertEqual(policy.cache, .seeded)
        XCTAssertTrue(policy.runnerUserSudo)
        XCTAssertTrue(policy.dockerGroup)
        XCTAssertFalse(policy.hardenContainers)
        XCTAssertEqual(policy.effectiveRunnersPerVM(4), 4)
        XCTAssertFalse(policy.effectiveSoftnet(nil))
        XCTAssertTrue(policy.effectiveSoftnet(true), "the configured tart_softnet still applies")
    }

    func testNoneIsTheOnlyModeWithAWritableSharedCache() {
        XCTAssertEqual(IsolationPolicy.make(.off, explicit: true).cache, .writable)
        XCTAssertEqual(IsolationMode.off.rawValue, "none")
        XCTAssertEqual(IsolationPolicy.standard.mode, .shared)
        XCTAssertFalse(IsolationPolicy.standard.explicit)
    }

    func testEffectiveRunnersPerVMNeverRaisesTheConfiguredValue() {
        XCTAssertEqual(IsolationPolicy.make(.strict, explicit: false).effectiveRunnersPerVM(1), 1)
        XCTAssertEqual(IsolationPolicy.make(.strict, explicit: false).effectiveRunnersPerVM(0), 1)
    }

    // MARK: - Resolver

    func testJobOriginMirrorsTheForgeJobRule() {
        XCTAssertEqual(JobOrigin.from(isFork: true, forkKnown: true), .fork)
        XCTAssertEqual(JobOrigin.from(isFork: true, forkKnown: false), .fork)
        XCTAssertEqual(JobOrigin.from(isFork: false, forkKnown: false), .unknown)
        XCTAssertEqual(JobOrigin.from(isFork: false, forkKnown: true), .trusted)
    }

    func testUnconfiguredJobsAreStrictUnlessTrusted() {
        XCTAssertEqual(IsolationResolver.policy(explicit: nil, origin: .fork).mode, .strict)
        XCTAssertEqual(IsolationResolver.policy(explicit: nil, origin: .unknown).mode, .strict)
        let trusted = IsolationResolver.policy(explicit: nil, origin: .trusted)
        XCTAssertEqual(trusted.mode, .shared)
        XCTAssertFalse(trusted.explicit)
        XCTAssertFalse(IsolationResolver.policy(explicit: nil, origin: .fork).explicit)
    }

    func testAnExplicitModeBeatsTheOrigin() {
        let relaxed = IsolationResolver.policy(explicit: .shared, origin: .fork)
        XCTAssertEqual(relaxed.mode, .shared)
        XCTAssertTrue(relaxed.explicit)
        XCTAssertEqual(relaxed.origin, .fork)
        XCTAssertEqual(IsolationResolver.policy(explicit: .strict, origin: .trusted).mode, .strict)
    }

    // MARK: - Config precedence

    private func config() -> KinhinConfig {
        var cfg = KinhinConfig.default
        cfg.isolation = .shared
        cfg.projects = [
            .init(pattern: "acme/*", isolation: .strict), .init(pattern: "acme/plain"),
        ]
        cfg.runtimes = .init(routes: [
            .init(pattern: "acme/web", runtime: .tart, isolation: .off),
            .init(pattern: "acme/web@Nightly", runtime: .tart, isolation: .strict),
            .init(pattern: "acme/tidy", runtime: .tart),
        ])
        return cfg
    }

    func testRouteBeatsProjectBeatsFleet() {
        let cfg = config()
        XCTAssertEqual(cfg.configuredIsolation(repository: "acme/web"), .off, "route")
        XCTAssertEqual(cfg.configuredIsolation(repository: "acme/other"), .strict, "project pattern")
        XCTAssertEqual(cfg.configuredIsolation(repository: "acme/tidy"), .strict, "a route without a mode defers")
        XCTAssertEqual(cfg.configuredIsolation(repository: "acme/plain"), .shared, "a project without a mode defers")
        XCTAssertEqual(cfg.configuredIsolation(repository: "other/repo"), .shared, "fleet")
        XCTAssertEqual(cfg.configuredIsolation(repository: nil), .shared)
    }

    func testAWorkflowRouteBeatsTheRepoRoute() {
        let cfg = config()
        XCTAssertEqual(cfg.configuredIsolation(repository: "Acme/Web", workflow: "nightly"), .strict)
        XCTAssertEqual(cfg.configuredIsolation(repository: "acme/web", workflow: "CI"), .off)
    }

    func testNothingConfiguredLeavesTheOriginToDecide() {
        let cfg = KinhinConfig.default
        XCTAssertNil(cfg.configuredIsolation(repository: "acme/web"))
        XCTAssertEqual(cfg.isolationPolicy(repository: "acme/web", origin: .fork).mode, .strict)
        XCTAssertEqual(cfg.isolationPolicy(repository: "acme/web", origin: .trusted).mode, .shared)
    }

    func testOnlyBitbucketDoesNotKeepRunnersApart() {
        let withUsers = ForgeID.allCases.filter(\.hasPerRunnerUsers)
        XCTAssertEqual(Set(ForgeID.allCases).subtracting(withUsers), [.bitbucket])
    }
}
