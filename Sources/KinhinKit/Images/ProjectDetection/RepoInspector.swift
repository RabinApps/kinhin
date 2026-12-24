import Foundation

/// One repo of the `projects:` config, inspected: what its files say it needs, and how that compares with the
/// toolchains the config already gives it. Shared by `kinhin toolchains inspect` and the Toolchains page.
public struct RepoInspection: Sendable, Equatable, Identifiable {
    public enum Status: Sendable, Equatable {
        case inspected
        /// Not read, with the reason the user can act on (no token, a forge without a tree API, a failed call).
        case notInspected(String)
    }

    public enum Coverage: Sendable, Equatable {
        /// The repo could not be read, so there is nothing to compare.
        case notInspected
        /// Nothing in the repo's files needs a toolchain kinhin knows about.
        case noRecommendations
        /// Every recommended toolchain is already declared for the repo.
        case covered
        /// At least one recommended toolchain is not declared for the repo yet.
        case missing
    }

    /// "owner/name".
    public let repository: String
    /// The `accounts:` entry that can see the repo; empty when none can.
    public let account: String
    /// The `projects:` pattern that selected the repo.
    public let pattern: String
    public let status: Status
    /// What the repo's files recommend; nil when not inspected.
    public let detection: ToolchainDetection?
    /// Whether the repo has a `.kinhin/config.yml` (or the older `.kinhin.yml`).
    public let hasRepoFile: Bool
    /// The toolchains the config declares for the repo: its `.kinhin/config.yml` when it is honored, else the
    /// `projects:` entry's own `toolchains:`.
    public let declaredSpecs: [String]
    public let declaredStacks: [String]

    public var id: String { repository }

    /// Recommended specs whose tool is not declared yet.
    public var missingSpecs: [String] {
        guard let detection else { return [] }
        let declared = Set(declaredSpecs.map(ToolchainCatalog.rootTool(of:)))
        return detection.specs.filter { !declared.contains(ToolchainCatalog.rootTool(of: $0)) }
    }

    /// Recommended stacks the config does not declare.
    public var missingStacks: [String] {
        guard let detection else { return [] }
        return detection.stacks.filter { !declaredStacks.contains($0) }
    }

    public var coverage: Coverage {
        guard case .inspected = status, let detection else { return .notInspected }
        if detection.isEmpty { return .noRecommendations }
        return missingSpecs.isEmpty && missingStacks.isEmpty ? .covered : .missing
    }

    public init(
        repository: String, account: String, pattern: String, status: Status, detection: ToolchainDetection?,
        hasRepoFile: Bool, declaredSpecs: [String], declaredStacks: [String]
    ) {
        self.repository = repository
        self.account = account
        self.pattern = pattern
        self.status = status
        self.detection = detection
        self.hasRepoFile = hasRepoFile
        self.declaredSpecs = declaredSpecs
        self.declaredStacks = declaredStacks
    }
}

/// The counts the page and `kinhin toolchains inspect` headline.
public struct RepoInspectionSummary: Sendable, Equatable, Codable {
    /// Repos the `projects:` config selects (exact patterns and `owner/*` matches).
    public let repos: Int
    /// Distinct owners among those repos.
    public let owners: Int
    public let withRepoFile: Int
    public let withRecommendations: Int
    public let covered: Int
    public let missing: Int
    public let notInspected: Int

    public init(
        repos: Int, owners: Int, withRepoFile: Int, withRecommendations: Int, covered: Int, missing: Int,
        notInspected: Int
    ) {
        self.repos = repos
        self.owners = owners
        self.withRepoFile = withRepoFile
        self.withRecommendations = withRecommendations
        self.covered = covered
        self.missing = missing
        self.notInspected = notInspected
    }
}

public struct RepoInspectionReport: Sendable, Equatable {
    public let repos: [RepoInspection]
    public let summary: RepoInspectionSummary

    public init(repos: [RepoInspection]) {
        self.repos = repos
        let owners = Set(repos.map { $0.repository.split(separator: "/").first.map(String.init) ?? "" })
        summary = RepoInspectionSummary(
            repos: repos.count,
            owners: owners.count,
            withRepoFile: repos.filter(\.hasRepoFile).count,
            withRecommendations: repos.filter { $0.coverage == .covered || $0.coverage == .missing }.count,
            covered: repos.filter { $0.coverage == .covered }.count,
            missing: repos.filter { $0.coverage == .missing }.count,
            notInspected: repos.filter { $0.coverage == .notInspected }.count)
    }
}

