import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `docker.platform`: opt-in linux/amd64 runners under emulation. arm64 stays
/// the byte-identical default; amd64 flows through config, the container
/// argv, runner labels, the bake, and the checklist, and is always disclosed.
final class DockerPlatformTests: XCTestCase {
    private let bin = "/usr/local/bin/docker"
    private let base =
        "accounts:\n  - name: github\n    forge: github\n    scope: \"acme/widgets\"\nlabels: [self-hosted, macos, arm64]\n"

    /// The platform this host does not run natively: it always runs under emulation here, so the emulation disclosure,
    /// the `--platform` flag and the other architecture's agents apply on every host (arm64 on x86_64, amd64 on arm64).
    private static var emulated: LinuxPlatform { LinuxPlatform.native == .arm64 ? .amd64 : .arm64 }

    // MARK: - Config

    func testPlatformDefaultsToTheNativeArchitecture() throws {
        let cfg = try ConfigLoader.parse(base + "docker:\n  image: ci\n", host: .macOS())
        XCTAssertEqual(cfg.docker?.platform, LinuxPlatform.native)
    }

    func testPlatformParsesAmd64AndBareArchitectures() throws {
        for (raw, expected) in [
            ("linux/amd64", LinuxPlatform.amd64), ("amd64", .amd64), ("x86_64", .amd64), ("linux/arm64", .arm64),
        ] {
            let cfg = try ConfigLoader.parse(base + "docker:\n  image: ci\n  platform: \"\(raw)\"\n", host: .macOS())
            XCTAssertEqual(cfg.docker?.platform, expected, raw)
        }
    }

