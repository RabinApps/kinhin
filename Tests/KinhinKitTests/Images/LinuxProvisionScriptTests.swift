import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// The user provision script on the Linux bakes: Docker runs it in the scratch container after the agents and
/// toolchains, Apple container adds it as a last `RUN` layer. Both validate it before any slow work, and a failure
/// leaves the previous image intact.
final class LinuxProvisionScriptTests: XCTestCase {
    private var scratch: URL!
    private let versions = RunnerVersionResolver.Versions(github: "1", gitea: "1")

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-linux-provision-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func writeScript(_ content: String) throws -> String {
        let url = scratch.appendingPathComponent("provision-\(UUID().uuidString).sh")
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func options(script: String?) -> LinuxImageOptions {
        LinuxImageOptions(
            image: "ubuntu:24.04", target: "out-image", storedTokens: [.github], provisionScriptPath: script)
    }

    // MARK: - Docker

    func testDockerRunsTheScriptAfterTheAgentsAndBeforeTheCommit() async throws {
        let content = "#!/bin/bash\napt-get install -y wget\n"
        let shell = FakeShell()
        _ = try await DockerImagePreparer(shell: shell).prepare(
            options(script: try writeScript(content)), versions: versions)

        let bashExecs = shell.calls.filter { $0.contains("exec") && $0.contains("/bin/bash") }
        XCTAssertEqual(bashExecs.count, 2, "agent install, then the user script: \(shell.calls)")
        let wrapper = try XCTUnwrap(bashExecs.last?.last)
        XCTAssertTrue(wrapper.contains("bash /tmp/kinhin-provision.sh"), wrapper)
        let payload = try XCTUnwrap(
            wrapper.split(separator: " ").compactMap { Data(base64Encoded: String($0)) }.first
                .flatMap { String(data: $0, encoding: .utf8) })
        XCTAssertEqual(payload, content, "the script reaches the container verbatim")
        let exec = try XCTUnwrap(bashExecs.last)
        XCTAssertEqual(exec.firstIndex(of: "<stdin>"), exec.count - 2, "the wrapper is fed on stdin")
        XCTAssertFalse(
            exec.dropLast(2).contains { $0.contains("kinhin-provision.sh") }, "never an argv element: \(exec)")
        XCTAssertTrue(exec.contains("-i"), "exec keeps stdin open")
        let execIdx = try XCTUnwrap(shell.calls.lastIndex { $0.contains("exec") && $0.contains("/bin/bash") })
        let commitIdx = try XCTUnwrap(shell.calls.firstIndex { $0.contains("commit") })
        XCTAssertLessThan(execIdx, commitIdx)
    }

    func testDockerWithoutAScriptRunsOnlyTheAgentInstall() async throws {
        let shell = FakeShell()
        _ = try await DockerImagePreparer(shell: shell).prepare(options(script: nil), versions: versions)
        XCTAssertEqual(shell.calls.filter { $0.contains("exec") && $0.contains("/bin/bash") }.count, 1)
    }

    func testDockerMissingScriptFailsBeforeAnythingStarts() async throws {
        let shell = FakeShell()
        do {
            _ = try await DockerImagePreparer(shell: shell).prepare(
                options(script: scratch.appendingPathComponent("nope.sh").path), versions: versions)
            XCTFail("expected the bake to fail")
        } catch ImageError.provisionScriptUnreadable {
            XCTAssertTrue(shell.calls.isEmpty, "no container was started: \(shell.calls)")
        }
    }

    func testDockerScriptFailureAbortsBeforeCommitAndRemovesTheScratch() async throws {
        // run, ready-probe, apt probe, agent exec succeed; the user script exec fails.
        let shell = FakeShell()
        shell.responses = [
            ShellResult(exitCode: 0, stdout: "", stderr: ""),
            ShellResult(exitCode: 0, stdout: "", stderr: ""),
            ShellResult(exitCode: 0, stdout: "", stderr: ""),
            ShellResult(exitCode: 0, stdout: "", stderr: ""),
            ShellResult(exitCode: 1, stdout: "", stderr: "boom"),
        ]
        do {
            _ = try await DockerImagePreparer(shell: shell).prepare(
                options(script: try writeScript("exit 1")), versions: versions)
            XCTFail("expected the bake to fail")
        } catch ImageError.containerProvisioningFailed(let why) {
            XCTAssertTrue(why.contains("user provision script failed"), why)
        }
        XCTAssertFalse(shell.calls.contains { $0.contains("commit") }, "a failed script must not commit")
        XCTAssertTrue(shell.calls.contains { $0.contains("rm") && $0.contains("--force") }, "scratch removed")
    }

    // MARK: - Apple container

    func testContainerAddsTheScriptAsTheLastRunLayer() async throws {
        let content = "apt-get install -y wget\n"
        let shell = BuildContextCapturingShell()
        var opts = options(script: try writeScript(content))
        opts.toolchains = KinhinConfig.ToolchainsConfig(specs: ["node@22"])
        _ = try await ContainerImagePreparer(shell: shell).prepare(opts, versions: versions)

        let build = try XCTUnwrap(shell.builds.first)
        let toolchains = try XCTUnwrap(build.dockerfile.range(of: "toolchains.sh"))
        let provision = try XCTUnwrap(build.dockerfile.range(of: "provision.sh"))
        XCTAssertLessThan(toolchains.lowerBound, provision.lowerBound, "after the managed toolchains")
        XCTAssertTrue(build.dockerfile.hasSuffix("/kinhin-bake/provision.sh\"]\n"), build.dockerfile)
        XCTAssertEqual(build.scripts["provision.sh"], content, "written verbatim into the bind-mounted dir")
    }

    func testContainerWithoutAScriptHasNoProvisionLayer() async throws {
        let shell = BuildContextCapturingShell()
        _ = try await ContainerImagePreparer(shell: shell).prepare(options(script: nil), versions: versions)
        let build = try XCTUnwrap(shell.builds.first)
        XCTAssertFalse(build.dockerfile.contains("provision.sh"))
        XCTAssertNil(build.scripts["provision.sh"])
    }

    func testContainerMissingScriptFailsBeforeTheBuild() async throws {
        let shell = BuildContextCapturingShell()
        do {
            _ = try await ContainerImagePreparer(shell: shell).prepare(
                options(script: scratch.appendingPathComponent("nope.sh").path), versions: versions)
            XCTFail("expected the bake to fail")
        } catch ImageError.provisionScriptUnreadable {
            XCTAssertTrue(shell.builds.isEmpty)
        }
    }

    func testAFailingProvisionStepIsNotReportedAsTheToolchainStep() async throws {
        // The build log lists the earlier, completed toolchains step before the failing provision step.
        let shell = FailingBuildShell(
            stderr: "[6/7] RUN /kinhin-bake/toolchains.sh DONE\n[7/7] RUN /kinhin-bake/provision.sh\nboom")
        var opts = options(script: try writeScript("exit 1"))
        opts.toolchains = KinhinConfig.ToolchainsConfig(specs: ["node@22"])
        do {
            _ = try await ContainerImagePreparer(shell: shell).prepare(opts, versions: versions)
            XCTFail("expected the build to fail")
        } catch ImageError.containerProvisioningFailed(let why) {
            XCTAssertTrue(why.hasPrefix("user provision script failed"), why)
        }
    }

    func testAFailingToolchainStepStillReportsTheToolchainStep() async throws {
        let shell = FailingBuildShell(stderr: "[6/7] RUN /kinhin-bake/toolchains.sh\nboom")
        var opts = options(script: try writeScript("exit 1"))
        opts.toolchains = KinhinConfig.ToolchainsConfig(specs: ["node@22"])
        do {
            _ = try await ContainerImagePreparer(shell: shell).prepare(opts, versions: versions)
            XCTFail("expected the build to fail")
        } catch ImageError.containerProvisioningFailed(let why) {
            XCTAssertTrue(why.hasPrefix("managed toolchain install failed"), why)
        }
    }

    func testABlankScriptOverrideIsRejectedNotTreatedAsNoScript() async throws {
        for blank in ["", "   "] {
            let shell = FakeShell()
            do {
                _ = try await DockerImagePreparer(shell: shell).prepare(options(script: blank), versions: versions)
                XCTFail("expected a blank --provision-script to fail")
            } catch ImageError.provisionScriptUnreadable(_, let reason) {
                XCTAssertEqual(reason, "path is empty")
                XCTAssertTrue(shell.calls.isEmpty, "nothing started: \(shell.calls)")
            }
        }
    }

    /// The wrapper reaches the container on stdin, so a script that reads stdin must not eat the cleanup line.
    func testAScriptReadingStdinCannotSwallowTheWrapperCleanup() throws {
        // Run against a test-owned path, never the host's /tmp/kinhin-provision.sh.
        let scriptPath = scratch.appendingPathComponent("kinhin-provision.sh").path
        let wrapper = ImagePreparer.provisionWrapperScript(
            contentBase64: Data("cat >/dev/null\n".utf8).base64EncodedString()
        ).replacingOccurrences(of: "/tmp/kinhin-provision.sh", with: scriptPath)
        XCTAssertTrue(wrapper.contains(scriptPath))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-s"]
        let stdin = Pipe()
        process.standardInput = stdin
        try process.runWithClearSignalMask()
        // A bash that exits before reading gives EPIPE; the test then checks its status and cleanup, not the write.
        _ = signal(SIGPIPE, SIG_IGN)
        try? stdin.fileHandleForWriting.write(contentsOf: Data(wrapper.utf8))
        try stdin.fileHandleForWriting.close()
        process.waitForExit()
        XCTAssertEqual(process.terminationStatus, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scriptPath), "cleanup ran")
    }

