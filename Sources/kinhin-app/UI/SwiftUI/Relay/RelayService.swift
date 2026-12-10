import Foundation
import KinhinKit

/// Everything the app asks of Kinhin Relay and of the local config for it, behind one seam so the models are tested
/// without a network, a Keychain or a config file. `live` is the real thing.
struct RelayService: Sendable {
    /// The Kinhin Relay accounts in config.yaml.
    var accounts: @Sendable () throws -> [AccountConfig]
    /// The machine token stored for an account.
    var token: @Sendable (AccountConfig) throws -> String?
    /// Whether an address answers as a Kinhin Relay.
    var probe: @Sendable (String) async -> Bool
    /// The device-code sign-in; `onCode` gets the code to show while the person approves it.
    var signIn:
        @Sendable (_ server: String?, _ onCode: @escaping @Sendable (RelayDeviceSignIn.Code) async -> Void) async throws
            -> RelayDeviceSignIn.SignedIn
    /// Stores the token, then adds (or updates) the account in config.yaml.
    var save: @Sendable (AccountConfig, _ token: String) async throws -> Void
    /// Removes the account from config.yaml and its token from the Keychain.
    var remove: @Sendable (AccountConfig) throws -> Void
    var info: @Sendable (AccountConfig, String) async throws -> RelayMachineInfo
    var workspaces: @Sendable (AccountConfig, String) async throws -> RelayMachineWorkspaces
    var setWorkspace:
        @Sendable (AccountConfig, String, _ id: String, _ member: Bool) async throws -> RelayMachineWorkspaces
    var settings: @Sendable (AccountConfig, String) async throws -> RelayMachineSettings
    var updateSettings:
        @Sendable (AccountConfig, String, RelayMachineSettingsUpdate) async throws -> RelayMachineSettings
    var jobs: @Sendable (AccountConfig, String) async throws -> RelayJobList?
    /// The Relay jobs' tool caches on this Mac.
    var cacheUsage: @Sendable () -> RelayRepoCache.Usage
    /// Clears every Relay cache on this Mac (tool caches and Docker cache volumes).
    var clearCaches: @Sendable () async -> RelayRepoCache.ClearResult

    /// The account name the app signs in under, the same as `kinhin auth relay`'s default.
    static let accountName = "relay"

    /// The real service. The token closures default to the Keychain; tests pass in-memory ones.
    static func live(
        configURL: URL = Paths.config,
        loadToken: @escaping @Sendable (String) throws -> String? = {
            try KeychainTokenStore.load(forge: .kinhinRelay, name: $0)
        },
        saveToken: @escaping @Sendable (String, String) throws -> Void = {
            try KeychainTokenStore.save($1, forge: .kinhinRelay, name: $0)
        },
        deleteToken: @escaping @Sendable (String) -> Void = {
            KeychainTokenStore.delete(forge: .kinhinRelay, name: $0)
        },
        cache: RelayRepoCache = RelayRepoCache(),
        containerBinary: String = AppleContainerRuntime.resolvedBinaryPath
    ) -> RelayService {
        @Sendable func service(_ account: AccountConfig, _ token: String) throws -> RelayMachineService {
            try RelayMachineService(account: account, token: token)
        }
        return RelayService(
            accounts: { try AccountsConfigEditor.accounts(at: configURL).filter { $0.forge == .kinhinRelay } },
            token: { try loadToken($0.name) },
            probe: { await RelayOnboarding.isRelay($0) },
            signIn: { server, onCode in
                try await RelayDeviceSignIn(server: server).run(
                    machineName: RelayDeviceSignIn.defaultMachineName(), onCode: onCode)
            },
            save: { account, token in
                // The token first: an account without one would only fail at the next start.
                try saveToken(account.name, token)
                let existing = try AccountsConfigEditor.accounts(at: configURL)
                if existing.contains(where: { $0.name == account.name }) {
                    try AccountsConfigEditor.update(account, at: configURL)
                } else {
                    try AccountsConfigEditor.add(account, to: configURL)
                }
            },
            remove: { account in
                // An entry already gone from config.yaml (removed by the CLI or by hand) still drops its token.
                if try AccountsConfigEditor.accounts(at: configURL).contains(where: { $0.name == account.name }) {
                    try AccountsConfigEditor.remove(name: account.name, at: configURL)
                }
                deleteToken(account.name)
            },
            info: { try await service($0, $1).info() },
            workspaces: { try await service($0, $1).workspaces() },
            setWorkspace: { try await service($0, $1).setWorkspace($2, member: $3) },
            settings: { try await service($0, $1).settings() },
            updateSettings: { try await service($0, $1).updateSettings($2) },
            jobs: { try await service($0, $1).jobList() },
            cacheUsage: { cache.usage() },
            clearCaches: { await cache.clearAll(containerBinary: containerBinary) })
    }
}
