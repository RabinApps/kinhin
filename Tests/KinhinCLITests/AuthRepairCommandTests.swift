import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin

/// `auth repair`: a rebuilt ad-hoc binary asks for Keychain access on every
/// item (forge, alerts, telemetry), then verifies in a new process that the
/// daemon's fail-fast read works. No real Keychain is touched.
final class AuthRepairCommandTests: XCTestCase {
    private struct State {
        var promptCalls = 0
        var freshChecks = 0
        var token = "ghp_secret"
        var tokenByAccount: [String: String] = [:]
        var promptGranted = true
        /// False models a one-time **Allow**: the process that asked keeps the
        /// answer, a new process does not.
        var persisted = true
        var storeItems: [KeychainVerifyRow] = [KeychainVerifyRow(account: "github-pat", ok: false)]
    }

    private final class Recorder: Sendable {
        let state = Mutex(State())

        /// The fail-fast read from this process. Repair never calls it: macOS
        /// remembers a prompt answer for the asking process, so it cannot
        /// prove anything. The counter exists to pin that down.
        func load() -> String? {
            state.withLock { $0.promptCalls == 0 ? nil : $0.token }
        }

        func loadAllowingPrompt(row: KeychainVerifyRow) throws -> String? {
            let outcome = state.withLock { state -> (granted: Bool, token: String?) in
                state.promptCalls += 1
                return (state.promptGranted, state.tokenByAccount[row.account] ?? state.token)
            }
            guard outcome.granted else {
                throw KeychainTokenStore.TokenError.unreadable(account: row.displayAccount, reason: "denied")
            }
            return outcome.token
        }

        /// The fail-fast read from a new process: it only succeeds when the
        /// click was **Always Allow**. One call returns rows for every item.
        /// A denied prompt leaves every item blocked in a new process.
        func verifyFreshProcess() -> [KeychainVerifyRow] {
            state.withLock { state in
                state.freshChecks += 1
                let granted = state.promptGranted && state.promptCalls > 0
                return state.storeItems.map { row in
                    KeychainVerifyRow(
                        account: row.account, ok: granted && state.persisted, legacy: row.legacy)
                }
            }
        }
    }

    private func environment(_ recorder: Recorder) -> AuthEnvironment {
        var config = KinhinConfig.default
        config.accounts = [AccountConfig(name: "github", forge: .github, scope: "acme/widgets")]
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
        environment.listAccounts = { recorder.state.withLock { $0.storeItems } }
        environment.loadAllowingPrompt = { try recorder.loadAllowingPrompt(row: $0) }
        environment.verifyFreshProcessReads = { recorder.verifyFreshProcess() }
        return environment
    }

    func testRepairPromptsThenVerifiesInANewProcess() async throws {
        let recorder = Recorder()
        try await AuthCommand.run(["auth", "repair"], environment: environment(recorder))

        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 1)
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

