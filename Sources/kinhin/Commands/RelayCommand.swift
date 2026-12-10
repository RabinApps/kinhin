import Foundation
import KinhinKit

/// Kinhin Relay (opt-in): `kinhin auth relay` signs this Mac in as a Relay
/// machine and adds the account; `kinhin relay …` reads and changes the
/// machine's settings on the server. Nothing here runs unless asked.
enum RelayCommand {
    static let defaultAccount = "relay"
    static let usage =
        "usage: kinhin relay workspaces [add|remove NAME] | share [only-me|anyone] | settings [KEY VALUE] | "
        + "jobs [ID] [--json] | cache [clear] | feedback MESSAGE [--account NAME]"

    // MARK: - auth relay

    /// `kinhin auth relay [--server URL] [--account NAME] [--no-browser]`: the
    /// device-code sign-in, then the machine claim; writes the account to the
    /// config and its machine token to the Keychain.
    static func signIn(_ args: [String], environment: AuthEnvironment) async throws {
        let name = flag("--account", in: args) ?? defaultAccount
        guard AccountConfig.isValidName(name) else {
            try environment.fail("'\(name)' is not a valid account name (lowercase letters, digits, - and _)")
        }
        // A missing or unreadable config has no accounts to clash with; adding the account reports a real problem.
        let existing = (try? AccountsConfigEditor.accounts(at: environment.configURL)) ?? []
        if let clash = existing.first(where: { $0.name == name }), clash.forge != .kinhinRelay {
            try environment.fail("account '\(name)' is a \(clash.forge.displayName) account; pick another --account")
        }
        let signIn: RelayDeviceSignIn
        do {
            signIn = try RelayDeviceSignIn(server: flag("--server", in: args))
        } catch {
            try environment.fail(error.localizedDescription)
        }
        let openBrowser = !args.contains("--no-browser")
        let signedIn: RelayDeviceSignIn.SignedIn
        do {
            signedIn = try await signIn.run(machineName: RelayDeviceSignIn.defaultMachineName()) { code in
                print("To sign this Mac in to Kinhin Relay, approve code \(code.userCode) at:")
                print("  \(code.verificationURL.absoluteString)")
                if openBrowser { open(code.verificationURL) }
                print("Waiting for approval… (Ctrl-C to cancel)")
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try environment.fail(error.localizedDescription)
        }
        let account = AccountConfig(
            name: name, forge: .kinhinRelay, scope: signedIn.machineID,
            instance: signedIn.server == RelayCredentials.defaultServer ? nil : signedIn.server)
        do {
            // The token first: an account without one would only fail at the next start.
            try environment.saveAccount(signedIn.token, .kinhinRelay, name)
            if existing.contains(where: { $0.name == name }) {
                try AccountsConfigEditor.update(account, at: environment.configURL)
            } else {
                try AccountsConfigEditor.add(account, to: environment.configURL)
            }
        } catch {
            try environment.fail(error.localizedDescription)
        }
        environment.notifyDaemonAccount(name, signedIn.token)
        print("Signed in as \(signedIn.machineName) (account '\(name)', machine \(signedIn.machineID)).")
        if signedIn.workspaces.isEmpty {
            print("It takes jobs from no workspace yet: kinhin relay workspaces add WORKSPACE")
        } else {
            print("It takes jobs from \(signedIn.workspaces.formatted(.list(type: .and))).")
        }
        print("Start the fleet to go online: kinhin start")
    }

    /// `kinhin start --relay URL` (or `KINHIN_RELAY_URL`): signs this Mac in to that Relay first, unless an account
    /// for it already holds a token, so one command connects to a Relay and starts the fleet.
    static func ensureSignedIn(server: String, environment: AuthEnvironment) async throws {
        let origin: String
        do {
            origin = try RelayDeviceSignIn.origin(of: server)
        } catch {
            try environment.fail(error.localizedDescription)
        }
        // A missing or unreadable config has no account for this Relay; signing in reports a real problem.
        let accounts = (try? AccountsConfigEditor.accounts(at: environment.configURL)) ?? []
        let existing = accounts.first {
            // An account whose server isn't a valid Relay address can't be this one.
            $0.forge == .kinhinRelay && (try? RelayDeviceSignIn.origin(of: $0.instance)) == origin
        }
        // A token that can't be read is the same as none: signing in again stores a fresh one.
        if let existing, (try? environment.loadAccount(.kinhinRelay, existing.name)) != nil { return }
        let name = existing?.name ?? accountName(for: origin, taken: Set(accounts.map(\.name)))
        try await signIn(["--server", origin, "--account", name], environment: environment)
    }

    /// `relay` when it's free, else `relay-<host>` (`relay-localhost`), so a local Relay never replaces the hosted one.
    static func accountName(for origin: String, taken: Set<String>) -> String {
        guard taken.contains(defaultAccount) else { return defaultAccount }
        let host = (URL(string: origin)?.host ?? "local").lowercased()
            .map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        return "\(defaultAccount)-\(host)"
    }

    private static func open(_ url: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = [url.absoluteString]
        // Best effort: when no browser opens, the link is on screen.
        try? process.run()
    }

    // MARK: - relay …

    static func run(_ args: [String], subcommand: String?) async throws {
        // The caches are on this Mac: no account or network needed.
        if subcommand == "cache" {
            await cache(args)
            return
        }
        let service = try machineService(args)
        do {
            switch subcommand {
            case "workspaces": try await workspaces(args, service: service)
            case "share": try await share(args, service: service)
            case "settings": try await settings(args, service: service)
            case "jobs": try await jobs(args, service: service)
            case "feedback": try await feedback(args, service: service)
            default: fail(usage, exit: .usage)
            }
        } catch let error as RelayError {
            fail(error.localizedDescription, exit: error == .revoked ? .auth : .runtime)
        }
    }

    /// The Relay account `--account` names, or the only one.
    static func machineService(_ args: [String], config: KinhinConfig = loadConfigLeniently()) throws
        -> RelayMachineService
    {
        let relays = config.accounts.filter { $0.forge == .kinhinRelay }
        let account: AccountConfig
        if let name = flag("--account", in: args) {
            guard let named = relays.first(where: { $0.name == name }) else {
                fail("no Kinhin Relay account named '\(name)' in the config", exit: .config)
            }
            account = named
        } else {
            guard let only = relays.first else {
                fail("no Kinhin Relay account in the config: sign this Mac in with kinhin auth relay", exit: .config)
            }
            guard relays.count == 1 else {
                fail("several Kinhin Relay accounts: pick one with --account NAME", exit: .usage)
            }
            account = only
        }
        guard let token = try KeychainTokenStore.load(forge: .kinhinRelay, name: account.name) else {
            fail(
                "account '\(account.name)' has no machine token: kinhin auth relay --account \(account.name)",
                exit: .auth)
        }
        do {
            return try RelayMachineService(account: account, token: token)
        } catch {
            fail(error.localizedDescription, exit: .config)
        }
    }

    private static func positional(_ args: [String], after subcommand: String) -> [String] {
        let valueFlags: Set<String> = [
            "--account", "--repo", "--workflow", "--result", "--limit", "--before", "--since", "--category",
        ]
        var out: [String] = []
        var skip = false
        for arg in args.drop(while: { $0 != subcommand }).dropFirst() {
            if skip {
                skip = false
                continue
            }
            if valueFlags.contains(arg) {
                skip = true
            } else if !arg.hasPrefix("--") {
                out.append(arg)
            }
        }
        return out
    }

    private static func workspaces(_ args: [String], service: RelayMachineService) async throws {
        let words = positional(args, after: "workspaces")
        var state = try await service.workspaces()
        if let action = words.first {
            guard ["add", "remove"].contains(action), words.count == 2 else { fail(usage, exit: .usage) }
            let query = words[1].lowercased()
            let pool = action == "add" ? state.others : state.workspaces
            guard
                let target = pool.first(where: {
                    $0.id == words[1] || $0.name.lowercased() == query || $0.slug?.lowercased() == query
                })
            else {
                fail("no workspace '\(words[1])' to \(action)", exit: .usage)
            }
            state = try await service.setWorkspace(target.id, member: action == "add")
        }
        if args.contains("--json") {
            _ = try emitJSON(state)
            return
        }
        let names = state.workspaces.map(\.name)
        print(
            "\(state.machine.name) takes jobs from \(names.isEmpty ? "no workspace" : names.formatted(.list(type: .and)))."
        )
        if !state.others.isEmpty {
            print("It could also take jobs from: \(state.others.map(\.name).formatted(.list(type: .and)))")
        }
    }

    private static func share(_ args: [String], service: RelayMachineService) async throws {
        guard let choice = positional(args, after: "share").first else {
            let state = try await service.workspaces()
            let current = RelaySharing(rawValue: state.machine.sharing)?.choice ?? state.machine.sharing
            print("\(state.machine.name) is shared with: \(current)")
            return
        }
        guard let sharing = RelaySharing(choice: choice) else {
            fail("use kinhin relay share only-me or kinhin relay share anyone", exit: .usage)
        }
        let now = try await service.setSharing(sharing)
        print(now == .onlyMe ? "Now runs only jobs you started." : "Now runs any job in its workspaces.")
    }

    private static func settings(_ args: [String], service: RelayMachineService) async throws {
        let words = positional(args, after: "settings")
        let settings: RelayMachineSettings
        switch words.count {
        case 0:
            settings = try await service.settings()
        case 2:
            var update = RelayMachineSettingsUpdate()
            guard update.set(words[0], words[1]) else {
                fail(
                    "'\(words[1])' isn't a value for '\(words[0])' (keys: \(RelayMachineSettingsUpdate.keys.joined(separator: ", ")))",
                    exit: .usage)
            }
            settings = try await service.updateSettings(update)
        default:
            fail(usage, exit: .usage)
        }
        if args.contains("--json") {
            _ = try emitJSON(settings)
            return
        }
        let rows: [(String, String)] = [
            ("sharing", settings.sharing.choice),
            ("workspaces", settings.workspaces.isEmpty ? "none" : settings.workspaces.joined(separator: ", ")),
            ("cache-gb", "\(settings.cacheGb)"), ("cache-total-gb", "\(settings.cacheTotalGb)"),
            ("cache-days", "\(settings.cacheDays)"), ("docker-cache-gb", "\(settings.dockerCacheGb)"),
            ("local-network", settings.localNetwork ? "on" : "off"),
        ]
        for (key, value) in rows { print(key.padding(toLength: 16, withPad: " ", startingAt: 0) + value) }
    }

    private static func jobs(_ args: [String], service: RelayMachineService) async throws {
        func int(_ name: String) -> Int? { flag(name, in: args).flatMap(Int.init) }
        if let id = positional(args, after: "jobs").first.flatMap(Int.init) {
            guard let data = try await service.job(id: id) else {
                fail("job \(id) didn't run on this machine, or it's older than a week", exit: .general)
            }
            print(String(decoding: data, as: UTF8.self))
            return
        }
        let query = RelayJobsQuery(
            limit: int("--limit"), before: int("--before"), since: int("--since"), repo: flag("--repo", in: args),
            workflow: flag("--workflow", in: args), result: flag("--result", in: args))
        let data = try await service.jobs(query)
        if args.contains("--json") {
            print(String(decoding: data, as: UTF8.self))
            return
        }
        print(RelayJobsText.render(data))
    }

    /// `kinhin relay cache [clear]`: the Relay jobs' caches on this Mac, or clears them.
    static func cache(
        _ args: [String], cache: RelayRepoCache = RelayRepoCache(),
        clear: (RelayRepoCache) async -> RelayRepoCache.ClearResult = {
            await $0.clearAll()
        }
    ) async {
        let size = { (bytes: Int64) in ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
        if positional(args, after: "cache").first == "clear" {
            let result = await clear(cache)
            print(
                "Cleared \(size(result.toolCacheBytes)) of tool caches and \(result.dockerVolumes) Docker cache volume(s). "
                    + "Jobs running now keep theirs.")
            return
        }
        let usage = cache.usage()
        print("Tool caches: \(usage.repos) repo(s), \(size(usage.bytes)) in \(cache.root.path)")
        print("Limits come from the relay: kinhin relay settings. Clear them: kinhin relay cache clear")
    }

    private static func feedback(_ args: [String], service: RelayMachineService) async throws {
        let message = positional(args, after: "feedback").joined(separator: " ")
        guard !message.trimmingCharacters(in: .whitespaces).isEmpty else {
            fail("say what to send: kinhin relay feedback \"…\"", exit: .usage)
        }
        try await service.sendFeedback(message, category: flag("--category", in: args) ?? "other")
        print("Sent. Thanks for telling us.")
    }
}

/// The human rendering of `relay jobs`: one line per job, newest first.
enum RelayJobsText {
    static func render(_ data: Data) -> String {
        // Unreadable JSON is printed as is (below) rather than dropped.
        guard let page = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            // Unreadable JSON is shown as is rather than dropped.
            return String(decoding: data, as: UTF8.self)
        }
        var lines: [String] = []
        for job in page["active"] as? [[String: Any]] ?? [] {
            let what = job["startedAt"] == nil ? "waiting" : "running"
            lines.append(
                "▸ \(job["id"].map { "\($0)" } ?? "?")  \(title(job))  \(what)  \(job["repo"] as? String ?? "")")
        }
        let jobs = page["jobs"] as? [[String: Any]] ?? []
        for job in jobs {
            let mark: String
            switch job["conclusion"] as? String {
            case "success": mark = "✓"
            case "failure": mark = "✗"
            case "cancelled": mark = "⊘"
            default: mark = "·"
            }
            lines.append("\(mark) \(job["id"].map { "\($0)" } ?? "?")  \(title(job))  \(job["repo"] as? String ?? "")")
        }
        if lines.isEmpty { return "No jobs from this machine in the last week." }
        if let next = page["next"] as? Int { lines.append("\nOlder jobs: kinhin relay jobs --before \(next)") }
        lines.append("Steps for one job: kinhin relay jobs ID")
        return lines.joined(separator: "\n")
    }

    private static func title(_ job: [String: Any]) -> String {
        let name = job["name"] as? String ?? "job"
        return (job["workflow"] as? String).map { "\($0) › \(name)" } ?? name
    }
}
