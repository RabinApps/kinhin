import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Where trimtest sits in a Linux image bake (`trimtest:` on `container:`, a pool or `docker:`): after the managed
/// toolchains and before the user `provision_script`, which can therefore call it. Both backends are covered — Docker's
/// scratch-container exec pipeline and Apple container's Dockerfile — and a failed install must fail the bake, not ship
/// an image without trimtest. The generated script's own text is `TrimtestInstallerTests`.
final class LinuxTrimtestBakeTests: XCTestCase {
    private let checksum = "sha256:" + String(repeating: "ab", count: 32)
    private let versions = RunnerVersionResolver.Versions(github: "1", gitea: "1")

    private var trimtest: KinhinConfig.TrimtestConfig {
        .init(version: "v1.2.3", checksum: checksum)
    }

    /// A user provision script that would fail if it ran before trimtest is installed.
    private func provisionScript() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("provision-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let script = dir.appendingPathComponent("provision.sh")
        try "trimtest --version\n".write(to: script, atomically: true, encoding: .utf8)
        return script
    }

    private func options(toolchains: Bool) throws -> LinuxImageOptions {
        var options = LinuxImageOptions(
            image: "ubuntu:24.04", target: "out",
            toolchains: toolchains ? KinhinConfig.ToolchainsConfig(specs: ["node@22"]) : nil,
            storedTokens: [.github])
        options.trimtest = trimtest
        options.provisionScriptPath = try provisionScript().path
        return options
    }

    // MARK: - Docker

    /// The Docker bake runs one exec per phase; trimtest must be between the toolchains and the user script, and both
    /// before the commit that turns the scratch container into the target image.
    func testTheDockerBakeInstallsTrimtestAfterToolchainsAndBeforeTheUserScript() async throws {
        let shell = FakeShell()
        _ = try await DockerImagePreparer(shell: shell).prepare(try options(toolchains: true), versions: versions)

        let calls = shell.calls.map { $0.joined(separator: " ") }
        let toolchains = try XCTUnwrap(
            calls.firstIndex { $0.contains("mise use --global 'node@22'") },
            "no managed toolchain install: \(calls)")
        let trimtest = try XCTUnwrap(
            calls.firstIndex { $0.contains(KinhinConfig.TrimtestConfig.installPath) },
            "no trimtest install: \(calls)")
        let user = try XCTUnwrap(
            calls.firstIndex { $0.contains("/tmp/kinhin-provision.sh") }, "no user provision script")
        let commit = try XCTUnwrap(calls.firstIndex { $0.contains("commit") && $0.contains("out") })

        XCTAssertLessThan(toolchains, trimtest, "trimtest installs after the managed toolchains: \(calls)")
        XCTAssertLessThan(trimtest, user, "the user script can call trimtest: \(calls)")
        XCTAssertLessThan(user, commit, "everything is baked before the image is committed: \(calls)")
    }

    /// A failed download or checksum must fail the bake at the trimtest step: the error names trimtest, the user script
    /// never runs, nothing is committed and the scratch container is still removed.
    func testAFailedTrimtestInstallFailsTheDockerBake() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: KinhinConfig.TrimtestConfig.installPath,
                ShellResult(exitCode: 1, stdout: "", stderr: "curl: (22) The requested URL returned error: 404"))
        ]

        do {
            _ = try await DockerImagePreparer(shell: shell).prepare(try options(toolchains: false), versions: versions)
            XCTFail("a failed trimtest install must fail the bake")
        } catch let error as ImageError {
            guard case .containerProvisioningFailed(let why) = error else { return XCTFail("wrong error: \(error)") }
            XCTAssertTrue(why.contains("trimtest install failed"), why)
            XCTAssertTrue(why.contains("404"), "the CLI's own reason is carried: \(why)")
        }

        let calls = shell.calls.map { $0.joined(separator: " ") }
        XCTAssertFalse(
            calls.contains { $0.contains("commit") && $0.contains("out") },
            "nothing was committed from a bake without trimtest: \(calls)")
        XCTAssertFalse(
            calls.contains { $0.contains("/tmp/kinhin-provision.sh") },
            "the user script never ran after the failed install: \(calls)")
        XCTAssertTrue(
            calls.contains { $0.contains("rm") && $0.contains("--force") },
            "the scratch container is removed: \(calls)")
    }

    // MARK: - Apple container

    /// The Apple container bake is a Dockerfile, so trimtest must be its own `RUN` step between the toolchains step and
    /// the user script step.
    func testTheContainerBakeInstallsTrimtestAfterToolchainsAndBeforeTheUserScript() async throws {
        let shell = BuildContextCapturingShell()
        _ = try await ContainerImagePreparer(shell: shell).prepare(try options(toolchains: true), versions: versions)

        let build = try XCTUnwrap(shell.builds.first)
        XCTAssertTrue(
            build.scripts["trimtest.sh"]?.contains(KinhinConfig.TrimtestConfig.installPath) ?? false,
            "the trimtest script is in the build context: \(build.scripts.keys)")
        let toolchains = try XCTUnwrap(build.dockerfile.range(of: "toolchains.sh"), build.dockerfile)
        let trimtest = try XCTUnwrap(build.dockerfile.range(of: "trimtest.sh"), build.dockerfile)
        let user = try XCTUnwrap(build.dockerfile.range(of: "provision.sh"), build.dockerfile)

        XCTAssertLessThan(
            toolchains.lowerBound, trimtest.lowerBound,
            "trimtest runs after the managed toolchains: \(build.dockerfile)")
        XCTAssertLessThan(
            trimtest.lowerBound, user.lowerBound,
            "trimtest runs before the user script: \(build.dockerfile)")
    }

    /// A build that fails at the trimtest step is reported as that step's failure, not as a generic build error, and the
    /// bake throws instead of returning the target.
    func testAFailedTrimtestStepFailsTheContainerBuild() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "build",
                ShellResult(
                    exitCode: 1, stdout: "",
                    stderr: "/kinhin-bake/trimtest.sh: exit 1: curl: (22) The requested URL returned error: 404"))
        ]

        let prepared = try options(toolchains: false)
        do {
            _ = try await ContainerImagePreparer(shell: shell).prepare(prepared, versions: versions)
            XCTFail("a build failing at the trimtest step must fail the bake")
        } catch let error as ImageError {
            guard case .containerProvisioningFailed(let why) = error else { return XCTFail("wrong error: \(error)") }
            XCTAssertTrue(why.contains("trimtest install failed"), why)
            XCTAssertTrue(why.contains("404"), "the build's own reason is carried: \(why)")
        }
    }
}
