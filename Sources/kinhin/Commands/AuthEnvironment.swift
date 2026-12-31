import Foundation
import KinhinKit

/// Injectable dependencies for the auth command. `.live` talks to the real
/// Keychain, stdin, forge APIs, and daemon socket; tests substitute recording
/// doubles so token flows never touch the login Keychain or the network.
///
/// The `fail`/`exit` hooks are throwing `Never`-returning functions: live
/// behavior terminates the process, tests throw a catchable error and assert
/// on the code/message instead.
struct AuthEnvironment: Sendable {
    var save: @Sendable (String, ForgeID) throws -> Void
    /// Returns the stored token for the forge, or nil when none is stored.
    var load: @Sendable (ForgeID) throws -> String?
    var delete: @Sendable (ForgeID) -> Void
    /// Interactive read for `auth set` without --token (raw stdin line).
    var readToken: @Sendable () -> String?
    /// `auth status` probe — throws when the forge rejects the token.
    var checkGitHub: @Sendable (GitHubCredentials) async throws -> Void
    var checkGitea: @Sendable (GiteaCredentials) async throws -> Void
    var checkGitLab: @Sendable (GitLabCredentials) async throws -> Void = { credentials in
        let report = await TokenHealthCheck.gitlab(
            token: credentials.token, scope: credentials.scope, instance: credentials.instance)
        guard report.ok else { throw CLIError(report.message) }
    }
    var checkBuildkite: @Sendable (BuildkiteCredentials) async throws -> Void = { credentials in
        let report = await TokenHealthCheck.buildkite(token: credentials.token, scope: credentials.scope)
        guard report.ok else { throw CLIError(report.message) }
    }
    var checkAzureDevOps: @Sendable (AzureDevOpsCredentials) async throws -> Void = { credentials in
        let report = await TokenHealthCheck.azureDevOps(
            token: credentials.token, scope: credentials.scope, instance: credentials.instance)
        guard report.ok else { throw CLIError(report.message) }
    }
    var checkBitbucket: @Sendable (BitbucketCredentials) async throws -> Void = { credentials in
        let report = await TokenHealthCheck.bitbucket(token: credentials.token, scope: credentials.scope)
        guard report.ok else { throw CLIError(report.message) }
    }
    var checkKinhinRelay: @Sendable (AccountConfig, String) async throws -> Void = { account, token in
        let report = await TokenHealthCheck.kinhinRelay(token: token, account: account)
        guard report.ok else { throw CLIError(report.message) }
    }
    var loadConfig: @Sendable () -> KinhinConfig
    /// Best-effort live-swap notification to a running daemon.
    var notifyDaemon: @Sendable (String, ForgeID) -> Void
    /// stderr `kinhin: <message>` + exit 1.
    var fail: @Sendable (String) throws -> Never
    /// Bare exit (stdout already carries the user-facing line).
    var exit: @Sendable (Int) throws -> Never
    /// Named-account token access (`--account NAME`, `auth add/remove`).
    var saveAccount: @Sendable (String, ForgeID, String) throws -> Void = {
        try KeychainTokenStore.save($0, forge: $1, name: $2)
    }
    var loadAccount: @Sendable (ForgeID, String) throws -> String? = {
        try KeychainTokenStore.load(forge: $0, name: $1)
    }
    /// Every Keychain account repair covers: current-service items plus
    /// legacy-service items, labelled `legacy:<account>`.
    var listAccounts: @Sendable () throws -> [KeychainVerifyRow] = {
        try KeychainTokenStore.repairAccounts()
    }
    /// Reads a raw token account with the macOS Keychain prompt allowed.
    /// Only `auth repair` uses this; every other path must stay fail-fast.
    var loadAllowingPrompt: @Sendable (KeychainVerifyRow) throws -> String? = {
        try KeychainTokenStore.loadAllowingPrompt(account: $0.account, legacy: $0.legacy)
    }
    /// Reads every stored account in a *new* process through the fail-fast
    /// path. macOS remembers the prompt answer for the process that asked, so
    /// a read here cannot tell **Always Allow** from a one-time **Allow**;
    /// only a fresh process shows which one the click was. One run verifies
    /// every item, so callers do not spawn one process per item.
    var verifyFreshProcessReads: @Sendable () throws -> [KeychainVerifyRow] = {
        try Self.readInFreshProcess()
    }
    var deleteAccount: @Sendable (ForgeID, String) -> Void = { KeychainTokenStore.delete(forge: $0, name: $1) }
    /// Best-effort live-swap notification for a named account: (account, token).
    var notifyDaemonAccount: @Sendable (String, String) -> Void = { account, token in
        notifyDaemonTokenReplaced(.account(account), token: token)
    }
    /// The config file `auth add/remove` edit.
    var configURL: URL = Paths.config
    /// Config fixture for `auth status --json`: nil property → read the live
    /// file (tolerant of a missing one); a set value → use it instead, so
    /// tests never touch the developer's real config.
    var jsonConfig: KinhinConfig?? = nil
    /// The host the config is judged on: the Mac this CLI runs on, or a test's named fleet.
    var host: HostFacts = .current()