/// Where the inspection reads a repo from. The live implementation asks the forge; tests pass a fake.
public protocol RepoInspectionSource: Sendable {
    /// The full names ("owner/name") of the repos `account` can see.
    func repositories(account: AccountConfig) async throws -> [String]
    /// Every file path of `repository` at `ref`; nil when the forge cannot list it.
    func paths(account: AccountConfig, repository: String, ref: String?) async throws -> [String]?
    /// The bytes of `path`, or nil when absent.
    func file(account: AccountConfig, repository: String, ref: String?, path: String) async throws -> Data?
}

/// The forge-backed source: each account's token, through its forge's admin client.
public struct LiveRepoInspectionSource: RepoInspectionSource {
    public init() {}

    public func repositories(account: AccountConfig) async throws -> [String] {
        try await admin(account).listScopes().map(\.fullName)
    }

    public func paths(account: AccountConfig, repository: String, ref: String?) async throws -> [String]? {
        try await admin(account).repositoryPaths(repository: repository, ref: ref)
    }

    public func file(account: AccountConfig, repository: String, ref: String?, path: String) async throws -> Data? {
        try await admin(account).repositoryFile(repository: repository, ref: ref, path: path)
    }

    private func admin(_ account: AccountConfig) throws -> any ForgeAdmin {
        guard let token = try KeychainTokenStore.load(forge: account.forge, name: account.name), !token.isEmpty
        else {
            throw RepoInspectionError.noToken(account.name)
        }
        return account.forge.descriptor.makeAdmin(account: account, token: token)
    }
}

public enum RepoInspectionError: Error, LocalizedError, Equatable {
    case noToken(String)

    public var errorDescription: String? {
        switch self {
        case .noToken(let account):
            return "no token is stored for the account \(account)"
        }
    }
}

/// Inspects the repos a `projects:` config selects: lists what each account can see, reads each selected repo's
/// file tree and the few files the toolchain probes need, and runs the same detection as `toolchains detect`.
public struct RepoInspector: Sendable {
    /// The most files read per repo. Each read is one forge call, so the probes' inputs are capped.
    public static let maxFilesPerRepo = 120

    private let source: any RepoInspectionSource

    public init(source: any RepoInspectionSource = LiveRepoInspectionSource()) {
        self.source = source
    }

    /// Inspects every repo the config's `projects:` select. `ref` is the branch or tag to read (nil: each repo's
    /// default branch). A repo that cannot be read is reported as not inspected, never dropped.
    public func inspect(config: KinhinConfig, ref: String? = nil) async -> RepoInspectionReport {
        var rows: [RepoInspection] = []
        var seen: Set<String> = []
        var listingErrors: [String] = []

        for account in config.accounts {
            let visible: [String]
            do {
                visible = try await source.repositories(account: account)
            } catch {
                listingErrors.append("\(account.name): \(error.localizedDescription)")
                continue
            }
            for repository in visible.sorted() where !seen.contains(repository.lowercased()) {
                guard let project = config.projects.first(where: { $0.matches(repository) }) else { continue }
                seen.insert(repository.lowercased())
                rows.append(await inspectRepo(repository, account: account, project: project, ref: ref))
            }
        }

        // A pattern no account could list (an exact repo nobody can see, or an owner/* with no visible repos).
        for project in config.projects where !rows.contains(where: { project.matches($0.repository) }) {
            let reason =
                listingErrors.isEmpty
                ? "no configured account can see a repo matching this pattern"
                : "could not list the repos of the accounts: \(listingErrors.joined(separator: "; "))"
            rows.append(
                RepoInspection(
                    repository: project.pattern, account: "", pattern: project.pattern,
                    status: .notInspected(reason), detection: nil, hasRepoFile: false,
                    declaredSpecs: project.toolchains?.specs ?? [], declaredStacks: project.toolchains?.stacks ?? []))
        }
        return RepoInspectionReport(repos: rows)
    }

