import Foundation

/// What the sandbox needs on this Mac: Node, ripgrep, the pinned `srt` and `sandbox-exec`. The launcher and
/// `kinhin doctor` share this probe, so they cannot disagree.
public struct SandboxRequirements: Sendable {
    /// The only `@anthropic-ai/sandbox-runtime` release the settings were checked against; it is a beta whose
    /// settings may change.
    public static let srtVersion = "0.0.83"
    /// `engines.node` of that release.
    public static let minimumNode = (major: 22, minor: 12)
    public static let installCommand =
        "brew install node ripgrep && npm install -g @anthropic-ai/sandbox-runtime@\(srtVersion)"

    /// The resolved programs.
    public struct Tools: Sendable, Equatable {
        public var node: String
        public var ripgrep: String
        public var srt: String

        public init(node: String, ripgrep: String, srt: String) {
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

    public init(
        shell: any ShellRunning = Shell(),
        locate: @escaping @Sendable (String) -> String? = { Paths.findExecutable(named: $0) }
    ) {
        self.shell = shell
        self.locate = locate
    }

    /// Every requirement with its verdict, and the tools when all of them pass.
    public func probe() async throws -> (checks: [Check], tools: Tools?) {
        let node = locate("node")
        let ripgrep = locate("rg")
        let srt = locate("srt")
        let sandboxExec = locate("sandbox-exec")
        let checks = [
            try await nodeCheck(node),
            Check(name: "ripgrep", ok: ripgrep != nil, detail: ripgrep ?? "not installed"),
            srtCheck(srt),
            Check(name: "sandbox-exec", ok: sandboxExec != nil, detail: sandboxExec ?? "not on this Mac"),
        ]
        guard checks.allSatisfy(\.ok), let node, let ripgrep, let srt else { return (checks, nil) }
        return (checks, Tools(node: node, ripgrep: ripgrep, srt: srt))
    }

    /// The tools, or `SandboxError.requirement` naming everything that is wrong.
    public func resolve() async throws -> Tools {
        let (checks, tools) = try await probe()
        if let tools { return tools }
        let problems = checks.filter { !$0.ok }.map { "\($0.name): \($0.detail)" }
        throw SandboxError.requirement(problems.joined(separator: "; "))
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
        var directory = URL(fileURLWithPath: srt).resolvingSymlinksInPath().deletingLastPathComponent()
        while directory.path != "/" {
            let manifest = directory.appendingPathComponent("package.json")
            if FileManager.default.fileExists(atPath: manifest.path) {
                guard let version = Self.version(of: manifest) else { break }
                let ok = version == Self.srtVersion
                return Check(
                    name: "srt", ok: ok,
                    detail: ok ? version : "\(version) is installed, kinhin needs \(Self.srtVersion)")
            }
            directory.deleteLastPathComponent()
        }
        return Check(name: "srt", ok: false, detail: "cannot tell the version of \(srt)")
    }

    private static func version(of manifest: URL) -> String? {
        struct Manifest: Decodable { var version: String }
        // An unreadable manifest is reported by the caller as an unknown version.
        guard let data = try? Data(contentsOf: manifest) else { return nil }
        // A manifest that does not parse is likewise an unknown version.
        return (try? JSONDecoder().decode(Manifest.self, from: data))?.version
    }
}
