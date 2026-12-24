import Foundation

/// What the sandbox needs on this host: Node, ripgrep and the pinned `srt`, with `sandbox-exec` on a Mac, or bubblewrap
/// and `socat` on Linux. The launcher and `kinhin doctor` share this probe, so they cannot disagree.
public struct SandboxRequirements: Sendable {
    /// The only `@anthropic-ai/sandbox-runtime` release the settings were checked against; it is a beta whose
    /// settings may change.
    public static let srtVersion = "0.0.83"
    /// `engines.node` of that release.
    public static let minimumNode = (major: 22, minor: 12)
    public static var installCommand: String { installCommand(isMacOS: HostPlatform.hasMacRuntimes) }

    /// Distributions ship a Node that is too old (Ubuntu 24.04 has 18), so its command cannot install that.
    static func installCommand(isMacOS: Bool) -> String {
        let srt = "npm install -g @anthropic-ai/sandbox-runtime@\(srtVersion)"
        return isMacOS
            ? "brew install node ripgrep && \(srt)"
            : "sudo apt-get install -y bubblewrap socat ripgrep && sudo \(srt)"
    }

    /// The resolved programs.
    public struct Tools: Sendable, Equatable {
        public var node: String
        public var ripgrep: String
        public var srt: String
        /// Linux only.
        public var bubblewrap: String?

        public init(node: String, ripgrep: String, srt: String, bubblewrap: String? = nil) {
            self.bubblewrap = bubblewrap
            self.node = node
            self.ripgrep = ripgrep
            self.srt = srt
        }
    }

    /// One probed requirement.
    public struct Check: Codable, Sendable, Equatable {
        public let name: String
        public let ok: Bool
        /// The version found, or why it is not usable.
        public let detail: String
    }

    let shell: any ShellRunning
    /// Finds a program by name; nil when it is not installed.
    let locate: @Sendable (String) -> String?
    /// Whether the host is a Mac (`sandbox-exec`) or a Linux host (bubblewrap), from the host it probes.
    var isMacOS: Bool
    var userID = getuid()

    public init(
        shell: any ShellRunning = Shell(),
        locate: @escaping @Sendable (String) -> String? = { Paths.findExecutable(named: $0) },
        host: HostFacts = .current()
    ) {
        self.shell = shell
        self.locate = locate
        self.isMacOS = host.os == .macOS
    }

    /// Every requirement with its verdict, and the tools when all of them pass.
    public func probe() async throws -> (checks: [Check], tools: Tools?) {
        let node = locate("node")
        let ripgrep = locate("rg")
        let srt = locate("srt")
        var checks = [
            try await nodeCheck(node),
            Check(name: "ripgrep", ok: ripgrep != nil, detail: ripgrep ?? "not installed"),
            srtCheck(srt),
        ]
        if isMacOS {
            let sandboxExec = locate("sandbox-exec")
            checks.append(
                Check(name: "sandbox-exec", ok: sandboxExec != nil, detail: sandboxExec ?? "not on this Mac"))
        } else {
            checks += try await linuxChecks(srt: srt)
        }
        guard checks.allSatisfy(\.ok), let node, let ripgrep, let srt else { return (checks, nil) }
        return (checks, Tools(node: node, ripgrep: ripgrep, srt: srt, bubblewrap: isMacOS ? nil : locate("bwrap")))
    }

    /// The tools, or `SandboxError.requirement` naming everything that is wrong.
    public func resolve() async throws -> Tools {
        let (checks, tools) = try await probe()
        if let tools { return tools }
        let problems = checks.filter { !$0.ok }.map { "\($0.name): \($0.detail)" }
        throw SandboxError.requirement(problems.joined(separator: "; "))
    }

