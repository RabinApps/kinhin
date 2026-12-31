import Foundation

/// Writes a run's settings and script into its directory and returns the command line that runs the script under
/// `srt`: one `srt` process and one settings file per run.
public struct SrtLauncher: Sendable {
    /// What to start, and what the policy was.
    public struct Launch: Sendable, Equatable {
        /// Holds no script text and no variable of the run, which `ps` would show.
        public var argv: [String]
        public var policy: SandboxPolicy
    }

    let requirements: SandboxRequirements
    let host: SandboxHost
    /// The caller's environment, filtered by the policy's allow-list.
    let callerEnvironment: [String: String]
    /// A program that answers `sandbox detach` (`SandboxDetach`), through which a `generic` or `node` run starts
    /// without a connection to `launchd`. Nil starts every run attached.
    let detachHelper: String?
    /// The person a detached run belongs to: without `launchd` no program can look the account up. Nil asks the
    /// system, and only for a run that detaches.
    let identity: Identity?

    /// What a detached run is told about its user, in place of the lookups that need `launchd`.
    public struct Identity: Sendable, Equatable {
        public var user: String
        public var fullName: String
        public var host: String

        public init(user: String, fullName: String, host: String) {
            self.user = user
            self.fullName = fullName
            self.host = host
        }

        public static func current() -> Identity {
            var buffer = [CChar](repeating: 0, count: 256)
            // Not `ProcessInfo.hostName`, which asks the network and can take seconds.
            let named = gethostname(&buffer, buffer.count - 1) == 0
            let host = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            return Identity(
                user: NSUserName(), fullName: NSFullUserName(), host: named && !host.isEmpty ? host : "localhost")
        }

