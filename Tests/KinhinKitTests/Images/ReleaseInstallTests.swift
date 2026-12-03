import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Release-installed tools (`trimtest`) in the install scripts and the Linux bakes.
final class ReleaseInstallTests: XCTestCase {
    private let checksum = "sha256:" + String(repeating: "ab", count: 32)
    private let versions = RunnerVersionResolver.Versions(github: "1", gitea: "1")

    private func release(
        version: String = "v1.2.3", checksum: String? = nil, baseURL: String? = nil
    ) -> ResolvedRelease {
        ResolvedRelease(
            id: "trimtest", version: version, checksum: checksum, repository: "RabinApps/trimtest", baseURL: baseURL)
    }

    func testAPinnedReleaseIsDownloadedByTagAndVerified() {
        let script = ReleaseInstaller.script(for: release(checksum: checksum))
        XCTAssertTrue(script.contains("releases/download/v1.2.3'/${asset}"), script)
        XCTAssertTrue(script.contains("asset=\"trimtest-${arch}-${platform}.tar.gz\""), script)
        XCTAssertTrue(script.contains("tar -xzf"), script)
        XCTAssertTrue(script.contains(String(repeating: "ab", count: 32)), script)
        XCTAssertTrue(script.contains("/usr/local/bin/trimtest"), script)
    }

    func testLatestIsUnverifiedAndAMirrorIsQuoted() {
        let script = ReleaseInstaller.script(
            for: release(version: "latest", baseURL: "https://mirror.example/$x/releases/"))
        XCTAssertTrue(script.contains("url='https://mirror.example/$x/releases/latest/download'/${asset}"), script)
        XCTAssertTrue(script.contains("not verified"), script)
    }

    func testTheCatalogResolvesTrimtestIntoARelease() {
        let selection = ToolchainCatalog.selection(
            from: .init(specs: ["trimtest@v1.2.3"], releases: ["trimtest": .init(checksum: checksum)]),
            platform: .linux)
        XCTAssertEqual(selection.releases, [release(checksum: checksum)])
        XCTAssertTrue(selection.verifications.contains("trimtest --version"))
    }

    private var toolchains: KinhinConfig.ToolchainsConfig { .init(specs: ["trimtest@latest"]) }

    /// The toolchains step runs before the user script, which can therefore call what it installed.
    func testTheContainerBakeInstallsBeforeTheUserScriptAndRecordsIt() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("release-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let provision = dir.appendingPathComponent("provision.sh")
        try "trimtest --version\n".write(to: provision, atomically: true, encoding: .utf8)
        var options = LinuxImageOptions(
            image: "ubuntu:24.04", target: "out", toolchains: toolchains, storedTokens: [.github])
        options.provisionScriptPath = provision.path
        options.bakedImages = BakedImageStore(directory: dir)

        let shell = BuildContextCapturingShell()
        _ = try await ContainerImagePreparer(shell: shell).prepare(options, versions: versions)

        let build = try XCTUnwrap(shell.builds.first)
        XCTAssertTrue(build.scripts["toolchains.sh"]?.contains("/usr/local/bin/trimtest") ?? false)
        XCTAssertTrue(build.scripts["toolchains.sh"]?.contains("resolve per bake") ?? false, "latest busts the cache")
        let tools = try XCTUnwrap(build.dockerfile.range(of: "toolchains.sh"))
        let user = try XCTUnwrap(build.dockerfile.range(of: "provision.sh"))
        XCTAssertLessThan(tools.lowerBound, user.lowerBound)
        XCTAssertEqual(
            BakedImageStore(directory: dir).record(for: ImageUpdateKey.container("out"))?.toolchains,
            ["trimtest@latest"])
    }

    func testAFailedInstallFailsTheDockerBakeBeforeTheCommit() async {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "/usr/local/bin/trimtest",
                ShellResult(exitCode: 1, stdout: "", stderr: "curl: (22) error: 404"))
        ]
        let options = LinuxImageOptions(
            image: "ubuntu:24.04", target: "out", toolchains: toolchains, storedTokens: [.github])
        do {
            _ = try await DockerImagePreparer(shell: shell).prepare(options, versions: versions)
            XCTFail("a failed release install must fail the bake")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("404"), error.localizedDescription)
        }
        XCTAssertFalse(shell.calls.contains { $0.contains("commit") })
    }

    func testARebakeWithoutToolchainsClearsTheRecordAndADigestKeepsIt() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("baked-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let store = BakedImageStore(directory: dir)
        store.recordToolchains(image: "a", source: "s", toolchains: ["uv"])
        store.recordBake(image: "a", source: "other", digest: "sha256:1")
        XCTAssertEqual(store.record(for: "a")?.toolchains, ["uv"])
        store.recordToolchains(image: "a", source: "s", toolchains: nil)
        XCTAssertNil(store.record(for: "a")?.toolchains)
        XCTAssertEqual(store.record(for: "a")?.current, "sha256:1")
    }

    func testTheInventoryShowsWhatAnImageWasBakedWith() {
        let record = BakedImageRecord(
            image: ImageUpdateKey.docker("ci"), source: "ubuntu:24.04", digests: [], bakedAt: Date(),
            toolchains: ["uv"])
        XCTAssertEqual(
            ImageInventory.bakedToolchains([record], runtime: .docker, name: "ci:latest", wanted: ["ci"]), ["uv"])
        XCTAssertEqual(ImageInventory.bakedToolchains([record], runtime: .docker, name: "ci:latest"), ["uv"])
        XCTAssertNil(ImageInventory.bakedToolchains([record], runtime: .docker, name: "ci:v2"))
    }
}