    // MARK: - Config keys

    func testRuntimeSectionsTakeTheirOwnProvisionScriptKey() throws {
        let cfg = try ConfigLoader.parse(
            """
            accounts:
              - name: github
                forge: github
                scope: "acme/widgets"
            tart:
              macos:
                provision_script: "~/mac.sh"
              linux:
                provision_script: "~/linux-vm.sh"
            container:
              image: kinhin-ci-linux
              provision_script: "~/container.sh"
            docker:
              image: kinhin-ci-docker
              provision_script: "~/docker.sh"
            """, host: .macOS())
        XCTAssertEqual(cfg.tart.macOSProvisionScript, "~/mac.sh")
        XCTAssertEqual(cfg.tart.linuxProvisionScript, "~/linux-vm.sh")
        XCTAssertEqual(cfg.container?.provisionScript, "~/container.sh")
        XCTAssertEqual(cfg.docker?.provisionScript, "~/docker.sh")
    }

    func testBlankLinuxProvisionScriptKeyIsRejected() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme/widgets"
                docker:
                  image: kinhin-ci-docker
                  provision_script: "  "
                """, host: .macOS()))
    }

    // MARK: - ImageBuildService wiring

    func testTheLinuxBakesUseTheirOwnKeyNeverTheTartScripts() {
        let docker = KinhinConfig.DockerForgeConfig(image: "kinhin-ci", provisionScript: "/tmp/docker.sh")
        XCTAssertEqual(
            ImageBuildService.dockerOptions(docker, base: "ubuntu:24.04", stepTimeout: nil).provisionScriptPath,
            "/tmp/docker.sh")
        let container = KinhinConfig.ContainerConfig(image: "kinhin-ci", provisionScript: "/tmp/container.sh")
        XCTAssertEqual(
            ImageBuildService.containerOptions(container, target: "kinhin-ci", base: "ubuntu:24.04", stepTimeout: nil)
                .provisionScriptPath,
            "/tmp/container.sh")
        XCTAssertEqual(
            ImageBuildService.dockerOptions(docker, base: "ubuntu:24.04", stepTimeout: 5400).stepTimeout, 5400)
        XCTAssertEqual(
            ImageBuildService.containerOptions(
                container, target: "kinhin-ci", base: "ubuntu:24.04", stepTimeout: 5400
            ).stepTimeout, 5400)
        // Sections without their own key bake without a script, whatever the tart: keys say.
        XCTAssertNil(
            ImageBuildService.dockerOptions(.init(image: "kinhin-ci"), base: "ubuntu:24.04", stepTimeout: nil)
                .provisionScriptPath)
        XCTAssertNil(
            ImageBuildService.containerOptions(
                .init(image: "kinhin-ci"), target: "kinhin-ci", base: "ubuntu:24.04", stepTimeout: nil
            )
            .provisionScriptPath)
    }
}

/// Fails every `container build` with the given stderr; everything else succeeds.
private final class FailingBuildShell: ShellRunning, Sendable {
    let stderr: String
    init(stderr: String) { self.stderr = stderr }
    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        if argv.dropFirst().first == "build" { return ShellResult(exitCode: 1, stdout: "", stderr: stderr) }
        return ShellResult(exitCode: 0, stdout: "", stderr: "")
    }
}
