import Foundation
import KinhinKit

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// `kinhin sandbox install|uninstall|status`: the separate macOS user `isolation: strict` tasks with
/// `runtime: sandboxed` run as. `install` and `uninstall` are run once with sudo; they read no config, write no log
/// and run no program the caller can write (`install` copies some, see `SandboxToolProvisioner`).
enum SandboxCommand {
    static let usage =
        "usage: kinhin sandbox install|setup|uninstall|status|allow-own-user|refuse-own-user (see kinhin sandbox --help)"

    static func run(_ rest: [String], subcommand: String?) async throws {
        switch subcommand {
        case "install", "setup": try install(rest)
        case "uninstall": try uninstall(rest)
        case "status": try await status(rest)
        case "allow-own-user": try setOwnUser(allowed: true)
        case "refuse-own-user": try setOwnUser(allowed: false)
        default: fail(usage, exit: .usage)
        }
    }

    /// Who the command is for and what it is allowed to do; tests replace it.
    struct Host {
        var system: any SandboxUserSystem = LiveSandboxUserSystem()
        var effectiveUID: UInt32 = geteuid()
        var environment: [String: String] = ProcessInfo.processInfo.environment
        var current = SandboxInstallOwner(name: NSUserName(), uid: getuid())
        var lookup: (String) -> UInt32? = { name in getpwnam(name).map { $0.pointee.pw_uid } }
        /// What the sandbox users would not be able to run.
        var toolProblems: () -> [String] = { SandboxUserStatus.toolProblems() }
        /// Copies Node, ripgrep and `srt` to where the sandbox users can run them, for this user.
        var tools: (UInt32) -> SandboxToolProvisioner = { SandboxToolProvisioner(installer: $0) }
        var say: (String) -> Void = { print($0) }
    }

    static func install(_ rest: [String], host: Host = Host()) throws {
        var count: Int?
        if let raw = flag("--users", in: rest) {
            guard let number = Int(raw) else { fail("--users takes a number, got '\(raw)'", exit: .usage) }
            count = number
        }
        try requireMac()
        let owner = try SandboxInstallOwner.resolve(
            effectiveUID: host.effectiveUID, environment: host.environment, current: host.current,
            lookup: host.lookup)
        let installer = SandboxUserInstaller(system: host.system)
        let plan = try installer.installPlan(owner: owner, users: count)
        let dryRun = hasFlag("--dry-run", in: rest)
        if plan.update, !dryRun {
            host.say("updating the existing sandbox setup for \(owner.name) in place")
        }
        provision(
            host.tools(owner.uid), dryRun: dryRun, verify: hasFlag("--verify", in: rest), host: host)
        try carryOut(plan, with: installer, rest, host: host, command: "install")
        for problem in host.toolProblems() { host.say("warning: \(problem)") }
        if !dryRun {
            let verb = plan.update ? "updated" : "installed"
            host.say("\(verb) \(plan.users) sandbox users for \(owner.name); check with `kinhin sandbox status`")
        }
    }

    /// Puts Node, ripgrep and `srt` into a system-wide location the sandbox users can read, so the installing user does
    /// not have to run the Homebrew/npm commands by hand. Failing is a warning: the users are still worth having.
    private static func provision(
        _ tools: SandboxToolProvisioner, dryRun: Bool, verify: Bool, host: Host
    ) {
        do {
            if dryRun {
                let steps = try tools.plan(verify: verify)
                host.say("`sudo kinhin sandbox install` would first provide the tools, as root:")
                for step in steps { host.say(step.description) }
                if !verify, steps.contains(where: { if case .keep(name: "srt", _) = $0 { true } else { false } }) {
                    host.say(skipNotice)
                }
            } else if host.effectiveUID == 0 {
                let result = try tools.provision(verify: verify)
                let placed = result.tools
                let verb = result.copied ? "provisioned" : "kept the installed"
                host.say("\(verb) sandbox tools: \(placed.node), \(placed.ripgrep), \(placed.srt)")
                if result.fullCheckSkipped { host.say(skipNotice) }
            }
        } catch {
            host.say("warning: could not provision sandbox tools: \(error.localizedDescription)")
        }
    }

