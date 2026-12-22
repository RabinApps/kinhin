import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A Tart guest with several runners puts each in its own guest user, in every isolation mode, and the guest's SSH
/// user (`admin`, passwordless `sudo`, a known password on the stock images) must not be one `su` away from them.
/// `TartRuntime.registrationScript` prepends `lockGuestAdminScript` for exactly those guests. The script's own
/// behaviour is `StrictGuestScriptTests`; these tests pin when it is added and where it sits in the script.
final class GuestAdminLockRegistrationTests: XCTestCase {
    private func route(_ mode: IsolationMode, sandbox: Bool = false, sudo: Bool = false) -> RepoRoute {
        RepoRoute(
            repo: "acme/widgets", image: "img", ephemeral: true, bootTimeout: 30, runnerUserSudo: sudo,
            runnerSandbox: sandbox, isolation: .make(mode, explicit: true, strictRunnersPerVM: 2))
    }

    private func script(_ mode: IsolationMode, runners: Int, sudo: Bool = false) async throws -> String {
        let github = GitHubForge(
            credentials: .github(token: "t", scope: "acme/widgets"), labels: ["kinhin"], client: FakeGitHub())
        return try await TartRuntime(tart: FakeTart(), bootTimeout: { 30 }).registrationScript(
            forge: github, token: "RT", runnerTokens: [:], name: "kinhin-1", runnerCount: runners,
            route: route(mode, sudo: sudo), labels: nil)
    }

    private let marker = "could not replace the password"

    func testEveryModeWithSeveralRunnersLocksTheGuestAdmin() async throws {
        for mode in [IsolationMode.strict, .shared, .off] {
            let text = try await script(mode, runners: 2)
            XCTAssertTrue(text.contains(marker), "\(mode)")
            XCTAssertEqual(text.components(separatedBy: marker).count, 2, "\(mode): the lock is in the script once")
        }
    }

    func testASingleRunnerGuestIsLeftAlone() async throws {
        for mode in [IsolationMode.strict, .shared, .off] {
            let text = try await script(mode, runners: 1)
            XCTAssertFalse(text.contains(marker), "\(mode): a single runner runs as admin, which keeps its password")
            XCTAssertFalse(text.contains("dscl . -passwd"), "\(mode)")
        }
    }

    func testRunnerUserSudoDoesNotChangeTheLock() async throws {
        let with = try await script(.shared, runners: 2, sudo: true)
        XCTAssertTrue(with.contains(marker), "harmless when the runner users are root anyway")
    }

    func testTheLockComesBeforeAnyRunnerUserOrRunnerExists() async throws {
        for mode in [IsolationMode.strict, .shared, .off] {
            let lines = try await script(mode, runners: 2).split(separator: "\n").map(String.init)
            let lock = try XCTUnwrap(lines.firstIndex { $0.contains(marker) }, "\(mode)")
            let firstUser = try XCTUnwrap(
                lines.firstIndex { $0.contains("kinhin-r1") || $0.contains("useradd") }, "\(mode)")
            let firstRegister = try XCTUnwrap(lines.firstIndex { $0.contains("config.sh") }, "\(mode)")
            let firstStart = try XCTUnwrap(lines.firstIndex { $0.contains("run.sh") }, "\(mode)")
            XCTAssertLessThan(lock, firstUser, "\(mode): no runner user may exist while admin's password is known")
            XCTAssertLessThan(lock, firstRegister, "\(mode)")
            XCTAssertLessThan(lock, firstStart, "\(mode)")
        }
    }

    /// A runner user could otherwise ask Tart's agent to run something as the guest admin.
    func testTheGuestAgentIsStoppedBeforeAnyRunnerUserExistsAndOnlyInSharedGuests() async throws {
        let stopped = "could not stop Tart's guest agent"
        for mode in [IsolationMode.strict, .shared, .off] {
            let text = try await script(mode, runners: 2)
            let stop = try XCTUnwrap(text.range(of: stopped), "\(mode)")
            let firstUser = try XCTUnwrap(text.range(of: "kinhin-r1"), "\(mode)")
            XCTAssertLessThan(stop.lowerBound, firstUser.lowerBound, "\(mode)")
            let single = try await script(mode, runners: 1)
            XCTAssertFalse(single.contains(stopped), "\(mode): a single runner is admin already")
        }
    }

    func testTheLoginPathPreludeStaysFirst() async throws {
        let text = try await script(.shared, runners: 2)
        XCTAssertTrue(text.hasPrefix(RunnerBootstrap.guestLoginPathPrelude), "the lock's commands need the login PATH")
    }
}
