import Foundation

// ConfigTransfer — what an imported config changes about whom this Mac trusts: the servers that get its tokens and
// hand it jobs, and how far those jobs are kept from it.
extension ConfigTransfer {
    /// The settings of `config` that send tokens somewhere or loosen isolation, as `key = value` lines.
    static func trustSettings(_ config: KinhinConfig) -> [String] {
        var found: [String] = []
        func addIsolation(_ key: String, _ mode: IsolationMode?) {
            if let mode, mode != .strict { found.append("\(key) = \(mode.rawValue)") }
        }
        for account in config.accounts {
            let key = "accounts.\(account.name)"
            if let instance = account.instance { found.append("\(key).instance = \(instance)") }
            if account.allowInsecureHTTP == true { found.append("\(key).allow_insecure_http = true") }
            addIsolation("\(key).isolation", account.isolation)
        }
        addIsolation("isolation", config.isolation)
        if config.runnerUserSudo == true { found.append("runner_user_sudo = true") }
        for project in config.projects {
            addIsolation("projects.\(project.pattern).isolation", project.isolation)
            if project.shareCache == true { found.append("projects.\(project.pattern).share_cache = true") }
        }
        for route in config.runtimes?.routes ?? [] {
            let key = "runtimes.routes.\(route.pattern)"
            if route.runtime == .host {
                found.append("\(key) = host, consent: true (its jobs run unisolated on this Mac, as you)")
            }
            addIsolation("\(key).isolation", route.isolation)
        }
        for task in config.tasks where task.isolation != .strict {
            found.append("tasks.\(task.name).isolation = \(task.isolation.rawValue)")
        }
        return found
    }

    /// Warnings for the accounts whose token on this Mac would go to a server the current config does not name for
    /// them. Tokens are found by forge and account name alone, so a config that reuses a name with another `instance`
    /// is handed the token. `mayHaveToken` holds the accounts with a token here, or whose token could not be checked.
    static func redirectedTokens(
        _ incoming: KinhinConfig, current: KinhinConfig?, mayHaveToken: Set<String>
    ) -> [String] {
        incoming.accounts.compactMap { account in
            let server = server(of: account)
            let before = current?.accounts.first { $0.name == account.name && $0.forge == account.forge }
            if let before {
                let old = Self.server(of: before)
                guard old != server else { return nil }
                return
                    "account \(account.name) changes server from \(old) to \(server): its token on this \(HostPlatform.noun) would "
                    + "be sent to \(server)"
            }
            // No entry to compare with, and the token outlived it: only a server someone chose is worth a word.
            guard mayHaveToken.contains(account.name), account.instance != nil else { return nil }
            return
                "account \(account.name): the token this \(HostPlatform.noun) already stores under that name would be sent to "
                + server
        }
    }

    /// The server `account` talks to, spelled one way: the forge's own when the config names none, lowercase scheme and
    /// host, no default port, no trailing slash.
    private static func server(of account: AccountConfig) -> String {
        guard let instance = account.instance else {
            switch account.forge {
            case .github: return "https://github.com"
            case .gitlab: return GitLabCredentials.defaultInstance
            case .kinhinRelay: return RelayCredentials.defaultServer
            case .gitea, .forgejo, .buildkite, .azuredevops, .bitbucket: return account.forge.displayName
            }
        }
        guard var parts = URLComponents(string: instance) else { return instance }
        parts.scheme = parts.scheme?.lowercased()
        parts.host = parts.host?.lowercased()
        if (parts.scheme == "https" && parts.port == 443) || (parts.scheme == "http" && parts.port == 80) {
            parts.port = nil
        }
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        return parts.string ?? instance
    }
}