    private static let skipNotice =
        "skipped the full check of the srt package and its libraries; `--verify` re-copies and checks them"

    static func uninstall(_ rest: [String], host: Host = Host()) throws {
        try requireMac()
        let installer = SandboxUserInstaller(system: host.system)
        // A dry run without sudo cannot read the root-only rule; real runs leave an unreadable one in place.
        let dryRun = hasFlag("--dry-run", in: rest)
        let plan = try installer.uninstallPlan(trustUnreadableSudoers: dryRun && host.effectiveUID != 0)
        try carryOut(plan, with: installer, rest, host: host, command: "uninstall")
    }

    private static func carryOut(
        _ plan: SandboxUserInstaller.Plan, with installer: SandboxUserInstaller, _ rest: [String], host: Host,
        command: String
    ) throws {
        if hasFlag("--dry-run", in: rest) {
            if !plan.steps.isEmpty { host.say("`sudo kinhin sandbox \(command)` would do this, as root:") }
            for step in plan.steps { host.say(step.description) }
        } else if !plan.steps.isEmpty {
            guard host.effectiveUID == 0 else {
                fail(
                    "this needs root: sudo \"$(command -v kinhin)\" sandbox \(command) (--dry-run shows what it does)",
                    exit: .general)
            }
            try installer.run(plan) { host.say($0.description) }
        }
        for note in plan.notes { host.say("note: \(note)") }
    }

    /// Whether tasks may run in the sandbox as the caller's own user. Root only: the answer is a root-owned file, so
    /// nothing running as the user can turn it on for itself.
    static func setOwnUser(
        allowed: Bool, policy: OwnUserSandboxPolicy = .system, effectiveUID: UInt32 = geteuid(),
        say: (String) -> Void = { print($0) }
    ) throws {
        try requireMac()
        guard effectiveUID == 0 else {
            let word = allowed ? "allow-own-user" : "refuse-own-user"
            fail("this needs root: sudo \"$(command -v kinhin)\" sandbox \(word)", exit: .general)
        }
        try policy.set(allowed: allowed)
        say(ownUserText(allowed: allowed))
    }

    static func ownUserText(allowed: Bool) -> String {
        allowed
            ? "sandboxed tasks may run as your own user (isolation: shared): they can read the variables of your "
                + "other programs"
            : "sandboxed tasks as your own user are refused; isolation: strict runs them as a sandbox user"
    }

    static func status(_ rest: [String]) async throws {
        try requireMac()
        let status = try await SandboxUserStatus.probe()
        if hasFlag("--json", in: rest) {
            try emitJSON(status)
        } else if !hasFlag("--quiet", in: rest), !hasFlag("-q", in: rest) {
            print(text(for: status))
            print(ownUserText(allowed: OwnUserSandboxPolicy.system.isAllowed))
        }
        ExitRule.finish(healthy: status.ok)
    }

    static func text(for status: SandboxUserStatus) -> String {
        var lines: [String] = []
        if status.installed {
            lines.append("sandbox users installed for \(status.owner ?? "?")\(status.ok ? "" : ", with problems")")
            lines += status.users.map { "  \($0.name) (uid \($0.uid))\($0.busy ? ", running a task" : "")" }
        } else {
            lines.append("sandbox users not installed: isolation: strict tasks with runtime: sandboxed are refused")
        }
        lines += status.problems.map { "problem: \($0)" }
        if let fix = status.fix { lines.append("install with: \(fix)") }
        return lines.joined(separator: "\n")
    }

    private static func requireMac() throws {
        #if !canImport(Darwin)
            fail("the sandbox users exist on macOS only", exit: .general)
        #endif
    }
}
