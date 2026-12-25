import XCTest

@testable import KinhinKit

private func utf8(_ string: String) -> Data { Data(string.utf8) }

final class RepoInspectorTests: XCTestCase {
    private enum FakeError: Error { case unreachable }

    /// Repos per account, each repo's file tree, and the bytes of its files. A repo with no tree throws; a repo in
    /// `unlistable` has a tree the forge cannot list in full (nil).
    private struct FakeSource: RepoInspectionSource {
        var visible: [String: [String]] = [:]
        var trees: [String: [String]] = [:]
        var files: [String: [String: Data]] = [:]
        var unlistable: Set<String> = []
        var failingAccounts: Set<String> = []

        func repositories(account: AccountConfig) async throws -> [String] {
            if failingAccounts.contains(account.name) { throw FakeError.unreachable }
            return visible[account.name] ?? []
        }

        func paths(account: AccountConfig, repository: String, ref: String?) async throws -> [String]? {
            if unlistable.contains(repository) { return nil }
            guard let tree = trees[repository] else { throw FakeError.unreachable }
            return tree
        }

        func file(account: AccountConfig, repository: String, ref: String?, path: String) async throws -> Data? {
            files[repository]?[path]
        }
    }

    private let github = AccountConfig(name: "github", forge: .github, scope: "acme/*")

    private func config(
        projects: [KinhinConfig.ProjectConfig], accounts: [AccountConfig]? = nil
    ) -> KinhinConfig {
        var cfg = KinhinConfig.default
        cfg.accounts = accounts ?? [github]
        cfg.projects = projects
        return cfg
    }

    private let nodePackage = utf8(#"{"engines":{"node":"^20.1"}}"#)

    func testDeclaredToolchainCoversTheRepo() async throws {
        let source = FakeSource(
            visible: ["github": ["acme/api"]], trees: ["acme/api": ["package.json"]],
            files: ["acme/api": ["package.json": nodePackage]])
        let report = await RepoInspector(source: source).inspect(
            config: config(projects: [
                KinhinConfig.ProjectConfig(
                    pattern: "acme/api", toolchains: KinhinConfig.ToolchainsConfig(specs: ["node@20"]))
            ]))
        let repo = try XCTUnwrap(report.repos.first)
        XCTAssertEqual(repo.repository, "acme/api")
        XCTAssertEqual(repo.detection?.specs, ["node@20"])
        XCTAssertEqual(repo.coverage, .covered)
        XCTAssertEqual(report.summary.covered, 1)
        XCTAssertEqual(report.summary.withRecommendations, 1)
    }

    func testUndeclaredToolIsReportedMissing() async throws {
        let source = FakeSource(
            visible: ["github": ["acme/api"]], trees: ["acme/api": ["package.json"]],
            files: ["acme/api": ["package.json": nodePackage]])
        let report = await RepoInspector(source: source).inspect(
            config: config(projects: [
                KinhinConfig.ProjectConfig(
                    pattern: "acme/api", toolchains: KinhinConfig.ToolchainsConfig(specs: ["go@1.22"]))
            ]))
        let repo = try XCTUnwrap(report.repos.first)
        XCTAssertEqual(repo.missingSpecs, ["node@20"])
        XCTAssertEqual(repo.coverage, .missing)
        XCTAssertEqual(report.summary.missing, 1)
    }

    func testOwnerWildcardSelectsOnlyMatchingRepos() async throws {
        let source = FakeSource(
            visible: ["github": ["acme/api", "acme/web", "other/x"]],
            trees: ["acme/api": [], "acme/web": [], "other/x": []])
        let report = await RepoInspector(source: source).inspect(
            config: config(projects: [KinhinConfig.ProjectConfig(pattern: "acme/*")]))
        XCTAssertEqual(report.repos.map(\.repository), ["acme/api", "acme/web"])
        XCTAssertEqual(report.summary.repos, 2)
        XCTAssertEqual(report.summary.owners, 1)
        XCTAssertEqual(report.repos.map(\.coverage), [.noRecommendations, .noRecommendations])
    }

    func testRepoFileOverridesTheProjectsFallback() async throws {
        let repoFile = utf8("toolchains:\n  specs: [\"node@20\"]\n")
        let source = FakeSource(
            visible: ["github": ["acme/api"]],
            trees: ["acme/api": ["package.json", ".kinhin/config.yml"]],
            files: ["acme/api": ["package.json": nodePackage, ".kinhin/config.yml": repoFile]])
        let report = await RepoInspector(source: source).inspect(
            config: config(projects: [
                KinhinConfig.ProjectConfig(
                    pattern: "acme/api", repoFile: true, toolchains: KinhinConfig.ToolchainsConfig(specs: ["go@1.22"]))
            ]))
        let repo = try XCTUnwrap(report.repos.first)
        XCTAssertTrue(repo.hasRepoFile)
        XCTAssertEqual(repo.declaredSpecs, ["node@20"])
        XCTAssertEqual(repo.coverage, .covered)
    }

    func testUnlistableTreeIsNotInspected() async throws {
        let source = FakeSource(
            visible: ["github": ["acme/api"]], trees: ["acme/api": []], unlistable: ["acme/api"])
        let report = await RepoInspector(source: source).inspect(
            config: config(projects: [KinhinConfig.ProjectConfig(pattern: "acme/api")]))
        let repo = try XCTUnwrap(report.repos.first)
        XCTAssertEqual(repo.coverage, .notInspected)
        XCTAssertEqual(report.summary.notInspected, 1)
        XCTAssertEqual(repo.status, .notInspected("the forge cannot list this repo's files in full"))
    }

    func testAccountThatCannotListIsReportedNotDropped() async throws {
        let source = FakeSource(failingAccounts: ["github"])
        let report = await RepoInspector(source: source).inspect(
            config: config(projects: [KinhinConfig.ProjectConfig(pattern: "acme/api")]))
        let repo = try XCTUnwrap(report.repos.first)
        XCTAssertEqual(repo.repository, "acme/api")
        XCTAssertEqual(repo.coverage, .notInspected)
        guard case .notInspected(let reason) = repo.status else { return XCTFail("expected not inspected") }
        XCTAssertTrue(reason.hasPrefix("could not list the repos of the accounts: github:"))
    }

    func testPatternNoAccountCanSeeIsReported() async throws {
        let report = await RepoInspector(source: FakeSource()).inspect(
            config: config(projects: [KinhinConfig.ProjectConfig(pattern: "acme/api")]))
        let repo = try XCTUnwrap(report.repos.first)
        XCTAssertEqual(repo.status, .notInspected("no configured account can see a repo matching this pattern"))
    }

    func testWantedPathsKeepsProbeInputsOnly() {
        let wanted = RepoInspector.wantedPaths(in: [
            "package.json", "src/index.ts", ".github/workflows/ci.yml", "app/Web.csproj", "infra/main.tf",
            "gradle/wrapper/gradle-wrapper.properties", ".kinhin/config.yml",
        ])
        XCTAssertEqual(
            wanted,
            [
                "package.json", ".github/workflows/ci.yml", "app/Web.csproj",
                "gradle/wrapper/gradle-wrapper.properties", ".kinhin/config.yml",
            ])
    }

    func testSnapshotListsDirectoriesFromPaths() throws {
        let reader = SnapshotProjectReader(paths: ["App/App.xcodeproj/project.pbxproj", "README.md"], files: [:])
        XCTAssertEqual(try reader.list(""), ["App", "README.md"])
        XCTAssertEqual(try reader.list("App"), ["App.xcodeproj"])
        XCTAssertEqual(try reader.list("missing"), [])
    }
}