    private func inspectRepo(
        _ repository: String, account: AccountConfig, project: KinhinConfig.ProjectConfig, ref: String?
    ) async -> RepoInspection {
        func unread(_ reason: String) -> RepoInspection {
            RepoInspection(
                repository: repository, account: account.name, pattern: project.pattern,
                status: .notInspected(reason), detection: nil, hasRepoFile: false,
                declaredSpecs: project.toolchains?.specs ?? [], declaredStacks: project.toolchains?.stacks ?? [])
        }
        let paths: [String]?
        do {
            paths = try await source.paths(account: account, repository: repository, ref: ref)
        } catch {
            return unread(error.localizedDescription)
        }
        guard let paths else { return unread("the forge cannot list this repo's files in full") }

        let hasRepoFile = ProjectFileLoader.searchPaths.contains { paths.contains($0) }
        var files: [String: Data] = [:]
        for path in Self.wantedPaths(in: paths) {
            // A file that cannot be read is skipped, as detection already skips unreadable local files.
            if let data = try? await source.file(account: account, repository: repository, ref: ref, path: path) {
                files[path] = data
            }
        }
        let reader = SnapshotProjectReader(paths: paths, files: files)
        let detection: ToolchainDetection
        do {
            detection = try ProjectToolchainDetector().detect(reader: reader)
        } catch {
            return unread("detection failed: \(error.localizedDescription)")
        }

        // A honored .kinhin/config.yml declares the repo's toolchains; otherwise the projects: entry does.
        var declared = project.toolchains
        if project.repoFile, let data = files[ProjectFileLoader.preferredFileName] ?? files[ProjectFileLoader.fileName],
            // An unparsable repo file is ignored: the projects: fallback still applies, and the probes already ran.
            let fromRepo = try? ProjectFileLoader.parse(data)
        {
            declared = fromRepo
        }
        return RepoInspection(
            repository: repository, account: account.name, pattern: project.pattern, status: .inspected,
            detection: detection, hasRepoFile: hasRepoFile,
            declaredSpecs: declared?.specs ?? [], declaredStacks: declared?.stacks ?? [])
    }

    /// The paths the toolchain probes read: the manifests and version files at the root, the fixed wrapper and
    /// version-manager files, the Terraform and .NET project files, and the GitHub workflows. Directory listings
    /// come from the tree itself, so they cost nothing.
    static func wantedPaths(in paths: [String]) -> [String] {
        let fixed: Set<String> = [
            ProjectFileLoader.preferredFileName, ProjectFileLoader.fileName,
            "gradle/wrapper/gradle-wrapper.properties", ".mvn/wrapper/maven-wrapper.properties",
            ".fvm/fvm_config.json", "pom.xml", "mix.exs", "Cargo.toml", "Pipfile", "runtime.txt", ".fvmrc",
            "pubspec.yaml", "go.mod", "Package.swift", "pyproject.toml", "Gemfile", "composer.json", "package.json",
            ".tool-versions", ".xcode-version",
        ]
        var wanted: [String] = []
        for path in paths {
            let name = path.split(separator: "/").last.map(String.init) ?? path
            let isRoot = !path.contains("/")
            let isWorkflow = path.hasPrefix(".github/workflows/") && (name.hasSuffix(".yml") || name.hasSuffix(".yaml"))
            let isProjectFile = name.hasSuffix(".csproj") || name.hasSuffix(".fsproj") || name.hasSuffix(".sln")
            let isRootTerraform = isRoot && name.hasSuffix(".tf")
            if fixed.contains(path) || isWorkflow || isProjectFile || isRootTerraform {
                wanted.append(path)
            }
        }
        return Array(wanted.prefix(maxFilesPerRepo))
    }
}

/// A `ProjectFileReading` over a repo's file tree and the bytes fetched for it: listings come from the paths,
/// reads from the fetched files.
struct SnapshotProjectReader: ProjectFileReading {
    let paths: [String]
    let files: [String: Data]

    func read(_ path: String) throws -> Data? { files[path] }

    func list(_ directory: String) throws -> [String] {
        let prefix = directory.isEmpty ? "" : directory + "/"
        var names: Set<String> = []
        for path in paths where path.hasPrefix(prefix) {
            if let first = path.dropFirst(prefix.count).split(separator: "/").first {
                names.insert(String(first))
            }
        }
        return names.sorted()
    }
}
