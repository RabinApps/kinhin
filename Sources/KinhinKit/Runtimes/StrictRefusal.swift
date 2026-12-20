import Foundation

/// Why `isolation: strict` starts no runner from some part of the config: a container would have more access than
/// `strict` allows, or a forge cannot stop a credential the job reads from taking another job. The runtimes throw it
/// before anything starts, the scale plan leaves those pools and accounts out, and the doctor names each entry.
struct StrictRefusal: LocalizedError, Equatable, Sendable {
    /// What is wrong, one phrase per problem.
    let reasons: [String]
    /// What the user can do about it.
    var remedy = "Remove it, or set isolation: shared for the repositories that need it"

    var errorDescription: String? {
        "isolation: strict refuses this: \(reasons.joined(separator: "; ")). \(remedy) (docs/isolation.md)"
    }

    /// A refused forge: a per-repository setting only loosens an account that serves that one repository.
    private static func refusedForge(_ reason: String, remedy: String = "Set") -> StrictRefusal {
        StrictRefusal(
            reasons: [reason],
            remedy: "\(remedy) isolation: shared to use it (at the top level for an account with many repositories)")
    }

    /// An Apple container pool with Docker inside, or with run flags that widen what the container reaches.
    static func containerPool(docker: Bool, flags: [String]) -> StrictRefusal? {
        var reasons: [String] = []
        if docker { reasons.append("Docker inside the container keeps every Linux capability (docker: true)") }
        let widening = wideningFlags(in: flags)
        if !widening.isEmpty { reasons.append("flags: \(widening.joined(separator: ", ")) widens its access") }
        return reasons.isEmpty ? nil : StrictRefusal(reasons: reasons)
    }

    /// A forge with no credential that is good for one job only: a job that reads its runner's can take another.
    /// GitHub, GitLab and Buildkite have one. Azure DevOps holds the job until its agent is closed instead. Gitea and Forgejo do on current servers (see `OneJobEnforcement`).
    static func forge(_ forge: ForgeID) -> StrictRefusal? {
        switch forge {
        case .bitbucket:
            return refusedForge(
                "a Bitbucket runner's OAuth secret is visible to its job, and the runner takes further steps")
        case .github, .gitlab, .gitea, .forgejo, .buildkite, .azuredevops:
            return nil
        }
    }

    /// A forge the guests of `strict` cannot reach: their network is the public internet only.
    static func privateForge(instance: String?) -> StrictRefusal? {
        guard let instance, let host = URL(string: instance)?.host, ForgeHTTP.isPrivateNetwork(host: host) else {
            return nil
        }
        return refusedForge(
            "\(host) is on this machine or a private network, which a strict runner cannot reach, so it could never "
                + "register")
    }

    /// A Gitea or Forgejo server too old to register an ephemeral runner (`Forge.runnersLimitedToOneJob`).
    static var oneJobServer: StrictRefusal {
        refusedForge(
            "this server cannot limit a runner to one job (needs Gitea 1.24+ or Forgejo 15+), so a credential its job "
                + "can read takes other jobs, also after the instance is deleted",
            remedy: "Upgrade the server (Forgejo 11 LTS can go straight to 15 LTS), or set")
    }

    /// The Docker runtime: on macOS its containers share one VM kernel. A Linux host keeps it.
    static func docker(isMacOSHost: Bool) -> StrictRefusal? {
        isMacOSHost
            ? StrictRefusal(reasons: ["the Docker runtime on macOS puts every runner in one shared VM"]) : nil
    }

    private static let wideningLong: Set<String> = [
        "--ssh", "--publish-socket", "--publish", "--cap-add", "--kernel", "--network", "--virtualization",
        "--volume", "--mount", "--init-image", "--kernel-arg", "--env-file", "--masked-path", "--read-only-path",
        "--runtime",
    ]
    /// Allowed with any value but the ones `isNarrowing` rejects: they can also tighten a container.
    private static let narrowingLong: Set<String> = ["--mount", "--masked-path", "--read-only-path"]