    /// Repair covers every item in the store, not only configured forge
    /// accounts: alert and telemetry tokens block the daemon the same way.
    func testRepairCoversEveryKeychainItem() async throws {
        let recorder = Recorder()
        recorder.state.withLock {
            $0.storeItems = [
                .init(account: "alerts:webhook", ok: false),
                .init(account: "github-pat", ok: false),
                .init(account: "telemetry:collector", ok: false),
            ]
            $0.tokenByAccount = [
                "alerts:webhook": "alert-token-value", "telemetry:collector": "telemetry-token-value",
            ]
        }
        try await AuthCommand.run(["auth", "repair"], environment: environment(recorder))

        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 3, "one prompt per item")
        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 1, "one fresh-process verify for all items")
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
        XCTAssertEqual(
            recorder.state.withLock { $0.freshChecks }, 1, "every account is freshly verified, even a denied one")
    }

    /// A denied first prompt can still be granted by a later **Always
    /// Allow**: the fresh rows decide every account's final status.
    func testLaterAlwaysAllowRestoresDeniedAccount() async throws {
        let recorder = Recorder()
        recorder.state.withLock {
            $0.storeItems = [
                .init(account: "github-pat", ok: false),
                .init(account: "alerts:webhook", ok: false),
            ]
            $0.tokenByAccount = ["alerts:webhook": "alert-token-value"]
        }
        var environment = environment(recorder)
        environment.loadAllowingPrompt = { row in
            if row.account == "github-pat" {
                throw KeychainTokenStore.TokenError.unreadable(account: row.displayAccount, reason: "timed out")
            }
            return try recorder.loadAllowingPrompt(row: row)
        }
        environment.verifyFreshProcessReads = {
            [
                KeychainVerifyRow(account: "github-pat", ok: true),
                KeychainVerifyRow(account: "alerts:webhook", ok: true),
            ]
        }
        let printed = try await captureStdout {
            try await AuthCommand.run(["auth", "repair"], environment: environment)
        }
        XCTAssertTrue(printed.contains("github-pat: access restored"), printed)
        XCTAssertTrue(printed.contains("alerts:webhook: access restored"), printed)
        XCTAssertFalse(printed.contains("did not grant lasting access"), printed)
    }

    /// Missing fresh rows count as blocked, never restored.
    func testMissingVerifyRowsStayBlocked() async throws {
        let recorder = Recorder()
        var environment = environment(recorder)
        environment.verifyFreshProcessReads = { [] }
        do {
            try await AuthCommand.run(["auth", "repair"], environment: environment)
            XCTFail("missing verification must exit non-zero")
        } catch let exit as AuthTestSupport.AuthExit {
            XCTAssertEqual(exit.code, 1)
        } catch {
            XCTFail("expected AuthExit, got \(error)")
        }
    }

    /// Cancellation between prompts stops before the next prompt starts.
    func testCancellationStopsBeforeNextPrompt() async throws {
        let recorder = Recorder()
        recorder.state.withLock {
            $0.storeItems = [
                .init(account: "github-pat", ok: false),
                .init(account: "alerts:webhook", ok: false),
            ]
        }
        let environment = environment(recorder)
        // Drive cancellation through the task itself. The gate keeps the
        // command from starting until the task is already cancelled.
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let task = Task {
            for await _ in gate {}
            try await AuthCommand.run(["auth", "repair"], environment: environment)
        }
        task.cancel()
        open.finish()
        // The first checkCancellation in the loop sees the cancelled task
        // before any prompt runs.
        do {
            try await task.value
            XCTFail("cancelled repair must throw CancellationError")
        } catch is CancellationError {
            // expected: propagates, does not become a per-item failure
        }
        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 0, "no prompt starts once cancelled")
        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 0, "no verification after cancellation")
    }

    /// A token left under the pre-rename service still blocks the daemon's
    /// fall-back load, so repair must prompt for it too.
    func testRepairCoversLegacyServiceItems() async throws {
        let recorder = Recorder()
        recorder.state.withLock {
            $0.storeItems = [
                .init(account: "github-pat", ok: false),
                .init(account: "github-pat", ok: false, legacy: true),
            ]
        }
        let printed = try await captureStdout {
            try await AuthCommand.run(["auth", "repair"], environment: self.environment(recorder))
        }

        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 2, "one prompt per item, current and legacy")
        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 1, "one fresh-process verify for all items")
        XCTAssertTrue(printed.contains("legacy:github-pat: access restored"), printed)
    }

    func testNoItemsExitsNonZeroWithoutPrompting() async {
        let recorder = Recorder()
        recorder.state.withLock { $0.storeItems = [] }
        do {
            try await AuthCommand.run(["auth", "repair"], environment: environment(recorder))
            XCTFail("with no items there is nothing to repair")
        } catch let exit as AuthTestSupport.AuthExit {
            XCTAssertEqual(exit.code, 1)
        } catch {
            XCTFail("expected AuthExit, got \(error)")
        }
        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 0)
        XCTAssertEqual(recorder.state.withLock { $0.freshChecks }, 0)
    }

    func testListingFailureExitsNonZeroWithoutPrompting() async {
        let recorder = Recorder()
        var environment = environment(recorder)
        environment.listAccounts = { throw KeychainTokenStore.TokenError.unhandled(-25308) }
        do {
            try await AuthCommand.run(["auth", "repair"], environment: environment)
            XCTFail("a failed listing must exit non-zero")
        } catch let failure as AuthTestSupport.AuthFailure {
            XCTAssertTrue(failure.message.contains("could not list Keychain items"), failure.message)
        } catch {
            XCTFail("expected AuthFailure, got \(error)")
        }
        XCTAssertEqual(recorder.state.withLock { $0.promptCalls }, 0)
    }

    func testHelpExplainsAlwaysAllow() {
        let page = helpText(for: ["auth", "repair"])
        XCTAssertTrue(page.contains("Always Allow"), page)
        XCTAssertTrue(page.contains("daemon"), page)
        XCTAssertTrue(page.contains("telemetry"), page)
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
        let saved = dup(fd)
        // `fflush(nil)` flushes every stream; naming `stdout` is a concurrency error on Linux.
        fflush(nil)
        dup2(out.fileDescriptor, fd)
        defer {
            fflush(nil)
            dup2(saved, fd)
            close(saved)
            try? out.close()
            try? FileManager.default.removeItem(at: url)
        }
        try await body()
        fflush(nil)
        return try String(contentsOf: url, encoding: .utf8)
    }
}
