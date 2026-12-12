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

    public init(
        requirements: SandboxRequirements = SandboxRequirements(), host: SandboxHost = .current(),
        callerEnvironment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.requirements = requirements
        self.host = host
        self.callerEnvironment = callerEnvironment
    }

    /// Prepares `script` (shell text) to run in `directory`. `environment` is the run's own variables, which go into
    /// the script file, never onto a command line. `secrets` become files the run finds through `KINHIN_SECRETS_DIR`.
    public func prepare(
        script: String, environment: [String: String], profile: SandboxProfile, directory: SandboxTaskDirectory,
        allowedDomains: [String] = [], isolatedFrom: [String] = [], secrets: [String: String] = [:],
        allowRead: [String] = []
    ) async throws -> Launch {
        if let limit = SandboxLimit.required(by: script) { throw SandboxError.unavailable(limit) }
        let tools = try await requirements.resolve()
        try directory.create()
        try SandboxReaper(directory: directory).prepare()
        let policy = SandboxPolicy.make(
            profile, directory: directory, host: host, allowedDomains: allowedDomains, isolatedFrom: isolatedFrom,
            tools: [tools.node, tools.ripgrep, tools.srt], allowRead: allowRead)
        try Paths.writePrivateFile(try SrtSettings(policy: policy).encoded(), to: directory.settingsFile)
        if profile == .xcode {
            try writeShims(into: directory)
        }

        var environment = environment
        if !secrets.isEmpty {
            try TaskSecretFiles.write(secrets, to: directory.secrets)
            environment[TaskSecretFiles.variable] = directory.secrets.path
        }

        // Before the run's own variables, which win.
        var lines = ["exec 2>&1", "export GIT_TEMPLATE_DIR=\(Self.quoted(directory.gitTemplate.path))"]
        if profile == .xcode {
            let modules = Self.quoted(directory.derivedData.appendingPathComponent("ModuleCache").path)
            lines += [
                // Foundation takes the home folder from the account, not from `HOME`; `xcodebuild` keeps its manifest
                // cache and preferences there.
                "export CFFIXED_USER_HOME=\(Self.quoted(directory.home.path))",
                "export CLANG_MODULE_CACHE_PATH=\(modules)",
                "export SWIFTPM_MODULECACHE_OVERRIDE=\(modules)",
            ]
        }
        for (name, value) in environment.sorted(by: { $0.key < $1.key }) {
            lines.append("export \(name)=\(Self.quoted(value))")
        }
        lines.append(script)
        try Paths.writePrivateFile(Data((lines.joined(separator: "\n") + "\n").utf8), to: directory.script)
        try Paths.writePrivateFile(Data(Self.supervisorScript.utf8), to: directory.supervisor)
        return Launch(argv: argv(tools: tools, policy: policy, directory: directory), policy: policy)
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
        let command =
            "export TMPDIR=\(Self.quoted(directory.temporary.path)); cd \(Self.quoted(directory.work.path)) && "
            + "exec /bin/sh \(Self.quoted(directory.supervisor.path)) \(Self.quoted(directory.script.path))"
        return argv + [tools.srt, "--settings", directory.settingsFile.path, "-c", command]
    }

    /// Runs the script in its own process group and ends the whole group when told to stop or when the script ends.
    /// `srt` passes SIGTERM only to its direct child, so without this a script's own children would outlive a
    /// cancelled run. A process that starts a new session escapes the group (and stays sandboxed).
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

    /// `swift` and `xcodebuild` wrappers early on PATH. Both tools start a sandbox of their own, which cannot nest
    /// inside this one, and both keep caches under the real home unless told otherwise.
    private func writeShims(into directory: SandboxTaskDirectory) throws {
        let derived = Self.quoted(directory.derivedData.path)
        let packages = Self.quoted(directory.derivedData.appendingPathComponent("SourcePackages").path)
        let spm = { (name: String) in
            Self.quoted(directory.derivedData.appendingPathComponent("swiftpm/\(name)").path)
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
            exec /usr/bin/xcodebuild -IDEPackageSupportDisableManifestSandbox=1 \\
                -IDEPackageSupportDisablePluginExecutionSandbox=1 "$@"

            """
        for (name, text) in [("swift", swift), ("xcodebuild", xcodebuild)] {
            let url = directory.shims.appendingPathComponent(name)
            try Paths.writePrivateFile(Data(text.utf8), to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        }
    }

    static func quoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
