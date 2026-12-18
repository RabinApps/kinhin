import Foundation

/// What analyzing a file or folder proposes as a task: the command, where it runs, and the tools it needs. The user
/// reviews every field before the task is added; `draft()` turns the proposal into the same value the New Task sheet
/// validates.
public struct TaskAnalysis: Codable, Sendable, Equatable {
    /// One tool the task's script needs, and where the task found it.
    public struct Tool: Codable, Sendable, Equatable, Identifiable {
        /// Where the tool was found: the folder's detection or a command in the script.
        public enum Source: Codable, Sendable, Equatable, Hashable {
            case detected
            case script(command: String)
            /// A source saved or passed as free text before this type existed.
            case legacy(String)

            public init(english: String) {
                if english == "detected" {
                    self = .detected
                } else if english.hasPrefix("the script calls ") {
                    self = .script(command: String(english.dropFirst("the script calls ".count)))
                } else {
                    self = .legacy(english)
                }
            }

            public var englishDescription: String {
                switch self {
                case .detected: return "detected"
                case .script(let command): return "the script calls \(command)"
                case .legacy(let text): return text
                }
            }

            public init(from decoder: Decoder) throws {
                let text = try decoder.singleValueContainer().decode(String.self)
                self.init(english: text)
            }

            public func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(englishDescription)
            }
        }

        /// The command a runner must have on its `PATH` (`node`, `cargo`, `swift`).
        public var command: String
        /// The catalog spec that installs it (`node@22`), when the catalog knows one.
        public var spec: String?
        /// The catalog's own check for the tool (`node --version && npm --version`).
        public var verify: String?
        /// Structured source, for localized display in the app.
        public var sourceKind: Source
        /// Where the tool was found, in English for the CLI and older callers.
        public var source: String { sourceKind.englishDescription }

        public var id: String { command }

        public init(command: String, spec: String? = nil, verify: String? = nil, source: String) {
            self.command = command
            self.spec = spec
            self.verify = verify
            self.sourceKind = Source(english: source)
        }

        public init(command: String, spec: String? = nil, verify: String? = nil, sourceKind: Source) {
            self.command = command
            self.spec = spec
            self.verify = verify
            self.sourceKind = sourceKind
        }