        /// A global git config naming the committer git would otherwise read from the account.
        var gitConfig: Data {
            func value(_ text: String) -> String {
                let kept = text.filter { !$0.isNewline }
                return "\""
                    + kept.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"") + "\""
            }
            // git refuses a name with no letter or digit in it.
            let named = fullName.contains { $0.isLetter || $0.isNumber }
            let name = named ? fullName : user
            return Data("[user]\n\tname = \(value(name))\n\temail = \(value("\(user)@\(host)"))\n".utf8)
        }
    }

    public init(
        requirements: SandboxRequirements = SandboxRequirements(), host: SandboxHost = .current(),
        callerEnvironment: [String: String] = ProcessInfo.processInfo.environment, detachHelper: String? = nil,
        identity: Identity? = nil
    ) {
        self.requirements = requirements
        self.host = host
        self.callerEnvironment = callerEnvironment
        self.detachHelper = detachHelper
        self.identity = identity
    }

    /// Whether a run of `profile` starts through `detachHelper`. Not `xcode`: `xcodebuild` opens no project without
    /// `launchd`. Not a sandbox user's run (`host.detached`), whose own script has already given `launchd` up.
    func detaches(_ profile: SandboxProfile) -> Bool {
        detachHelper != nil && profile != .xcode && !host.detached
    }

    /// A run's files and command line, not yet written anywhere.
    struct Plan: Sendable, Equatable {
        var policy: SandboxPolicy
        var settings: Data
        var script: Data
        var supervisor: Data
        /// macOS: the program that starts `srt` with kinhin's own Seatbelt rules added (`seatbeltLauncher`).
        var launcher: Data?
        /// Wrappers to put in `directory.shims`, executable.
        var shims: [Shim]
        var argv: [String]
        /// The run's `~/.gitconfig`, for a run this launcher detaches.
        var gitConfig: Data?
    }

    struct Shim: Sendable, Equatable {
        var name: String
        var contents: Data
    }

    /// Prepares `script` (shell text) to run in `directory`. `environment` is the run's own variables, which go into
    /// the script file, never onto a command line. `secrets` become files the run finds through `KINHIN_SECRETS_DIR`.
    public func prepare(
        script: String, environment: [String: String], profile: SandboxProfile, directory: SandboxTaskDirectory,
        allowedDomains: [String] = [], isolatedFrom: [String] = [], secrets: [String: String] = [:],
        allowRead: [String] = [], inspectTLS: Bool = false
    ) async throws -> Launch {
        if let limit = SandboxLimit.required(by: script) { throw SandboxError.unavailable(limit) }
        if profile == .xcode, !host.isMacOS { throw SandboxError.unavailable(.xcode) }
        let tools = try await requirements.resolve()
        try directory.create()
        if tools.bubblewrap != nil { try directory.createSockets() }
        try SandboxReaper(directory: directory).prepare()
        let plan = try plan(
            script: script, environment: environment, profile: profile, directory: directory, tools: tools,
            allowedDomains: allowedDomains, isolatedFrom: isolatedFrom, hasSecrets: !secrets.isEmpty,
            allowRead: allowRead, inspectTLS: inspectTLS)
        try Paths.writePrivateFile(plan.settings, to: directory.settingsFile)
        for shim in plan.shims {
            let url = directory.shims.appendingPathComponent(shim.name)
            try Paths.writePrivateFile(shim.contents, to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        }
        if !secrets.isEmpty { try TaskSecretFiles.write(secrets, to: directory.secrets) }
        try Paths.writePrivateFile(plan.script, to: directory.script)
        try Paths.writePrivateFile(plan.supervisor, to: directory.supervisor)
        if let launcher = plan.launcher { try Paths.writePrivateFile(launcher, to: directory.launcher) }
        if let gitConfig = plan.gitConfig {
            try Paths.writePrivateFile(gitConfig, to: directory.home.appendingPathComponent(".gitconfig"))
        }
        return Launch(argv: plan.argv, policy: plan.policy)
    }

    /// What `prepare` writes, for a caller that has to write it as another user.
    func plan(
        script: String, environment: [String: String], profile: SandboxProfile, directory: SandboxTaskDirectory,
        tools: SandboxRequirements.Tools, allowedDomains: [String], isolatedFrom: [String], hasSecrets: Bool,
        allowRead: [String], inspectTLS: Bool = false
    ) throws -> Plan {
        let policy = SandboxPolicy.make(
            profile, directory: directory, host: host, allowedDomains: allowedDomains, isolatedFrom: isolatedFrom,
            tools: [tools.node, tools.ripgrep, tools.srt], allowRead: allowRead, inspectTLS: inspectTLS)

        var environment = environment
        if hasSecrets { environment[TaskSecretFiles.variable] = directory.secrets.path }

        // Before the run's own variables, which win.
        var lines = ["exec 2>&1", "export GIT_TEMPLATE_DIR=\(ShellWord.singleQuoted(directory.gitTemplate.path))"]
        if profile == .xcode {
            let modules = ShellWord.singleQuoted(directory.derivedData.appendingPathComponent("ModuleCache").path)
            lines += [
                // Foundation takes the home folder from the account, not from `HOME`; `xcodebuild` keeps its manifest
                // cache and preferences there.
                "export CFFIXED_USER_HOME=\(ShellWord.singleQuoted(directory.home.path))",
                "export CLANG_MODULE_CACHE_PATH=\(modules)",
                "export SWIFTPM_MODULECACHE_OVERRIDE=\(modules)",
            ]
        }
        let detaches = detaches(profile)
        let identity = detaches ? identity ?? .current() : nil
        if let identity {
            // `getpwuid` answers nothing without `launchd`; programs that fall back to these still get a name.
            lines += [
                "export USER=\(ShellWord.singleQuoted(identity.user))",
                "export LOGNAME=\(ShellWord.singleQuoted(identity.user))",
            ]
        }
        for (name, value) in environment.sorted(by: { $0.key < $1.key }) {
            lines.append("export \(name)=\(ShellWord.singleQuoted(value))")
        }
        lines.append(script)
        var shims = profile == .xcode ? shims(for: directory, detached: host.detached) : []
        var bwrapPath: String?
        if let bubblewrap = tools.bubblewrap {
            let shim = Self.bubblewrapShim(bubblewrap)
            shims.append(shim)
            bwrapPath = directory.shims.appendingPathComponent(shim.name).path
        }
        return Plan(
            policy: policy, settings: try SrtSettings(policy: policy, bwrapPath: bwrapPath).encoded(),
            script: Data((lines.joined(separator: "\n") + "\n").utf8), supervisor: Data(Self.supervisorScript.utf8),
            launcher: tools.bubblewrap == nil && host.isMacOS
                ? Data(Self.seatbeltLauncher(rules: Self.seatbeltRules(for: profile)).utf8) : nil,
            shims: shims,
            argv: argv(tools: tools, policy: policy, directory: directory),
            gitConfig: identity?.gitConfig)
    }

    /// `env -i` with the run's HOME and a PATH that has Node's directory (launchd's PATH does not, and `srt` starts
    /// with `#!/usr/bin/env node`). `TMPDIR` is set inside the command because `srt` overrides the caller's.
    func argv(tools: SandboxRequirements.Tools, policy: SandboxPolicy, directory: SandboxTaskDirectory) -> [String] {
        var path = [tools.node, tools.ripgrep].map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
        path += Paths.trustedBinaryDirectories
        if policy.profile == .xcode { path.insert(directory.shims.path, at: 0) }
        var seen = Set<String>()
        path = path.filter { seen.insert($0).inserted }

        var argv = [
            "/usr/bin/env", "-i", "HOME=\(directory.home.path)", "PATH=\(path.joined(separator: ":"))",
        ]
        for name in policy.environmentAllowList {
            if let value = callerEnvironment[name] { argv.append("\(name)=\(value)") }
        }
        var program = "/bin/sh"
        if tools.bubblewrap != nil {
            argv.append("TMPDIR=\(directory.sockets.path)")  // `srt`'s own
        } else {
            program += " \(ShellWord.singleQuoted(directory.supervisor.path))"
        }
        let command =
            "export TMPDIR=\(ShellWord.singleQuoted(directory.temporary.path)); cd \(ShellWord.singleQuoted(directory.work.path)) && "
            + "exec \(program) \(ShellWord.singleQuoted(directory.script.path))"
        // On a Mac `srt` starts through kinhin's launcher, which takes the same arguments and adds Seatbelt rules.
        let srt = tools.bubblewrap == nil && host.isMacOS ? [tools.node, directory.launcher.path] : []
        let run = argv + srt + [tools.srt, "--settings", directory.settingsFile.path, "-c", command]
        guard let detachHelper, detaches(policy.profile) else { return run }
        // Before `env`, so `srt`, its proxy and the run all start without a bootstrap port. The shell in between
        // checks that, outside the sandbox, where `launchctl` is known to answer a process that has one.
        return [detachHelper] + SandboxDetach.arguments + ["/bin/sh", "-c", Self.launchdGuard, "sh"] + run
    }

    /// Nothing of a detached run goes on if `launchd` still answers it; otherwise the shell becomes its arguments.
    static let launchdGuard =
        "if /bin/launchctl managername >/dev/null 2>&1; then "
        + "echo 'kinhin: the run can still reach launchd; nothing was run' >&2; exit 98; fi; exec \"$@\""

    /// Runs the script in its own process group and ends the whole group when told to stop or when the script ends.
    /// `srt` passes SIGTERM only to its direct child, so without this a script's own children would outlive a
    /// cancelled run. A process that starts a new session escapes the group (and stays sandboxed).
    /// Not used on Linux, where a run's processes end with its process namespace.
    static let supervisorScript = """
        set -m
        /bin/sh "$1" &
        child=$!
        stop() {
            kill -TERM -- "-$child" 2>/dev/null
            sleep 1
            kill -KILL -- "-$child" 2>/dev/null
            exit 143
        }
        trap stop TERM INT HUP
        wait "$child"
        status=$?
        kill -KILL -- "-$child" 2>/dev/null
        exit "$status"

        """

    /// `srt` separates processes and network but not System V and POSIX shared memory, through which a run could read
    /// another program's and talk to another run.
    static func bubblewrapShim(_ bubblewrap: String) -> Shim {
        Shim(
            name: "bwrap",
            contents: Data("#!/bin/sh\nexec \(ShellWord.singleQuoted(bubblewrap)) --unshare-ipc \"$@\"\n".utf8))
    }

    /// `swift` and `xcodebuild` wrappers early on PATH. Both tools start a sandbox of their own, which cannot nest
    /// inside this one, and both keep caches under the real home unless told otherwise.
    private func shims(for directory: SandboxTaskDirectory, detached: Bool) -> [Shim] {
        // Without `launchd`, `xcodebuild` crashes while it looks for devices.
        let devices = detached ? "-DVTDisableCoreDeviceLocator=YES " : ""
        let derived = ShellWord.singleQuoted(directory.derivedData.path)
        let packages = ShellWord.singleQuoted(directory.derivedData.appendingPathComponent("SourcePackages").path)
        let spm = { (name: String) in
            ShellWord.singleQuoted(directory.derivedData.appendingPathComponent("swiftpm/\(name)").path)
        }
        let swift = """
            #!/bin/sh
            case "$1" in
            build|test|run|package)
                command="$1"; shift
                exec /usr/bin/swift "$command" --disable-sandbox --cache-path \(spm("cache")) \\
                    --config-path \(spm("config")) --security-path \(spm("security")) "$@" ;;
            *) exec /usr/bin/swift "$@" ;;
            esac

            """
        let xcodebuild = """
            #!/bin/sh
            case " $* " in
            *" -scheme "*)
                case " $* " in *" -derivedDataPath "*) ;; *) set -- -derivedDataPath \(derived) "$@" ;; esac
                case " $* " in *" -clonedSourcePackagesDirPath "*) ;;
                *) set -- -clonedSourcePackagesDirPath \(packages) "$@" ;; esac
                case " $* " in *" -packageCachePath "*) ;;
                *) set -- -packageCachePath \(spm("cache")) "$@" ;; esac ;;
            esac
            exec /usr/bin/xcodebuild \(devices)-IDEPackageSupportDisableManifestSandbox=1 \\
                -IDEPackageSupportDisablePluginExecutionSandbox=1 "$@"

            """
        return [("swift", swift), ("xcodebuild", xcodebuild)].map { Shim(name: $0.0, contents: Data($0.1.utf8)) }
    }
}
