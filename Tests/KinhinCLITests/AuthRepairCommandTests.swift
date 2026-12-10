import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin

/// `auth repair`: a rebuilt ad-hoc binary asks for Keychain access once, then
/// verifies in a new process that the daemon's fail-fast read works. No real
/// Keychain is touched.
final class AuthRepairCommandTests: XCTestCase {
    private struct State {
        var loadCalls = 0
        var promptCalls = 0
        var freshChecks = 0
        var token = "ghp_secret"
        var promptGranted = true
        /// False models a one-time **Allow**: the process that asked keeps the
        /// answer, a new process does not.
        var persisted = true
    }

    private final class Recorder: Sendable {
        let state = Mutex(State())

        /// The daemon's fail-fast read. macOS remembers the answer for this
        /// process, so it succeeds after a prompt even when nothing persisted.
        func load() -> String? {
            var blocked = false
            state.withLock { state in
                state.loadCalls += 1
                blocked = state.promptCalls == 0
            }
            return blocked ? nil : state.withLock { $0.token }
        }

        func loadAllowingPrompt() throws -> String? {
            let granted = state.withLock { state in
                state.promptCalls += 1
                return state.promptGranted
            }
            guard granted else {
                throw KeychainTokenStore.TokenError.unreadable(account: "github-pat", reason: "denied")
            }
            return state.withLock { $0.token }
        }

        /// The fail-fast read from a new process: it only succeeds when the
        /// click was **Always Allow**.
        func verifyFreshProcess() -> Bool {
            state.withLock { state in
                state.freshChecks += 1
                return state.persisted && state.promptCalls > 0
            }
        }
    }

    private func environment(_ recorder: Recorder, accounts: [AccountConfig]? = nil) -> AuthEnvironment {
        var config = KinhinConfig.default
        config.accounts = accounts ?? [AccountConfig(name: "github", forge: .github, scope: "acme/widgets")]
        let frozen = config
        var environment = AuthEnvironment(
            save: { _, _ in },
            load: { _ in nil },
            delete: { _ in },
            readToken: { nil },
            checkGitHub: { _ in },
            checkGitea: { _ in },
            loadConfig: { frozen },
            notifyDaemon: { _, _ in },
            fail: { throw AuthTestSupport.AuthFailure(message: $0) },
            exit: { throw AuthTestSupport.AuthExit(code: $0) }
        )
        environment.jsonConfig = .some(frozen)
        environment.loadAccount = { _, _ in
            // The first read is the daemon's fail-fast path: it is blocked
            // until the prompt has been answered.
            if recorder.load() == nil {
                throw KeychainTokenStore.TokenError.unreadable(account: "github-pat", reason: "denied")
            }
            return recorder.state.withLock { $0.token }
        }
        environment.loadAllowingPrompt = { _, _ in try recorder.loadAllowingPrompt() }
        environment.verifyFreshProcessRead = { _, _ in recorder.verifyFreshProcess() }
        return environment
    }

    func testRepairPromptsThenVerifiesInANewProcess() async throws {
        let recorder = Recorder()
        try await AuthCommand.run(["auth", "repair"], environment: environment(recorder))

        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 1)
        XCTAssertEqual(recorder.state.withLock { $0.loadCalls }, 1, "only the first, prompt-free read")
        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 1, "the re-check must always run")
    }

    /// The reported bug: an **Allow** click that does not persist made this
    /// process's fail-fast read succeed, so the command claimed success.
    func testOneTimeAllowIsNotReportedAsRestored() async throws {
        let recorder = Recorder()
        recorder.state.withLock { $0.persisted = false }
        let printed = try await captureStdout {
            do {
                try await AuthCommand.run(["auth", "repair"], environment: self.environment(recorder))
                XCTFail("a one-time Allow must exit non-zero")
            } catch let exit as AuthTestSupport.AuthExit {
                XCTAssertEqual(exit.code, 1)
            } catch {
                XCTFail("expected AuthExit, got \(error)")
            }
        }

        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 1)
        XCTAssertFalse(printed.contains("access restored"), printed)
        XCTAssertTrue(printed.contains("did not grant lasting access"), printed)
    }

    func testPersistentGrantIsReportedRestored() async throws {
        let recorder = Recorder()
        let printed = try await captureStdout {
            try await AuthCommand.run(["auth", "repair"], environment: self.environment(recorder))
        }

        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 1)
        XCTAssertTrue(printed.contains("access restored"), printed)
        XCTAssertTrue(printed.contains("restart the daemon"), printed)
    }

    func testAlreadyReadableTokenSkipsThePrompt() async throws {
        let recorder = Recorder()
        recorder.state.withLock { $0.promptCalls = 1 }  // pretend this build already has access
        try await AuthCommand.run(["auth", "repair"], environment: environment(recorder))

        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 1, "no extra prompt")
        XCTAssertEqual(recorder.state.withLock { $0.loadCalls }, 1)
        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 0)
    }

    func testDeniedPromptExitsNonZero() async {
        let recorder = Recorder()
        recorder.state.withLock { $0.promptGranted = false }
        do {
            try await AuthCommand.run(["auth", "repair"], environment: environment(recorder))
            XCTFail("a denied prompt must exit non-zero")
        } catch let exit as AuthTestSupport.AuthExit {
            XCTAssertEqual(exit.code, 1)
        } catch {
            XCTFail("expected AuthExit, got \(error)")
        }
        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 1)
        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 0)
    }

    func testNoAccountsExitsNonZeroWithoutPrompting() async {
        let recorder = Recorder()
        do {
            try await AuthCommand.run(
                ["auth", "repair"], environment: environment(recorder, accounts: []))
            XCTFail("without an account there is nothing to repair")
        } catch let exit as AuthTestSupport.AuthExit {
            XCTAssertEqual(exit.code, 1)
        } catch {
            XCTFail("expected AuthExit, got \(error)")
        }
        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 0)
        XCTAssertEqual(recorder.state.withLock { $0.loadCalls }, 0)
    }

    func testHelpExplainsAlwaysAllow() {
        let page = helpText(for: ["auth", "repair"])
        XCTAssertTrue(page.contains("Always Allow"), page)
        XCTAssertTrue(page.contains("daemon"), page)
    }

    /// Runs `body` with stdout on a scratch file and returns what it printed.
    /// A pipe would deadlock: fd 1 stays a live write end after `dup2`.
    private func captureStdout(_ body: () async throws -> Void) async throws -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("auth-repair-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        guard let out = FileHandle(forWritingAtPath: url.path) else {
            throw NSError(
                domain: "captureStdout", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "no write handle on \(url.path)"])
        }
        let fd = FileHandle.standardOutput.fileDescriptor
        let saved = Darwin.dup(fd)
        Darwin.fflush(stdout)
        Darwin.dup2(out.fileDescriptor, fd)
        defer {
            Darwin.fflush(stdout)
            Darwin.dup2(saved, fd)
            Darwin.close(saved)
            try? out.close()
            try? FileManager.default.removeItem(at: url)
        }
        try await body()
        Darwin.fflush(stdout)
        return try String(contentsOf: url, encoding: .utf8)
    }
}
