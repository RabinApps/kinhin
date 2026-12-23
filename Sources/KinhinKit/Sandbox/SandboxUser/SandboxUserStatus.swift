import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// Whether `isolation: strict` tasks with `runtime: sandboxed` can run, for `kinhin sandbox status` and
/// `kinhin doctor`. Reads only, plus one `sudo -n` per user that runs `exit 0` (the desktop app skips that one).
public struct SandboxUserStatus: Codable, Sendable, Equatable {
    /// Whether the root helper can make and remove the ephemeral users of `strict` runs (`EphemeralUserProvisioner`).
    /// Present only when `probe` ran `sudo` (`checkingSudo`).
    public struct EphemeralUserStatus: Codable, Sendable, Equatable {
        public var ok: Bool
        public var problems: [String]

        public init(ok: Bool, problems: [String]) {
            self.ok = ok
            self.problems = problems
        }
    }

    public struct User: Codable, Sendable, Equatable {
        public var name: String
        public var uid: UInt32
        /// A run holds it now.
        public var busy: Bool
    }

    public static let installCommand = "sudo \"$(command -v kinhin)\" sandbox setup"

    /// Installs Node, ripgrep and `srt` where the sandbox users can reach them. Every path is spelled out: a Homebrew,
    /// Node or npm in the installing user's home (nvm, `n`, `~/.homebrew`) would install them out of reach.
    public static let toolsInstallCommand =
        "/opt/homebrew/bin/brew install node ripgrep && PATH=\"/opt/homebrew/bin:$PATH\" "
        + "/opt/homebrew/bin/npm install -g --prefix /opt/homebrew "
        + "@anthropic-ai/sandbox-runtime@\(SandboxRequirements.srtVersion)"

    public var installed: Bool
    /// Installed and nothing in `problems`.
    public var ok: Bool
    /// The installing user, when installed.
    public var owner: String?
    public var users: [User]
    public var problems: [String]
    /// The command that repairs a missing or broken install, nil when none is needed or it would not help.
    public var fix: String?
    /// nil unless the ephemeral users were probed.
    public var ephemeral: EphemeralUserStatus?

    public init(
        installed: Bool, ok: Bool, owner: String? = nil, users: [User] = [], problems: [String] = [],
        fix: String? = nil, ephemeral: EphemeralUserStatus? = nil
    ) {
        self.installed = installed
        self.ok = ok
        self.owner = owner
        self.users = users
        self.problems = problems
        self.fix = fix
        self.ephemeral = ephemeral
    }

    /// Which of Node, ripgrep and `srt` a sandbox user could not run. Looks, but runs nothing: `install` calls it as
    /// root, and these programs may be ones the installing user can write.
    public static func toolProblems() -> [String] {
        toolProblems(tools: .live, locate: SandboxUserTools.locate)
    }

    static func toolProblems(tools: SandboxUserTools, locate: (String) -> String?) -> [String] {
        ["node", "rg", "srt"].compactMap { name in
            guard let path = locate(name) else {
                return "\(name) is not installed where the sandbox users can reach it (/usr/local or /opt/homebrew)"
            }
            let why =
                name == "srt"
                ? tools.problem(withPackageOf: path, accounts: []) : tools.problem(with: path, accounts: [])
            return why.map { "\(name): \($0)" }
        }
    }

    /// This Mac. With `checkingSudo` false nothing is run through `sudo`, so a sudoers rule that no longer works
    /// goes unnoticed.
    public static func probe(
        shell: any ShellRunning = Shell(), checkingSudo: Bool = true
    ) async throws -> SandboxUserStatus {
        try await probe(
            system: LiveSandboxUserSystem(), layout: .standard, shell: shell, currentUID: getuid(),
            tools: .live, requirements: SandboxRequirements(shell: shell, locate: SandboxUserTools.locate),
            checkingSudo: checkingSudo)
    }

    static func probe(
        system: any SandboxUserSystem, layout: SandboxUserLayout, shell: any ShellRunning, currentUID: UInt32,
        tools: SandboxUserTools, requirements: SandboxRequirements, checkingSudo: Bool = true
    ) async throws -> SandboxUserStatus {
        let manifest: SandboxUserManifest?
        do {
            manifest = try SandboxUserManifest.load(layout, system: system)
        } catch {
            return SandboxUserStatus(installed: false, ok: false, problems: [error.localizedDescription])
        }
        guard let manifest else {
            return SandboxUserStatus(installed: false, ok: false, fix: installCommand)
        }
        var status = SandboxUserStatus(installed: true, ok: false, owner: manifest.owner)
        if manifest.ownerUID != currentUID {
            status.problems = ["the sandbox users are installed for \(manifest.owner), not for you"]
            return status
        }
        var broken = system.item(at: layout.sudoersFile) == nil
        if broken { status.problems.append("the sudoers rule \(layout.sudoersFile) is missing") }
        let detach = SandboxUserInstaller.detachProblems(manifest, layout, system: system)
        broken = broken || !detach.isEmpty
        status.problems += detach
        let accounts = manifest.accounts(in: layout)
        for account in accounts {
            var problems: [String] = []
            let record: SandboxAccountRecord?
            do {
                record = try system.userRecord(account.name)
            } catch {
                status.problems.append(error.localizedDescription)
                continue
            }
            if record != SandboxAccountRecord(uid: account.uid, gid: account.gid, home: account.home) {
                problems.append("the user \(account.name) is missing or changed")
            }
            let home = system.item(at: account.home)
            if home?.kind != .directory || home?.owner != account.uid || home?.mode != 0o700 {
                problems.append("\(account.home) is missing or not private to \(account.name)")
            }
            let lock = system.item(at: account.lockFile)
            if lock?.kind != .file || lock?.owner != manifest.ownerUID {
                problems.append("\(account.lockFile) is missing or not yours")
            }
            if problems.isEmpty, checkingSudo {
                let probe = try await shell.run(
                    SandboxSudoers.argv(account), input: Data("exit 0\n".utf8),
                    cwd: URL(fileURLWithPath: "/"), timeout: 30)
                if !probe.succeeded {
                    problems.append("sudo would not run as \(account.name): \(probe.failureExcerpt)")
                }
            }
            broken = broken || !problems.isEmpty
            status.problems += problems
            status.users.append(
                User(
                    name: account.name, uid: account.uid, busy: FileLock.isHeld(URL(fileURLWithPath: account.lockFile)))
            )
        }
        if checkingSudo {
            // A run makes its user through `sudo`; a rule written before ephemeral users existed fails here.
            do {
                try await EphemeralUserProvisioner(shell: shell, layout: layout).probe()
                status.ephemeral = EphemeralUserStatus(ok: true, problems: [])
            } catch {
                let problem = error.localizedDescription
                status.ephemeral = EphemeralUserStatus(ok: false, problems: [problem])
                status.problems.append(problem)
                broken = true
            }
        }
        if broken { status.fix = installCommand }
        do {
            _ = try await tools.resolveTools(requirements, accounts: accounts)
        } catch let error as SandboxError {
            status.problems.append(error.localizedDescription)
        }
        status.ok = status.problems.isEmpty
        return status
    }
}