        private enum CodingKeys: String, CodingKey {
            case command, spec, verify, source
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            command = try container.decode(String.self, forKey: .command)
            spec = try container.decodeIfPresent(String.self, forKey: .spec)
            verify = try container.decodeIfPresent(String.self, forKey: .verify)
            sourceKind = Source(english: try container.decode(String.self, forKey: .source))
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(command, forKey: .command)
            try container.encodeIfPresent(spec, forKey: .spec)
            try container.encodeIfPresent(verify, forKey: .verify)
            try container.encode(sourceKind.englishDescription, forKey: .source)
        }
    }

    /// What the user should know before adding the task, structured so the app can localize it.
    public enum Warning: Codable, Sendable, Equatable, Hashable {
        case noCommandInFolder
        case unmatchedTools([String])
        case noRemoteFolder
        case noLanguageOrToolInFile
        case configUnreadable
        case needsFullXcode(image: String)
        case environmentVariables([String])
        case fullXcodeNeeded(image: String, pinnedVersion: String?)
        /// A warning saved or passed as free text before this type existed.
        case legacy(String)

        private static let xcodeNeedsMac =
            "This needs Xcode, which runs only on a Mac, so the task cannot work on this Linux host."

        public var englishDescription: String { englishDescription(on: .current) }

        func englishDescription(on host: HostOS) -> String {
            let isMacOSHost = host == .macOS
            let noun = HostPlatform.noun(isMacOSHost: isMacOSHost)
            let runner = HostPlatform.taskRunner(isMacOSHost: isMacOSHost)
            switch self {
            case .noCommandInFolder:
                return "No build or test command was found in the folder; edit run before adding the task."
            case .unmatchedTools(let names):
                let list = names.formatted(.list(type: .and))
                return "Not in the catalog, so no task can install them: \(list)"
            case .noRemoteFolder:
                return
                    "A \(runner) cannot see a folder on this \(noun), so this task runs here with no isolation. Give the "
                    + "folder a git remote to run it in a \(runner)."
            case .noLanguageOrToolInFile:
                return "No language or tool was detected in the file; edit run before adding the task."
            case .configUnreadable:
                return
                    "kinhin could not read config.yaml, so it does not know what the image bakes. The check shows "
                    + "which tools are missing."
            case .needsFullXcode(let image):
                guard isMacOSHost else { return Self.xcodeNeedsMac }
                return
                    "This needs full Xcode: prepare the image from a base that includes it, such as \(image)."
            case .environmentVariables(let names):
                let list = names.joined(separator: ", ")
                return
                    "The run references environment variables (\(list)). A \(runner) does not inherit this \(noun)'s "
                    + "environment: put non-sensitive values in env: and secrets in secrets:, read as "
                    + "$KINHIN_SECRETS_DIR/NAME or, with env: true, as $NAME."
            case .fullXcodeNeeded(let image, let pinnedVersion):
                guard isMacOSHost else { return Self.xcodeNeedsMac }
                let pin = pinnedVersion.map { " (pins Xcode \($0))" } ?? ""
                return
                    "Full Xcode is needed\(pin) and cannot be installed as a toolchain: set base_image: (or "
                    + "`image prepare --source`) to an image that includes it, such as \(image)"
            case .legacy(let text):
                return text
            }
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
    /// Structured warnings, for localized display in the app.
    public var warningReasons: [Warning]
    /// What the user should know before adding the task, in English for the CLI and older callers.
    public var warnings: [String] { warningReasons.map(\.englishDescription) }

    public init(
        source: String, name: String, run: String, runtime: TaskRuntimeKind, image: String?,
        isolation: TaskIsolation, profile: SandboxProfile, network: [String], timeout: TimeInterval,
        languages: [String] = [], tools: [Tool] = [], warnings: [String] = []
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
        self.warningReasons = warnings.map(Warning.legacy)
    }

    public init(
        source: String, name: String, run: String, runtime: TaskRuntimeKind, image: String?,
        isolation: TaskIsolation, profile: SandboxProfile, network: [String], timeout: TimeInterval,
        languages: [String] = [], tools: [Tool] = [], warningReasons: [Warning]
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
        self.warningReasons = warningReasons
    }

    private enum CodingKeys: String, CodingKey {
        case source, name, run, runtime, image, isolation, profile, network, timeout, languages, tools
        case warnings, warningReasons
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        source = try container.decode(String.self, forKey: .source)
        name = try container.decode(String.self, forKey: .name)
        run = try container.decode(String.self, forKey: .run)
        runtime = try container.decode(TaskRuntimeKind.self, forKey: .runtime)
        image = try container.decodeIfPresent(String.self, forKey: .image)
        isolation = try container.decode(TaskIsolation.self, forKey: .isolation)
        profile = try container.decode(SandboxProfile.self, forKey: .profile)
        network = try container.decode([String].self, forKey: .network)
        timeout = try container.decode(TimeInterval.self, forKey: .timeout)
        languages = try container.decode([String].self, forKey: .languages)
        tools = try container.decode([Tool].self, forKey: .tools)
        if let reasons = try container.decodeIfPresent([Warning].self, forKey: .warningReasons) {
            warningReasons = reasons
        } else {
            warningReasons = try container.decodeIfPresent([String].self, forKey: .warnings)?.map(Warning.legacy) ?? []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(source, forKey: .source)
        try container.encode(name, forKey: .name)
        try container.encode(run, forKey: .run)
        try container.encode(runtime, forKey: .runtime)
        try container.encodeIfPresent(image, forKey: .image)
        try container.encode(isolation, forKey: .isolation)
        try container.encode(profile, forKey: .profile)
        try container.encode(network, forKey: .network)
        try container.encode(timeout, forKey: .timeout)
        try container.encode(languages, forKey: .languages)
        try container.encode(tools, forKey: .tools)
        try container.encode(warnings, forKey: .warnings)
        try container.encode(warningReasons, forKey: .warningReasons)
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

    /// The suggested `tasks:` entry, ready to paste into `config.yaml`. `run` is always a block scalar, so a command
    /// with a quote, a `#` or a `: ` stays the command the analyzer read.
    public func yaml() -> String {
        var lines = ["tasks:", "  - name: \(name)", "    run: |"]
        for line in run.split(separator: "\n", omittingEmptySubsequences: false) {
            lines.append(line.isEmpty ? "" : "      \(line)")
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