    func testUnknownPlatformIsRejected() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                base + "docker:\n  image: ci\n  platform: linux/riscv64\n",
                host: .macOS())
        ) {
            XCTAssertTrue("\($0)".contains("docker.platform"), "\($0)")
        }
    }

    func testContainerPlatformIsAccepted() throws {
        // Apple container runs linux/amd64 under Rosetta since #75 step 3 (see ContainerPlatformConfigTests).
        let cfg = try ConfigLoader.parse(base + "container:\n  image: ci\n  platform: linux/amd64\n", host: .macOS())
        XCTAssertEqual(cfg.container?.platform, .amd64)
    }

    func testEditingTheContainerSectionKeepsEveryPlatform() throws {
        let yaml =
            base
            + "container:\n  platform: \"linux/amd64\"\n  pools:\n    x64: { image: ci-x64, labels: [linux] }\n"
            + "    linux: { image: ci, labels: [linux], platform: linux/arm64 }\n"
        let snapshot = try GeneralConfigEditor.snapshot(from: yaml)
        var edited = try XCTUnwrap(snapshot.container)
        edited.cpus = 6
        let rewritten = try GeneralConfigEditor.replace(field: .container(edited), in: yaml)
        let parsed = try ConfigLoader.parse(rewritten, host: .macOS())
        XCTAssertEqual(parsed.container?.platform, .amd64, rewritten)
        XCTAssertEqual(parsed.container?.pools.map(\.platform), [.arm64, .amd64], rewritten)
    }

    func testEditingTheDockerSectionKeepsThePlatform() throws {
        let yaml = base + "docker:\n  image: ci\n  platform: \"linux/amd64\"\n"
        let snapshot = try GeneralConfigEditor.snapshot(from: yaml)
        XCTAssertEqual(snapshot.docker?.platform, "linux/amd64")
        var edited = try XCTUnwrap(snapshot.docker)
        edited.cpus = 6
        let rewritten = try GeneralConfigEditor.replace(field: .docker(edited), in: yaml)
        XCTAssertEqual(try ConfigLoader.parse(rewritten, host: .macOS()).docker?.platform, .amd64, rewritten)
    }

    func testSetDockerPlatformRoundTripsThroughTheFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("platform-\(UUID().uuidString).yaml")
        defer { try? FileManager.default.removeItem(at: url) }
        try (base + "docker:\n  image: ci\n  cpus: 3\n").write(to: url, atomically: true, encoding: .utf8)

        try GeneralConfigEditor.setDockerPlatform(Self.emulated, at: url)
        XCTAssertEqual(try ConfigLoader.load(from: url).docker?.platform, Self.emulated)
        XCTAssertEqual(try ConfigLoader.load(from: url).docker?.cpus, 3, "other keys survive")

        try GeneralConfigEditor.setDockerPlatform(LinuxPlatform.native, at: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(text.contains("platform"), "the native platform is the default and is not written: \(text)")
    }

    // MARK: - Runtime

    func testProvisionPinsTheConfiguredPlatform() async throws {
        for platform in LinuxPlatform.allCases {
            let shell = FakeShell()
            let runtime = DockerRuntime(shell: shell, image: "ci", platform: platform, binPath: bin)
            let route = RepoRoute(repo: "acme/widgets", image: "ci", ephemeral: true, bootTimeout: 30)
            try await runtime.provision(id: "kinhin-x", route: route)
            let argv = try XCTUnwrap(shell.calls.last)
            let idx = try XCTUnwrap(argv.firstIndex(of: "--platform"))
            XCTAssertEqual(argv[idx + 1], platform.rawValue)
        }
    }

    func testAmd64PoolSwapsTheArm64LabelForX64() {
        let fleet = ["self-hosted", "macos", "arm64"]
        XCTAssertEqual(
            RuntimePool.labelsFor(.docker, fleetLabels: fleet, dockerPlatform: .amd64),
            ["self-hosted", "kinhin-docker", "x64"])
        XCTAssertEqual(
            RuntimePool.labelsFor(.docker, fleetLabels: fleet, dockerPlatform: .arm64),
            ["self-hosted", "arm64", "kinhin-docker"], "arm64 is unchanged")
        XCTAssertEqual(
            RuntimePool.labelsFor(.tart, fleetLabels: fleet, dockerPlatform: .amd64),
            RuntimePool.labelsFor(.tart, fleetLabels: fleet, dockerPlatform: .arm64),
            "only Docker pools are affected")
    }

    // MARK: - Agent scripts

    func testAgentScriptsDefaultToArm64AndFollowTheArchitecture() {
        let github = RunnerBootstrap.linuxGitHubAgentInstallScript(version: "2.1.0")
        XCTAssertTrue(github.contains("actions-runner-linux-arm64-2.1.0.tar.gz"))
        XCTAssertEqual(github, RunnerBootstrap.linuxGitHubAgentInstallScript(version: "2.1.0", arch: "arm64"))
        XCTAssertTrue(
            RunnerBootstrap.linuxGitHubAgentInstallScript(version: "2.1.0", arch: "x64")
                .contains("actions-runner-linux-x64-2.1.0.tar.gz"))
        XCTAssertTrue(
            RunnerBootstrap.linuxGiteaRunnerInstallScript(version: "0.2.0").contains(".linux-arm64.tar.gz"))
        XCTAssertTrue(
            RunnerBootstrap.linuxGiteaRunnerInstallScript(version: "0.2.0", arch: "amd64")
                .contains(".linux-amd64.tar.gz"))
    }

    // MARK: - Bake

    func testAnEmulatedBakePinsThePlatformAndInstallsItsAgents() async throws {
        let platform = Self.emulated
        let shell = FakeShell()
        var options = DockerImagePreparer.Options(
            image: "ubuntu:24.04", target: "ci", storedTokens: [.github, .gitea])
        options.platform = platform
        _ = try await DockerImagePreparer(shell: shell).prepare(
            options, versions: .init(github: "2.1.0", gitea: "0.2.0"))
        let run = try XCTUnwrap(shell.calls.first { $0.contains("run") })
        let idx = try XCTUnwrap(run.firstIndex(of: "--platform"))
        XCTAssertEqual(run[idx + 1], platform.rawValue)
        let scripts = shell.calls.filter { $0.contains("/bin/bash") }.flatMap { $0 }.joined(separator: "\n")
        XCTAssertTrue(scripts.contains("actions-runner-linux-\(platform.githubRunnerArch)-2.1.0"), scripts)
        // gitea-runner is built in the bake with Go for the image's architecture.
        XCTAssertTrue(scripts.contains("linux-\(platform.giteaRunnerArch).tar.gz"), scripts)
    }

    func testArm64BakeArgvIsUnchanged() async throws {
        let shell = FakeShell()
        _ = try await DockerImagePreparer(shell: shell).prepare(
            .init(
                image: "ubuntu:24.04", target: "ci", storedTokens: [.github]),
            versions: .init(github: "2.1.0", gitea: "0.2.0"))
        let run = try XCTUnwrap(shell.calls.first { $0.contains("run") })
        XCTAssertFalse(run.contains("--platform"), "native bakes add no flag: \(run)")
    }

    func testImageArchitectureQueriesDockerInspect() async {
        let shell = FakeShell()
        shell.responses = [ShellResult(exitCode: 0, stdout: "amd64\n", stderr: "")]
        let runtime = DockerRuntime(shell: shell, image: "ci", binPath: bin)
        let arch = await runtime.imageArchitecture(of: "ci")
        XCTAssertEqual(arch, "amd64")
        XCTAssertEqual(shell.calls.first, [bin, "image", "inspect", "--format", "{{.Architecture}}", "ci"])
    }

    func testStaleImageOfAnotherArchitectureIsNotAReusableBase() async {
        let shell = FakeShell()
        shell.responses = [
            ShellResult(exitCode: 0, stdout: "ci:latest\nubuntu:24.04\n", stderr: ""),  // docker images
            ShellResult(exitCode: 0, stdout: "arm64\n", stderr: ""),  // inspect
        ]
        let runtime = DockerRuntime(shell: shell, image: "ci", binPath: bin)
        let names = await runtime.localImageNames(reusing: "ci", for: .amd64)
        XCTAssertEqual(names, ["ubuntu:24.04"])
    }

    // MARK: - Checklist + disclosure

    private func checklist(platform: LinuxPlatform, imageArch: String?) async -> SetupCheckResult? {
        var cfg = KinhinConfig.default
        cfg.accounts = [AccountConfig(name: "github", forge: .github, scope: "acme/widgets")]
        cfg.docker = .init(image: "ci", platform: platform)
        let status = await SetupStatusComputer(
            host: HostResources(logicalCores: 10, memoryGB: 64, freeDiskGB: 120, arm64: true),
            clt: .ok(version: "27.0"), tartHealth: .healthy,
            tartList: [TartVM(name: "b", source: "s", status: "suspended", cpu: nil, memoryMB: nil)],
            config: .loaded(cfg), accountTokensStored: ["github": true], dockerHealth: .ready, dockerImages: ["ci"],
            dockerImageArchitecture: imageArch, hostOS: .macOS
        ).compute()
        return status.checks.first { $0.id == "docker-image" }
    }

    func testNativeChecklistHasNoDisclosure() async throws {
        let found = await checklist(platform: .native, imageArch: LinuxPlatform.native.dockerArchitecture)
        let row = try XCTUnwrap(found)
        XCTAssertTrue(row.ok)
        XCTAssertFalse(row.detail.contains("emulation"))
    }

    func testEmulatedChecklistDisclosesEmulation() async throws {
        let found = await checklist(platform: Self.emulated, imageArch: Self.emulated.dockerArchitecture)
        let row = try XCTUnwrap(found)
        XCTAssertTrue(row.ok)
        XCTAssertTrue(row.detail.contains(LinuxPlatform.emulationNotice), row.detail)
    }

    func testArchitectureMismatchFailsTheImageRow() async throws {
        let found = await checklist(platform: .amd64, imageArch: "arm64")
        let row = try XCTUnwrap(found)
        XCTAssertFalse(row.ok)
        XCTAssertTrue(row.detail.contains("image 'ci' is arm64 but docker.platform is linux/amd64"), row.detail)
        XCTAssertEqual(row.action, "prepare_docker_image")
    }

    func testDoctorDockerSectionCarriesThePlatformAndNote() async throws {
        var cfg = KinhinConfig.default
        cfg.accounts = [AccountConfig(name: "github", forge: .github, scope: "acme/widgets")]
        cfg.docker = .init(image: "ci", platform: Self.emulated)
        let report = await DoctorReportBuilder(
            host: HostResources(logicalCores: 10, memoryGB: 64, freeDiskGB: 120, arm64: true),
            clt: .ok(version: "27.0"), tartHealth: .healthy, tartList: [],
            config: .loaded(cfg), authLoad: { _ in "token" }, dockerHealth: .ready,
            dockerImages: ImageInventory.RuntimeImages(names: ["ci"])
        ).build()
        XCTAssertEqual(report.docker?.platform, Self.emulated.rawValue)
        XCTAssertEqual(report.docker?.note, LinuxPlatform.emulationNotice)
    }
}
