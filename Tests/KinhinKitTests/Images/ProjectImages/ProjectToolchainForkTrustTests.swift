import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// End to end through `ProjectToolchainSource`: an untrusted job (a fork's PR, or one whose origin the forge does
/// not reveal) never has its own branch's `.kinhin` file fetched or honored, and never shares the host cache.
final class ProjectToolchainForkTrustTests: XCTestCase {
    private let baseFile = Data("toolchains:\n  specs: [go@1.22.5]\n".utf8)
    private let forkFile = Data("toolchains:\n  specs: [node@22]\n".utf8)

    private func project() -> KinhinConfig.ProjectConfig {
        KinhinConfig.ProjectConfig(pattern: "acme/api", repoFile: true, shareCache: true)
    }

    private func forge() -> FakeGitHub {
        let github = FakeGitHub()
        github.projectFiles["acme/api@default"] = baseFile
        github.projectFiles["acme/api@pr-sha"] = forkFile
        github.projectFiles["acme/api@feature/x"] = forkFile
        return github
    }

    private func job(isFork: Bool, forkKnown: Bool) -> ForgeJob {
        ForgeJob(
            name: "j", runnerName: nil, repository: "acme/api", ref: "feature/x", sha: "pr-sha", isFork: isFork,
            forkKnown: forkKnown)
    }

    func testKnownForkUsesDefaultBranchFileAndNoSharedCache() async {
        let github = forge()
        let result = await ProjectToolchainSource().resolve(
            job: job(isFork: true, forkKnown: true), forge: github, projects: [project()])
        XCTAssertEqual(github.projectFileCalls, ["acme/api@default"])
        XCTAssertEqual(result.source, .repoFile)
        XCTAssertEqual(result.toolchains?.specs, ["go@1.22.5"])
        XCTAssertFalse(result.shareCache)
    }

    func testUnknownOriginIsTreatedAsAFork() async {
        let github = forge()
        let result = await ProjectToolchainSource().resolve(
            job: job(isFork: false, forkKnown: false), forge: github, projects: [project()])
        XCTAssertEqual(github.projectFileCalls, ["acme/api@default"], "an unknown origin never reads its own sha")
        XCTAssertEqual(result.toolchains?.specs, ["go@1.22.5"])
        XCTAssertFalse(result.shareCache)
    }

    func testKnownNonForkReadsItsOwnShaAndSharesTheCache() async {
        let github = forge()
        let result = await ProjectToolchainSource().resolve(
            job: job(isFork: false, forkKnown: true), forge: github, projects: [project()])
        XCTAssertEqual(github.projectFileCalls, ["acme/api@pr-sha"])
        XCTAssertEqual(result.toolchains?.specs, ["node@22"])
        XCTAssertTrue(result.shareCache)
    }

    func testForkDoesNotPoisonTheTrustedCacheEntry() async {
        let github = forge()
        let source = ProjectToolchainSource()
        _ = await source.resolve(job: job(isFork: true, forkKnown: true), forge: github, projects: [project()])
        let trusted = await source.resolve(
            job: job(isFork: false, forkKnown: true), forge: github, projects: [project()])
        XCTAssertEqual(trusted.toolchains?.specs, ["node@22"], "a trusted job still reads its own sha")
        XCTAssertEqual(github.projectFileCalls, ["acme/api@default", "acme/api@pr-sha"])
    }

    func testForkAndBaseJobImageKeys() async throws {
        // Same toolchains, different cache policy: a fork's image (no shared cache) must not be the image a
        // trusted job with a shared cache uses, or the fork's build would write into the host cache's image.
        let github = forge()
        let source = ProjectToolchainSource()
        let fork = await source.resolve(job: job(isFork: true, forkKnown: true), forge: github, projects: [project()])
        // Point the trusted job at the same file so only the trust level differs.
        github.projectFiles["acme/api@pr-sha"] = baseFile
        let base = await source.resolve(job: job(isFork: false, forkKnown: true), forge: github, projects: [project()])
        let forkToolchains = try XCTUnwrap(fork.toolchains)
        let baseToolchains = try XCTUnwrap(base.toolchains)
        XCTAssertEqual(forkToolchains, baseToolchains)
        let forkKey = ToolchainImageKey.make(
            toolchains: forkToolchains, base: "b", platform: .macOS, cacheRepository: fork.cacheRepository)
        let baseKey = ToolchainImageKey.make(
            toolchains: baseToolchains, base: "b", platform: .macOS, cacheRepository: base.cacheRepository)
        XCTAssertNotEqual(forkKey, baseKey, "shared-cache and no-cache images must not collide")
        // And a base job that does not share a cache intentionally uses the same image as a fork.
        XCTAssertEqual(
            forkKey,
            ToolchainImageKey.make(toolchains: baseToolchains, base: "b", platform: .macOS))
    }
}
