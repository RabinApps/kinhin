import Foundation

/// Turns a file or folder into a task proposal: the command, where it runs, the language, and the tools the runner
/// must have. It reuses `ProjectToolchainDetector` for a folder, and reads a script's shebang, extension and commands
/// for a file.
///
/// Two facts shape every proposal. A runner VM sees no folder of this Mac, so a script's text is inlined into `run:`,
/// and a folder without a git remote becomes an unisolated task on this Mac. And an image only has the tools baked
/// into it, so tools it does not bake are installed at the start of the run with `kinhin-toolchain`.
public struct TaskAnalyzer: Sendable {
    /// What the analyzer reads besides the picked source: the images a task could run on, and the folder's remote.
    public struct Context: Sendable {
        /// The Apple-container image, nil when the config has no container pool.
        public var container: TaskImageFacts?
        public var tart: TaskImageFacts
        /// The folder's `origin` URL, nil when it is not a checkout or has no remote.
        public var gitRemote: @Sendable (URL) async -> String?

        public init(
            container: TaskImageFacts?, tart: TaskImageFacts,
            gitRemote: @escaping @Sendable (URL) async -> String? = Context.defaultGitRemote
        ) {
            self.container = container
            self.tart = tart
            self.gitRemote = gitRemote
        }

        /// A context with no facts: unknown images, no remote reads. Config errors land here.
        public static let unknown = Context(
            container: nil, tart: TaskImageFacts(runtime: .tart, image: nil, bakedTools: nil),
            gitRemote: { _ in nil })

        /// Reads `origin` from the folder's git config. Read-only, and a folder without one is the normal case.
        public static func defaultGitRemote(_ url: URL) async -> String? {
            do {
                let result = try await Shell().run(
                    ["/usr/bin/git", "-C", url.path, "config", "--get", "remote.origin.url"], cwd: nil, timeout: 10)
                guard result.succeeded else { return nil }
                let text = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : text
            } catch {
                return nil
            }
        }

        public static func from(
            config: KinhinConfig, gitRemote: @escaping @Sendable (URL) async -> String? = Context.defaultGitRemote
        )
            -> Context
        {
            let facts = TaskImageFacts.from(config: config)
            return Context(container: facts.container, tart: facts.tart, gitRemote: gitRemote)
        }
    }

    /// Longest script inlined into `run:`.
    public static let maxScriptBytes = 64 * 1_024
    /// The timeout a proposed task starts with.
    public static let defaultTimeout: TimeInterval = 30 * 60

    let context: Context

    public init(context: Context) {
        self.context = context
    }

    /// The analyzer the app and the CLI use: image facts from `config.yaml`, the remote from git. A config that
    /// cannot be read leaves the image facts unknown, which the analysis warns about, rather than failing.
    public static func live(configURL: URL = Paths.config) -> TaskAnalyzer {
        do {
            return TaskAnalyzer(context: .from(config: try ConfigLoader.load(from: configURL)))
        } catch {
            Log.warn("tasks", "analyzing without the config: \(error.localizedDescription)")
            return TaskAnalyzer(context: .unknown)
        }
    }

    // MARK: - Analyze

    public func analyze(_ source: TaskSource) async throws -> TaskAnalysis {
        switch source.kind {
        case .folder: return try await analyzeFolder(source)
        case .file: return try await analyzeFile(source)
        }
    }

    // MARK: - A folder

    private func analyzeFolder(_ source: TaskSource) async throws -> TaskAnalysis {
        let detection = try ProjectToolchainDetector().detect(at: source.url)
        let remote = await context.gitRemote(source.url)
        let step = Self.command(in: source.url)
        var warnings = detection.recommendations
        if !step.found {
            warnings.append("No build or test command was found in the folder; edit run before adding the task.")
        }
        if !detection.unmatched.isEmpty {
            warnings.append(
                "Not in the catalog, so no task can install them: \(detection.unmatched.formatted(.list(type: .and)))")
        }

        let run: String
        let isolation: TaskIsolation
        if let remote {
            run = "git clone --depth 1 \(Self.quoted(remote)) repo && cd repo && \(step.command)"
            isolation = .strict
        } else {
            run = "cd \(Self.quoted(source.url.path)) && \(step.command)"
            isolation = .none
            warnings.append(
                "A runner VM cannot see a folder on this Mac, so this task runs here with no isolation. Give the "
                    + "folder a git remote to run it in a VM.")
        }

        let tools = Self.tools(fromSpecs: detection.specs, source: "detected")
        let xcode = !detection.recommendations.isEmpty
        return proposal(
            source: source, run: run, isolation: isolation, runtime: runtime(xcode: xcode, isolation: isolation),
            xcode: xcode, tools: tools, languages: Self.languages(from: tools), warnings: warnings)
    }

