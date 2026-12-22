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

    /// A forge the guests of `strict` cannot reach: their network is the public internet only.
    static func privateForge(instance: String?) -> StrictRefusal? {
        guard let instance, let host = URL(string: instance)?.host, ForgeHTTP.isPrivateNetwork(host: host) else {
            return nil
        }
        return refusedForge(
            "\(host) is on this machine or a private network, which a strict runner cannot reach, so it could never "
                + "register")
    }

    /// Why the server may let a runner take more than one job: it said so, or kinhin could not read its release.
    private static func oneJobReason(releaseUnread: Bool) -> String {
        releaseUnread
            ? "kinhin could not read this server's release (GET /api/v1/version), so it cannot tell whether the server "
                + "limits a runner to one job (needs Gitea 1.24+ or Forgejo 15+)"
            : "this server cannot limit a runner to one job (needs Gitea 1.24+ or Forgejo 15+)"
    }

    /// A Gitea or Forgejo server too old to register an ephemeral runner (`Forge.runnersLimitedToOneJob`), or one whose
    /// release kinhin could not read, in a fleet with no `strict` container, the only place kinhin hides the runner's
    /// credential from its job.
    static func oneJobServer(releaseUnread: Bool = false) -> StrictRefusal {
        refusedForge(
            "\(oneJobReason(releaseUnread: releaseUnread)), and this fleet has no strict container (an Apple container "
                + "pool, or Docker on a Linux host) to hide the runner's credential from its job in, so a job could "
                + "read it and take other jobs, also after the instance is deleted",
            remedy:
                "Add an Apple container pool (or Docker on a Linux host), upgrade the server (Forgejo 11 LTS can go "
                + "straight to 15 LTS), or set")
    }

    /// Such a server's `strict` jobs on a VM or the host, where the job can read the runner's credential. Its
    /// containers still serve it.
    static func oneJobServerInVM(on runtime: RuntimeID, releaseUnread: Bool = false) -> StrictRefusal {
        let reader =
            runtime == .host
            ? "a job on the host runs as its runner's user and can read it"
            : "a job in a VM can be root and read it"
        return StrictRefusal(
            reasons: [
                "\(oneJobReason(releaseUnread: releaseUnread)); kinhin hides the runner's credential from its job "
                    + "only in a strict container, and " + reader
            ],
            remedy: "Route its jobs to an Apple container (or Docker on a Linux host), upgrade the server (Forgejo 11 "
                + "LTS can go straight to 15 LTS), or set isolation: shared to use this one (at the top level for an "
                + "account with many repositories)")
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
        /// `accounts.<name>`, `docker`, `container` or `container.pools.<name>`, or `accounts.<name> on <runtime>`.
        let key: String
        let refusal: StrictRefusal
        /// The account runs elsewhere (`strictOutsideRefusedEntries`): worth saying, but nothing is wrong.
        var isPartial = false
    }

    /// Why `account` gets no runner at all: `strict` cannot serve it, and its instances would be `strict`. nil `account`
    /// (a warm instance) is refused only when every account is.
    func strictForgeRefusal(account: String?, isMacOSHost: Bool = HostOS.current == .macOS) -> StrictRefusal? {
        guard let account else {
            let all = accounts.map { strictForgeRefusal(account: $0.name, isMacOSHost: isMacOSHost) }
            return all.contains(nil) ? nil : all.first.flatMap { $0 }
        }
        if needsOutsideRunner(account: account) {
            return outsideRunnerRefusal(account: account, isMacOSHost: isMacOSHost)
        }
        guard let entry = accounts.first(where: { $0.name == account }),
            !hasHostRoute(scope: entry.scope),
            let refusal = StrictRefusal.privateForge(instance: entry.instance),
            FleetEngine.requiredMode(config: self, account: account) == .strict
        else { return nil }
        return refusal
    }

    /// Whether `strict` starts no runner for `account` at all, as the config alone tells.
    public func strictRefuses(account: String) -> Bool { strictForgeRefusal(account: account) != nil }

    /// Whether jobs of `scope` (a repository or an organization) may be routed to this Mac, which reaches a private
    /// forge as its guests cannot.
    func hasHostRoute(scope: String) -> Bool {
        let scope = scope.lowercased()
        return runtimes?.routes.contains { route in
            let pattern = route.pattern.lowercased()
            return route.runtime == .host
                && (pattern == scope || pattern.hasPrefix("\(scope)/") || pattern.hasPrefix("\(scope)@"))
        } ?? false
    }

    /// The accounts, and the enabled Docker and Apple container entries, `strict` instances cannot start from; empty
    /// when no account's instances are `strict`. `oneJobUnenforced`: the accounts whose server cannot limit a runner
    /// to one job, which only the forge tells (`strictOneJobRefusedEntries`).
    func strictRefusedEntries(isMacOSHost: Bool, oneJobUnenforced: Set<String> = []) -> [StrictRefusedEntry] {
        guard runnerIsolationModes.contains(.strict) else { return [] }
        var entries: [StrictRefusedEntry] = accounts.compactMap { account in
            strictForgeRefusal(account: account.name, isMacOSHost: isMacOSHost).map {
                .init(key: "accounts.\(account.name)", refusal: $0)
            }
        }
        for pool in activeContainer?.enabledPools ?? [] {
            guard let refusal = StrictRefusal.containerPool(docker: pool.docker, flags: pool.flags) else { continue }
            entries.append(.init(key: pool.isNamed ? "container.pools.\(pool.name)" : "container", refusal: refusal))
        }
        if activeDocker != nil, let refusal = StrictRefusal.docker(isMacOSHost: isMacOSHost) {
            entries.append(.init(key: "docker", refusal: refusal))
        }
        let dockerRefused = entries.contains { $0.key == "docker" }
        let oneJob = strictOneJobRefusedEntries(oneJobUnenforced, isMacOSHost: isMacOSHost)
        return entries + oneJob.filter { !$0.isPartial }
            + strictOutsideRefusedEntries(dockerRefused: dockerRefused, isMacOSHost: isMacOSHost)
            + oneJob.filter(\.isPartial)
    }

    /// Whether some `strict` container takes jobs: an enabled Apple container pool `strict` allows, or Docker on a
    /// Linux host. Only there does kinhin hide a runner's credential from its job.
    func hasStrictContainer(isMacOSHost: Bool) -> Bool {
        if activeDocker != nil, StrictRefusal.docker(isMacOSHost: isMacOSHost) == nil { return true }
        return (activeContainer?.enabledPools ?? []).contains {
            StrictRefusal.containerPool(docker: $0.docker, flags: $0.flags) == nil
        }
    }

    /// The `strict` accounts among `unenforced`, whose server cannot limit a runner to one job: refused outright without
    /// a `strict` container, otherwise on the VMs and the host only (partial entries, like Bitbucket's).
    func strictOneJobRefusedEntries(_ unenforced: Set<String>, isMacOSHost: Bool) -> [StrictRefusedEntry] {
        guard !unenforced.isEmpty else { return [] }
        let containers = hasStrictContainer(isMacOSHost: isMacOSHost)
        let tart = tartEnabled && RuntimeConfigModel(config: self).pools[.tart] != nil
        return accounts.filter {
            unenforced.contains($0.name) && strictForgeRefusal(account: $0.name, isMacOSHost: isMacOSHost) == nil
                && FleetEngine.requiredMode(config: self, account: $0.name) == .strict
        }.flatMap { account -> [StrictRefusedEntry] in
            guard containers else { return [.init(key: "accounts.\(account.name)", refusal: .oneJobServer())] }
            var entries: [StrictRefusedEntry] = []
            if tart {
                entries.append(
                    .init(
                        key: "accounts.\(account.name) on tart", refusal: .oneJobServerInVM(on: .tart), isPartial: true)
                )
            }
            if hasHostRoute(scope: account.scope) {
                entries.append(
                    .init(
                        key: "accounts.\(account.name) on host", refusal: .oneJobServerInVM(on: .host), isPartial: true)
                )
            }
            return entries
        }
    }
}