    /// `--mount type=tmpfs,…` mounts nothing from the host, and a path flag only lifts protections with `NONE`.
    private static func isNarrowing(_ name: String, value: String) -> Bool {
        name == "--mount" ? value.split(separator: ",").contains("type=tmpfs") : value != "NONE"
    }
    private static let wideningShort: Set<Character> = ["p", "v", "k"]
    /// Short flags of `container run` that take no value, so another flag may follow in the same argument (`-itv`).
    private static let booleanShort: Set<Character> = ["i", "t", "d"]

    /// The options among `flags` that open a way to the Mac, the network or the kernel, as spelled there, each once.
    static func wideningFlags(in flags: [String]) -> [String] {
        var found: [String] = []
        func add(_ spelling: String) {
            if !found.contains(spelling) { found.append(spelling) }
        }
        for (index, flag) in flags.enumerated() {
            if flag.hasPrefix("--") {
                let parts = flag.split(separator: "=", maxSplits: 1).map(String.init)
                guard let name = parts.first, wideningLong.contains(name) else { continue }
                if narrowingLong.contains(name) {
                    let value =
                        parts.count > 1 ? parts[1] : flags.indices.contains(index + 1) ? flags[index + 1] : ""
                    if isNarrowing(name, value: value) { continue }
                }
                add(name)
            } else if flag.hasPrefix("-") {
                for letter in flag.dropFirst() {
                    if wideningShort.contains(letter) { add("-\(letter)") }
                    if !booleanShort.contains(letter) { break }
                }
            }
        }
        return found
    }
}

// MARK: - Config

extension KinhinConfig {
    /// One config entry `isolation: strict` refuses.
    struct StrictRefusedEntry: Equatable, Sendable {
        /// `accounts.<name>`, `docker`, `container` or `container.pools.<name>`.
        let key: String
        let refusal: StrictRefusal
    }

    /// Why `account` gets no runner at all: its forge is refused and its instances would be `strict`. nil `account`
    /// (a warm instance) is refused only when every account is.
    func strictForgeRefusal(account: String?) -> StrictRefusal? {
        guard let account else {
            let all = accounts.map { strictForgeRefusal(account: $0.name) }
            return all.contains(nil) ? nil : all.first.flatMap { $0 }
        }
        guard let entry = accounts.first(where: { $0.name == account }),
            let refusal = StrictRefusal.forge(entry.forge)
                ?? (hasHostRoute(scope: entry.scope) ? nil : StrictRefusal.privateForge(instance: entry.instance)),
            FleetEngine.requiredMode(config: self, account: account) == .strict
        else { return nil }
        return refusal
    }

    /// Whether `strict` starts no runner for `account` at all, as the config alone tells.
    public func strictRefuses(account: String) -> Bool { strictForgeRefusal(account: account) != nil }

    /// Whether jobs of `scope` (a repository or an organization) may be routed to this Mac, which reaches a private
    /// forge as its guests cannot.
    private func hasHostRoute(scope: String) -> Bool {
        let scope = scope.lowercased()
        return runtimes?.routes.contains { route in
            let pattern = route.pattern.lowercased()
            return route.runtime == .host
                && (pattern == scope || pattern.hasPrefix("\(scope)/") || pattern.hasPrefix("\(scope)@"))
        } ?? false
    }

    /// The accounts, and the enabled Docker and Apple container entries, `strict` instances cannot start from; empty
    /// when no account's instances are `strict`.
    func strictRefusedEntries(isMacOSHost: Bool) -> [StrictRefusedEntry] {
        guard runnerIsolationModes.contains(.strict) else { return [] }
        var entries: [StrictRefusedEntry] = accounts.compactMap { account in
            strictForgeRefusal(account: account.name).map { .init(key: "accounts.\(account.name)", refusal: $0) }
        }
        for pool in activeContainer?.enabledPools ?? [] {
            guard let refusal = StrictRefusal.containerPool(docker: pool.docker, flags: pool.flags) else { continue }
            entries.append(.init(key: pool.isNamed ? "container.pools.\(pool.name)" : "container", refusal: refusal))
        }
        if activeDocker != nil, let refusal = StrictRefusal.docker(isMacOSHost: isMacOSHost) {
            entries.append(.init(key: "docker", refusal: refusal))
        }
        return entries
    }
}