    // MARK: - A file

    private func analyzeFile(_ source: TaskSource) async throws -> TaskAnalysis {
        let text = try Self.scriptText(at: source.url)
        let facts = Self.scriptFacts(text)
        var warnings: [String] = []
        let file = source.url.pathExtension.lowercased()
        let language = facts.language ?? Self.languagesByExtension[file]
        if facts.tools.isEmpty {
            warnings.append("No language or tool was detected in the file; edit run before adding the task.")
        }
        let xcode = facts.tools.contains { $0.command == "xcodebuild" }
        return proposal(
            source: source, run: "# kinhin: copied from \(source.url.path)\n\(text)", isolation: .strict,
            runtime: runtime(xcode: xcode, isolation: .strict), xcode: xcode, tools: facts.tools,
            languages: language.map { [$0] } ?? [], warnings: warnings)
    }

    // MARK: - The proposal

    /// Assembles the analysis: the image, the profile and network isolation needs, and the tool install step the image
    /// does not cover.
    private func proposal(
        source: TaskSource, run: String, isolation: TaskIsolation, runtime: TaskRuntimeKind, xcode: Bool,
        tools: [TaskAnalysis.Tool], languages: [String], warnings: [String]
    ) -> TaskAnalysis {
        var setup: [String] = []
        var warnings = warnings
        var profile = SandboxProfile.generic
        let network: [String] = []
        var image: String?
        if isolation != .none {
            let facts = runtime == .container ? context.container : context.tart
            image = runtime == .container ? facts?.image : nil
            profile = xcode ? .xcode : (tools.contains { Self.nodeCommands.contains($0.command) } ? .node : .generic)
            // A VM cannot enforce a host list, so a proposed VM task states none. A sandboxed task's hosts are the
            // user's to add: the analysis only fills `network:` where the run needs a host it can name.
            if let baked = facts?.bakedTools {
                let missing = tools.compactMap(\.spec).filter { !baked.contains(Self.root(of: $0)) }
                if !missing.isEmpty {
                    setup.append("kinhin-toolchain install \(missing.joined(separator: " ")) || exit 1")
                }
            } else {
                warnings.append(
                    "kinhin could not read config.yaml, so it does not know what the image bakes. The check shows "
                        + "which tools are missing.")
            }
            if xcode {
                warnings.append(
                    "This needs full Xcode: prepare the image from a base that includes it, such as "
                        + XcodeDetector.recommendedImage + ".")
            }
        }
        let fullRun = setup.isEmpty ? run : (setup + [run]).joined(separator: "\n")
        // NSRegularExpression init cannot fail for a literal pattern; the optional keeps the call total.
        let placeholderPattern = try? NSRegularExpression(pattern: "\\$\\{?[A-Z_][A-Z0-9_]*\\}?", options: [])
        let range = NSRange(fullRun.startIndex..., in: fullRun)
        if let matches = placeholderPattern?.matches(in: fullRun, range: range), !matches.isEmpty {
            let names = Set(
                matches.compactMap { match in
                    Range(match.range, in: fullRun).map { String(fullRun[$0]) }
                })
            let nameList = names.sorted().joined(separator: ", ")
            warnings.append(
                "The run references environment variables (\(nameList)). "
                    + "A runner VM does not inherit this Mac's environment: put non-sensitive values in env: and "
                    + "secrets in secrets:, read as $KINHIN_SECRETS_DIR/NAME.")
        }
        return TaskAnalysis(
            source: source.url.path, name: source.suggestedName, run: fullRun, runtime: runtime, image: image,
            isolation: isolation, profile: profile, network: network, timeout: Self.defaultTimeout,
            languages: languages, tools: tools, warnings: warnings)
    }

    /// Which runtime the task runs on: Xcode and Swift need macOS, other languages take the container when the
    /// config has one, and anything unknown stays on macOS.
    func runtime(xcode: Bool, isolation: TaskIsolation) -> TaskRuntimeKind {
        guard isolation != .none else { return .tart }
        guard !xcode else { return .tart }
        guard let container = context.container else { return .tart }
        return container.runtime
    }

    static let nodeCommands: Set<String> = ["node", "npm", "npx", "pnpm", "yarn", "bun", "deno", "tsc", "eslint"]

    // MARK: - The folder's command

