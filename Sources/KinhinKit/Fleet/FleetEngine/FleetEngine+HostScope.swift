import Foundation

// FleetEngine — host mode only for accounts that serve one repository. Config validation refuses the scopes it can read
// (`ConfigLoader.validateHostScopes`), but a GitLab path may be a project or a subgroup and only the server tells, so
// the attached forge has the last word: an account that covers many repositories gets no host runner. Its VM and
// container jobs, and the other accounts' host jobs, go on as before.
extension FleetEngine {
    /// Whether `account` may have no host runner. False for an account with no forge attached: nothing can register
    /// for it, and `requireHostScope` asks the forge again before anything does.
    func refusesHost(account: String?) -> Bool {
        account.flatMap { forges[$0] }?.coversManyRepositories ?? false
    }

    /// The last check before a runner is registered, whatever planned the instance.
    func requireHostScope(id: String, runtime: RuntimeID, forge: any Forge) throws {
        guard runtime == .host, forge.coversManyRepositories else { return }
        throw EngineError.registrationFailed(
            vm: id,
            stderr:
                "account '\(forge.account)' covers every repository in '\(forge.scope)': host mode needs an account "
                + "scoped to one repository")
    }

    /// Says once, in the log and the status, which accounts a host route leaves without host runners.
    func publishHostScopeRefusals() async {
        let refused = config.accounts.filter { refusesHost(account: $0.name) }
        recordHostScopes()
        guard routing.poolExists(.host), !refused.isEmpty else {
            await statusBox.modify { $0.setAlert("host-scope", nil) }
            return
        }
        let names = refused.map { "'\($0.name)' (\($0.scope))" }.joined(separator: ", ")
        let message =
            "no host runner for account \(names): it covers every repository in that scope, and any of them could run "
            + "unisolated on your Mac. Its kinhin-host jobs wait; give it a single-repository scope or remove the "
            + "runtime 'host' route"
        await statusBox.modify { status in
            guard status.alerts?.contains(where: { $0.source == "host-scope" && $0.message == message }) != true
            else { return }
            Log.warn("engine", message)
            status.setAlert("host-scope", message)
        }
    }

    /// Tells `kinhin doctor`, another process, what each attached account's scope turned out to be.
    private func recordHostScopes() {
        guard let oneJobDirectory else { return }
        for account in config.accounts {
            guard let forge = forges[account.name] else { continue }
            HostScopeRecord.record(account: account, coversMany: forge.coversManyRepositories, in: oneJobDirectory)
        }
    }
}

/// Remembers the accounts whose server said their scope covers many repositories, beside `OneJobEnforcement`'s markers
/// and in the same way. The scope is part of the name, so a marker says nothing about an edited account.
enum HostScopeRecord {
    /// A dot starts no account name, so this never meets another marker.
    private static func directory(in parent: URL) -> URL {
        parent.appendingPathComponent(".host-scope", isDirectory: true)
    }

    private static func key(_ account: AccountConfig) -> String {
        [account.name, account.instance ?? "", account.scope].joined(separator: " ")
    }

    static func record(account: AccountConfig, coversMany: Bool, in parent: URL) {
        OneJobEnforcement.record(account: key(account), enforced: !coversMany, in: directory(in: parent))
    }

    /// The accounts a host route leaves without host runners.
    static func refusedAccounts(config: KinhinConfig?, in parent: URL) -> [String] {
        guard let config, config.hostRoutesConfigured else { return [] }
        return config.accounts
            .filter { OneJobEnforcement.isUnenforced(account: key($0), in: directory(in: parent)) }.map(\.name)
    }
}
