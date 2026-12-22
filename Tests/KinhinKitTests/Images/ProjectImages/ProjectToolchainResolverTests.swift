import XCTest

@testable import KinhinKit

final class ProjectToolchainResolverTests: XCTestCase {
    private let file = Data("toolchains:\n  specs: [go@1.22.5]\n".utf8)

    func testNoProjectsMeansGlobal() {
        let result = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: [], repoFile: file)
        XCTAssertEqual(result, .global)
    }

    func testRepoFileHonoredOnlyWhenProjectOptsIn() {
        let off = [KinhinConfig.ProjectConfig(pattern: "acme/api")]
        XCTAssertEqual(
            ProjectToolchainResolver.resolve(repository: "acme/api", server: "github", projects: off, repoFile: file)
                .source, .global)
        let on = [KinhinConfig.ProjectConfig(pattern: "acme/api", repoFile: true)]
        let result = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: on, repoFile: file)
        XCTAssertEqual(result.source, .repoFile)
        XCTAssertEqual(result.toolchains?.specs, ["go@1.22.5"])
    }

    func testForkResolvesTheSuppliedFileButNeverSharesTheHostCache() {
        // The caller passes the base repo's default-branch file for a fork (never the fork's own), so the resolver
        // honors what it is given; the one thing a fork must not get is the shared host cache.
        let on = [KinhinConfig.ProjectConfig(pattern: "acme/api", repoFile: true, shareCache: true)]
        let result = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: on, repoFile: file, isFork: true)
        XCTAssertEqual(result.source, .repoFile)
        XCTAssertEqual(result.toolchains?.specs, ["go@1.22.5"])
        XCTAssertFalse(result.shareCache, "a fork must not mount the host cache")
        let trusted = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: on, repoFile: file, isFork: false)
        XCTAssertTrue(trusted.shareCache, "control: the same project shares its cache for a trusted job")
    }

    func testForkNeverSharesCacheOnTheFallbackPaths() {
        var fallback = KinhinConfig.ToolchainsConfig()
        fallback.specs = ["node@20"]
        let projects = [
            KinhinConfig.ProjectConfig(pattern: "acme/api", repoFile: true, toolchains: fallback, shareCache: true)
        ]
        // No file: the project's fallback toolchains, cache still off.
        let absent = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: projects, repoFile: nil, isFork: true)
        XCTAssertEqual(absent.source, .project(pattern: "acme/api"))
        XCTAssertFalse(absent.shareCache)
        // A bad file: the fallback plus a warning, cache still off.
        let bad = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: projects, repoFile: Data("brew: [x]\n".utf8),
            isFork: true)
        XCTAssertEqual(bad.source, .project(pattern: "acme/api"))
        XCTAssertNotNil(bad.warning)
        XCTAssertFalse(bad.shareCache)
    }

    func testBadRepoFileFallsBackToProjectToolchainsWithWarning() {
        var fallback = KinhinConfig.ToolchainsConfig()
        fallback.specs = ["node@20"]
        let projects = [KinhinConfig.ProjectConfig(pattern: "acme/*", repoFile: true, toolchains: fallback)]
        let result = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: projects, repoFile: Data("brew: [x]\n".utf8))
        XCTAssertEqual(result.source, .project(pattern: "acme/*"))
        XCTAssertEqual(result.toolchains?.specs, ["node@20"])
        XCTAssertNotNil(result.warning)
    }

    func testAbsentRepoFileUsesProjectFallback() {
        var fallback = KinhinConfig.ToolchainsConfig()
        fallback.specs = ["node@20"]
        let projects = [KinhinConfig.ProjectConfig(pattern: "acme/api", repoFile: true, toolchains: fallback)]
        let result = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: projects, repoFile: nil)
        XCTAssertEqual(result.source, .project(pattern: "acme/api"))
        XCTAssertNil(result.warning)
    }

    func testExactPatternBeatsOwnerWildcard() {
        let projects = [
            KinhinConfig.ProjectConfig(pattern: "acme/*", shareCache: true),
            KinhinConfig.ProjectConfig(pattern: "acme/api", shareCache: false),
        ]
        XCTAssertEqual(ProjectToolchainResolver.project(for: "acme/api", in: projects)?.pattern, "acme/api")
    }

    func testShareCacheDefaultsOff() {
        // Without an explicit share_cache toggle the code path starts from nil
        // (inherit global) rather than a per-project false.
        let on = [KinhinConfig.ProjectConfig(pattern: "acme/api", repoFile: true)]
        let result = ProjectToolchainResolver.resolve(
            repository: "acme/api", server: "github", projects: on, repoFile: file)
        XCTAssertFalse(result.shareCache)
    }
}
