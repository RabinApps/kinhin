import Foundation

/// Kinhin Relay: this Mac as a Relay machine. Opt-in: nothing about it runs
/// unless the config has a `forge: kinhin-relay` account (which
/// `kinhin auth relay` writes).
struct RelayDescriptor: ForgeDescriptor {
    let id: ForgeID = .kinhinRelay
    let displayName = "Kinhin Relay"
    /// The server is configurable (`instance`), and a local Relay in development may be plain http.
    let isSelfHosted = true
    let scopeHint = "the machine id `kinhin auth relay` saved"
    /// Relay jobs are GitHub Actions jobs: the same actions/runner.
    var agent: RunnerAgentSpec { .github }

    func isValidScope(_ scope: String) -> Bool { RelayCredentials.isValidMachineID(scope) }

    /// A machine serves every repository its workspaces route to it.
    func isSingleRepositoryScope(_ scope: String) -> Bool { false }

    func parseAccount(_ entry: ConfigLoader.AccountEntry) throws -> AccountConfig {
        try ConfigLoader.parseRelayAccount(entry)
    }

    func registrationScript(for guest: RegistrationGuest, _ request: RegistrationRequest) throws -> String {
        guard request.runnerCount == 1, let config = request.runnerTokens[request.name] else {
            throw EngineError.registrationFailed(vm: request.name, stderr: "no Kinhin Relay job was claimed for it")
        }
        let cache = Self.guestCacheDirectory(guest, run: request.route.relay?.cacheRun)
        switch guest {
        case .tartVM:
            return RunnerBootstrap.relayRunnerScript(
                encodedJitConfig: config, name: request.name, agentDirectory: "~/actions-runner", template: nil,
                allowRoot: false, cacheDirectory: cache)
        case .linuxContainer:
            return RunnerBootstrap.relayRunnerScript(
                encodedJitConfig: config, name: request.name, agentDirectory: "/opt/actions-runner", template: nil,
                allowRoot: true, cacheDirectory: cache)
        case .host(let host):
            return host.relayRegistrationScript(request, jitConfig: config)
        }
    }

    /// Where a run's cache directory (`RelayRepoCache`) appears to the runner: the share in a Tart VM, the bind mount
    /// in a container, the directory itself on the host.
    static func guestCacheDirectory(_ guest: RegistrationGuest, run: URL?) -> String? {
        guard let run else { return nil }
        switch guest {
        case .tartVM: return RelayCacheMount.macOSGuestPath
        case .linuxContainer: return RelayCacheMount.linuxGuestPath
        case .host: return run.path
        }
    }

    func makeForge(_ build: ForgeBuild) async throws -> any Forge {
        let account = build.account
        let credentials = try Self.credentials(account: account, token: build.token)
        let listener = build.relayListener(credentials)
        return try await RelayForge.make(
            account: account.name, credentials: credentials, listener: listener, verify: build.verify)
    }

    func makeAdmin(account: AccountConfig, token: String) -> any ForgeAdmin {
        ClosureForgeAdmin(
            check: { await TokenHealthCheck.kinhinRelay(token: token, account: account) },
            scopes: { [] })
    }

    /// The account's server, machine id and token, validated.
    static func credentials(account: AccountConfig, token: String) throws -> RelayCredentials {
        guard RelayCredentials.isValidMachineID(account.scope) else { throw RelayError.badMachineID(account.scope) }
        let server = try RelayCredentials.server(
            from: account.instance, allowInsecureHTTP: account.allowInsecureHTTP ?? false)
        return RelayCredentials(server: server, machineID: account.scope, token: token)
    }
}