    /// Static so `live`'s initializer can reference them without touching
    /// instance state (Swift forbids instance members in property initializers).
    static func fail(_ message: String) -> Never {
        kinhin.fail(message, exit: .auth)
    }

    static func exit(_ code: Int) -> Never {
        Foundation.exit(Int32(code))
    }

    /// Runs `kinhin --keychain-verify` in a child process and returns the
    /// fail-fast read result for every stored account. The child shares no
    /// Keychain grant with this process, so `ok == true` means the daemon's
    /// read works too.
    static func readInFreshProcess() throws -> [KeychainVerifyRow] {
        guard let executable = Bundle.main.executablePath else {
            throw CLIError("could not find the kinhin executable to re-check the Keychain")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["--keychain-verify"]
        let output = Pipe()
        process.standardOutput = output
        // Stderr is not the answer; a stray warning must not fill the pipe.
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw CLIError("could not re-check the Keychain in a new process: \(error.localizedDescription)")
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        // Unparseable or empty output means "could not verify", never "restored".
        guard let rows = try? JSONDecoder().decode([KeychainVerifyRow].self, from: data), !rows.isEmpty else {
            throw CLIError("the new process returned no verification result")
        }
        return rows
    }

    /// `auth status --json` works without a config file — the report's
    /// job is to *report* what's missing, not die on it. A config that exists
    /// but does not load says so on stderr instead of reading as "no config".
    static func loadConfigTolerant(
        at url: URL = Paths.config, host: HostFacts = .current(), warn report: (String) -> Void = { kinhin.warn($0) }
    ) -> KinhinConfig? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            return try ConfigLoader.load(from: url, host: host)
        } catch {
            report("could not read the config (\(error.localizedDescription)); reporting without it")
            return nil
        }
    }

    /// The config account lookups read: the test fixture when set, else the
    /// live file (nil when missing or unreadable).
    var lookupConfig: KinhinConfig? {
        if let fixture = jsonConfig { fixture } else { Self.loadConfigTolerant(host: host) }
    }

    static let live = AuthEnvironment(
        save: { try KeychainTokenStore.save($0, forge: $1) },
        load: { try KeychainTokenStore.load(forge: $0) },
        delete: { KeychainTokenStore.delete(forge: $0) },
        readToken: { readSecretLine() },
        checkGitHub: { credentials in _ = try await GitHubClient(credentials: credentials).listRunners() },
        checkGitea: { credentials in _ = try await GiteaClient(credentials: credentials).fetchRegistrationToken() },
        loadConfig: { loadConfigOrExit() },
        notifyDaemon: { token, forge in notifyDaemonTokenReplaced(.forge(forge), token: token) },
        fail: { Self.fail($0) },
        exit: { Self.exit($0) }
    )
}
