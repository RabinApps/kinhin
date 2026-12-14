import Foundation

/// What analyzing a file or folder proposes as a task: the command, where it runs, and the tools it needs. The user
/// reviews every field before the task is added; `draft()` turns the proposal into the same value the New Task sheet
/// validates.
public struct TaskAnalysis: Codable, Sendable, Equatable {
    /// One tool the task's script needs, and the evidence for it.
    public struct Tool: Codable, Sendable, Equatable, Identifiable {
        /// The command a runner must have on its `PATH` (`node`, `cargo`, `swift`).
        public var command: String
        /// The catalog spec that installs it (`node@22`), when the catalog knows one.
        public var spec: String?
        /// The catalog's own check for the tool (`node --version && npm --version`).
        public var verify: String?
        /// Where the tool was found: a version file, a manifest, a shebang, or a command in the script.
        public var source: String

        public var id: String { command }

        public init(command: String, spec: String? = nil, verify: String? = nil, source: String) {
            self.command = command
            self.spec = spec
            self.verify = verify
            self.source = source
        }
    }

    /// The file or folder this came from.
    public var source: String
    public var name: String
    /// The `run:` text: self-contained, because a runner VM cannot see this Mac's folders.
    public var run: String
    public var runtime: TaskRuntimeKind
    public var image: String?
    public var isolation: TaskIsolation
    public var profile: SandboxProfile
    public var network: [String]
    public var timeout: TimeInterval
    /// The languages the source is written in, for the sheet's summary.
    public var languages: [String]
    public var tools: [Tool]
    /// What the user should know before adding the task (a missing remote, an image to prepare, a skipped file).
    public var warnings: [String]
    /// Why each decision was made, in the order the analyzer made them.
    public var evidence: [String]

    public init(
        source: String, name: String, run: String, runtime: TaskRuntimeKind, image: String?,
        isolation: TaskIsolation, profile: SandboxProfile, network: [String], timeout: TimeInterval,
        languages: [String] = [], tools: [Tool] = [], warnings: [String] = [], evidence: [String] = []
    ) {
        self.source = source
        self.name = name
        self.run = run
        self.runtime = runtime
        self.image = image
        self.isolation = isolation
        self.profile = profile
        self.network = network
        self.timeout = timeout
        self.languages = languages
        self.tools = tools
        self.warnings = warnings
        self.evidence = evidence
    }

    /// The task as typed fields, validated by the same rules as a `tasks:` entry.
    public func draft() -> TaskDraft {
        var draft = TaskDraft()
        draft.name = name
        draft.run = run
        draft.isolation = isolation.rawValue
        // `isolation: none` refuses runtime, image, profile and network, and validation checks that.
        if isolation != .none {
            draft.runtime = runtime.rawValue
            draft.image = image
            if profile != .generic { draft.profile = profile.rawValue }
            draft.network = network
        }
        draft.timeout = TaskDuration.format(timeout)
        draft.concurrency = TaskConcurrency.forbid.rawValue
        draft.missed = TaskMissedPolicy.skip.rawValue
        return draft
    }

    /// The validated task, or the reason it is not one.
    public func definition() throws -> TaskDefinition { try draft().definition() }

    /// The suggested `tasks:` entry, ready to paste into `config.yaml`.
    public func yaml() -> String {
        var lines = ["tasks:", "  - name: \(name)"]
        let runLines = run.split(separator: "\n", omittingEmptySubsequences: false)
        if runLines.count > 1 || runLines.first.map({ $0.count > 80 }) == true {
            lines.append("    run: |")
            for line in runLines { lines.append(line.isEmpty ? "" : "      \(line)") }
        } else {
            lines.append("    run: \(runLines.first.map(String.init) ?? "")")
        }
        lines.append("    isolation: \(isolation.rawValue)")
        if isolation != .none {
            lines.append("    runtime: \(runtime.rawValue)")
            if let image { lines.append("    image: \(image)") }
            if profile != .generic { lines.append("    profile: \(profile.rawValue)") }
            if !network.isEmpty { lines.append("    network: [\(network.joined(separator: ", "))]") }
        }
        lines.append("    timeout: \(TaskDuration.format(timeout))")
        return lines.joined(separator: "\n") + "\n"
    }
}
