import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `isolation: shared` and `none` guests with several runners get the same guest-admin lock as `strict` ones, through
/// the whole engine path (boot, registration script over SSH). The script itself is `StrictGuestScriptTests`; the
/// strict case is `StrictSharedGuestTests`.
final class SharedGuestAdminLockEngineTests: XCTestCase {
    private func config(_ mode: IsolationMode, runners: Int) -> KinhinConfig {
        var config = makeTestConfig(repo: "acme/widgets")
        config.isolation = mode
        config.runnersPerVM = runners
        return config
    }

    private func registrationScripts(_ mode: IsolationMode, runners: Int) async throws -> [String] {
        let github = FakeGitHub()
        github.queueDepth = 1
        let ssh = FakeSSH()
        let engine = FleetEngine(
            config: config(mode, runners: runners), github: github, tart: FakeTart(), store: makeTestStore(),
            ssh: ssh, host: testHost,
            dependencies: .init(tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20)))
        try await engine.reconcileOnce()
        try await waitUntil { await engine.status().records.first?.phase == .ready }
        return ssh.scripts
    }

    func testSharedAndNoneGuestsWithSeveralRunnersAreLockedBeforeTheFirstRunnerUser() async throws {
        for mode in [IsolationMode.shared, .off] {
            let scripts = try await registrationScripts(mode, runners: 2)
            let script = try XCTUnwrap(scripts.first { $0.contains("kinhin-r1") }, "\(mode)")
            let lock = try XCTUnwrap(script.range(of: "could not replace the password"), "\(mode)")
            let user = try XCTUnwrap(script.range(of: "kinhin-r1"), "\(mode)")
            XCTAssertLessThan(lock.lowerBound, user.lowerBound, "\(mode): the lock comes before the first runner user")
        }
    }

    func testSharedAndNoneGuestsWithOneRunnerAreLeftAlone() async throws {
        for mode in [IsolationMode.shared, .off] {
            let scripts = try await registrationScripts(mode, runners: 1)
            XCTAssertFalse(scripts.isEmpty, "\(mode)")
            XCTAssertFalse(scripts.contains { $0.contains("could not replace the password") }, "\(mode)")
        }
    }
}