    /// The first build or test command the folder's own files suggest.
    static func command(in folder: URL) -> (command: String, found: Bool) {
        let checks: [(file: String, command: String)] = [
            ("Package.swift", "swift test"),
            ("pnpm-lock.yaml", "pnpm install --frozen-lockfile && pnpm test"),
            ("package.json", "npm ci && npm test"),
            ("go.mod", "go test ./..."),
            ("Cargo.toml", "cargo test"),
            ("pyproject.toml", "python -m pytest"),
            ("requirements.txt", "python -m pytest"),
            ("Gemfile", "bundle install && bundle exec rake"),
            ("gradlew", "./gradlew test"),
            ("pom.xml", "mvn test"),
            ("build.gradle.kts", "gradle test"),
            ("mix.exs", "mix test"),
            ("pubspec.yaml", "flutter test"),
            ("Makefile", "make test"),
        ]
        for check in checks
        where FileManager.default.fileExists(atPath: folder.appendingPathComponent(check.file).path) {
            return (check.command, true)
        }
        return ("true", false)
    }

    // MARK: - Tools

    static func root(of spec: String) -> String {
        guard let at = spec.firstIndex(of: "@") else { return spec }
        return String(spec[..<at])
    }

    static func tools(fromSpecs specs: [String], source: String) -> [TaskAnalysis.Tool] {
        var tools: [TaskAnalysis.Tool] = []
        var seen: Set<String> = []
        for spec in specs {
            guard let entry = ToolchainCatalog.tool(id: root(of: spec)) else { continue }
            let name = command(ofEntry: entry)
            guard seen.insert(name).inserted else { continue }
            tools.append(
                TaskAnalysis.Tool(
                    command: name, spec: spec, verify: entry.verify.isEmpty ? nil : entry.verify, source: source))
        }
        return tools
    }

    /// The tool a script command needs, when the catalog provides it. An entry with no `defaultSpec` (a Homebrew or
    /// gem formula, which takes no `@version`) gets no spec: there is nothing to install from the catalog.
    static func catalogTool(command name: String, source: String) -> TaskAnalysis.Tool? {
        func tool(from entry: ToolchainEntry) -> TaskAnalysis.Tool {
            TaskAnalysis.Tool(
                command: name, spec: entry.defaultSpec.isEmpty ? nil : entry.defaultSpec,
                verify: entry.verify.isEmpty ? nil : entry.verify, source: source)
        }
        if let alias = catalogAliases[name], let entry = ToolchainCatalog.tool(id: alias) {
            return tool(from: entry)
        }
        for entry in ToolchainCatalog.tools where entry.verify.isEmpty == false {
            guard command(ofEntry: entry) == name || entry.id == name else { continue }
            return tool(from: entry)
        }
        return nil
    }

    static func command(ofEntry entry: ToolchainEntry) -> String {
        entry.verify.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? entry.id
    }

    /// Commands that are not a catalog tool of their own, and the catalog id that provides them. A command whose
    /// catalog entry checks it itself (`go version`, `tsc --version`) needs no entry here.
    static let catalogAliases: [String: String] = [
        "npm": "node", "npx": "node", "corepack": "node", "tsx": "node",
        "cargo": "rust", "rustc": "rust", "rustup": "rust",
        "python3": "python", "pip": "python", "pip3": "python", "pytest": "python",
        "bundle": "ruby", "rake": "ruby", "gem": "ruby",
        "mvn": "maven", "xcodebuild": "swift", "flutter": "dart",
    ]

    static let languagesByTool: [String: String] = [
        "node": "JavaScript", "npm": "JavaScript", "pnpm": "JavaScript", "yarn": "JavaScript",
        "deno": "TypeScript", "bun": "JavaScript", "tsc": "TypeScript",
        "python": "Python", "go": "Go", "cargo": "Rust", "ruby": "Ruby", "java": "Java", "swift": "Swift",
        "kotlin": "Kotlin", "php": "PHP", "dotnet": "C#", "dart": "Dart", "elixir": "Elixir", "lua": "Lua",
        "terraform": "Terraform", "scala": "Scala", "clojure": "Clojure", "zig": "Zig", "julia": "Julia",
        "xcodebuild": "Swift",
    ]

    /// Languages a tool list implies, in catalog order.
    static func languages(from tools: [TaskAnalysis.Tool]) -> [String] {
        var languages: [String] = []
        for tool in tools {
            guard let language = languagesByTool[tool.command], !languages.contains(language) else { continue }
            languages.append(language)
        }
        return languages
    }

    static func quoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