    /// `srt` only warns when its seccomp helper is missing, and then leaves Unix sockets and namespaces open to the run, so
    /// that is checked here.
    private func linuxChecks(srt: String?) async throws -> [Check] {
        let socat = locate("socat")
        var checks = [
            try await bubblewrapCheck(locate("bwrap")),
            Check(name: "socat", ok: socat != nil, detail: socat ?? "not installed"),
        ]
        if let srt, let package = Self.package(of: srt) {
            #if arch(x86_64)
                let helper = package.appendingPathComponent("vendor/seccomp/x64/apply-seccomp").path
            #else
                let helper = package.appendingPathComponent("vendor/seccomp/arm64/apply-seccomp").path
            #endif
            let ok = FileManager.default.isExecutableFile(atPath: helper)
            checks.append(
                Check(name: "seccomp", ok: ok, detail: ok ? helper : "\(helper) is missing or not executable"))
        }
        if userID == 0 {
            checks.append(
                Check(name: "user", ok: false, detail: "kinhin runs as root here; run it as an ordinary user"))
        }
        return checks
    }

    /// Makes the namespaces a run needs. Ubuntu 23.10 and later refuse them by default.
    private func bubblewrapCheck(_ bwrap: String?) async throws -> Check {
        guard let bwrap else { return Check(name: "bubblewrap", ok: false, detail: "not installed") }
        let result: ShellResult
        do {
            result = try await shell.run(
                [
                    bwrap, "--ro-bind", "/", "/", "--unshare-user", "--unshare-pid", "--unshare-net", "--unshare-ipc",
                    "true",
                ], cwd: nil, timeout: 20)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Check(name: "bubblewrap", ok: false, detail: error.localizedDescription)
        }
        guard result.exitCode == 0 else {
            return Check(
                name: "bubblewrap", ok: false,
                detail: "this system does not let it make namespaces; on Ubuntu, add the AppArmor profile in "
                    + "docs/tasks.md (Sandboxed runs on Linux)")
        }
        return Check(name: "bubblewrap", ok: true, detail: bwrap)
    }

    private func nodeCheck(_ node: String?) async throws -> Check {
        guard let node else { return Check(name: "node", ok: false, detail: "not installed") }
        let output: String
        do {
            output = try await shell.run([node, "--version"], cwd: nil, timeout: 20).stdout
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Check(name: "node", ok: false, detail: error.localizedDescription)
        }
        let version = output.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = version.drop { $0 == "v" }.split(separator: ".").compactMap { Int($0) }
        let minimum = "\(Self.minimumNode.major).\(Self.minimumNode.minor)"
        guard parts.count >= 2 else { return Check(name: "node", ok: false, detail: "unreadable version") }
        let ok = (parts[0], parts[1]) >= Self.minimumNode
        return Check(name: "node", ok: ok, detail: ok ? version : "\(version) is older than \(minimum)")
    }

    /// Reads the version from the package the `srt` link points into, so no unknown flag of `srt` is relied on.
    private func srtCheck(_ srt: String?) -> Check {
        guard let srt else { return Check(name: "srt", ok: false, detail: "not installed") }
        guard let package = Self.package(of: srt),
            let version = Self.version(of: package.appendingPathComponent("package.json"))
        else { return Check(name: "srt", ok: false, detail: "cannot tell the version of \(srt)") }
        let ok = version == Self.srtVersion
        return Check(
            name: "srt", ok: ok, detail: ok ? version : "\(version) is installed, kinhin needs \(Self.srtVersion)")
    }

    /// The npm package the `srt` link points into.
    private static func package(of srt: String) -> URL? {
        var directory = URL(fileURLWithPath: srt).resolvingSymlinksInPath().deletingLastPathComponent()
        while directory.path != "/" {
            if FileManager.default.fileExists(atPath: directory.appendingPathComponent("package.json").path) {
                return directory
            }
            directory.deleteLastPathComponent()
        }
        return nil
    }

    private static func version(of manifest: URL) -> String? {
        struct Manifest: Decodable { var version: String }
        // An unreadable manifest is reported by the caller as an unknown version.
        guard let data = try? Data(contentsOf: manifest) else { return nil }
        // A manifest that does not parse is likewise an unknown version.
        return (try? JSONDecoder().decode(Manifest.self, from: data))?.version
    }
}
