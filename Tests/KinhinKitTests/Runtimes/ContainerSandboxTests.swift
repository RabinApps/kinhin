import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `docker.runtime_sandbox: gvisor`: config validation, the `--runtime runsc` argument of a `strict` container, the
/// refusal when `runsc` is absent, and the doctor's report of the gap. Host-independent: the binary probe is injected
/// in the launch tests; the doctor test compares against the host's own answer.
final class ContainerSandboxTests: XCTestCase {
    private let bin = "/usr/local/bin/docker"
    private let base =
        "accounts:\n  - name: github\n    forge: github\n    scope: \"acme/widgets\"\nlabels: [self-hosted, macos, arm64]\n"

    private var strictRoute: RepoRoute {
        RepoRoute(
            repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30,
            isolation: .make(.strict, explicit: true, origin: .fork))
    }

    private var sharedRoute: RepoRoute {
        RepoRoute(repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, isolation: .standard)
    }

    /// A Docker runtime on a Linux host, with the firewall answered as a held container would be.
    private func makeRuntime(_ shell: FakeShell, sandbox: ContainerSandbox?, available: Bool) -> DockerRuntime {
        var runtime = DockerRuntime(shell: shell, image: "img", cpus: 2, memoryGB: 4, binPath: bin)
        runtime.isMacOSHost = false
        runtime.sandbox = sandbox
        runtime.sandboxAvailable = { available }
        shell.scriptedResponses += ScriptedResponse.guestFirewall
        return runtime
    }

    private func runArgv(_ shell: FakeShell, _ id: String) throws -> [String] {
        try XCTUnwrap(shell.calls.first { $0.contains("run") && $0.contains(id) })
    }

    // MARK: - Config

    func testRuntimeSandboxIsAbsentByDefault() throws {
        let cfg = try ConfigLoader.parse(base + "docker:\n  image: ci\n", host: .macOS())
        XCTAssertNil(cfg.docker?.runtimeSandbox)
    }

    func testRuntimeSandboxParsesGVisor() throws {
        for raw in ["gvisor", "GVisor"] {
            let cfg = try ConfigLoader.parse(
                base + "docker:\n  image: ci\n  runtime_sandbox: \(raw)\n", host: .macOS())
            XCTAssertEqual(cfg.docker?.runtimeSandbox, .gvisor, raw)
        }
    }

    func testUnknownRuntimeSandboxIsRejectedWithTheKey() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(base + "docker:\n  image: ci\n  runtime_sandbox: kata\n", host: .macOS())
        ) {
            let message = "\($0)"
            XCTAssertTrue(message.contains("docker.runtime_sandbox"), message)
            XCTAssertTrue(message.contains("gvisor"), "names the accepted value: \(message)")
        }
    }

    func testRuntimeSandboxOnTheContainerSectionIsNotAKey() {
        // Apple `container` has no runtime option to pass it to, so the key belongs to `docker:` only.
        XCTAssertThrowsError(
            try ConfigLoader.parse(base + "container:\n  image: ci\n  runtime_sandbox: gvisor\n", host: .macOS()))
    }

    func testEditingTheDockerSectionKeepsTheSandbox() throws {
        let yaml = base + "docker:\n  image: ci\n  runtime_sandbox: gvisor\n"
        var docker = try XCTUnwrap(try GeneralConfigEditor.snapshot(from: yaml).docker)
        docker.cpus = 4
        let rewritten = try GeneralConfigEditor.replace(field: .docker(docker), in: yaml)
        let parsed = try ConfigLoader.parse(rewritten, host: .macOS())
        XCTAssertEqual(parsed.docker?.runtimeSandbox, .gvisor, rewritten)
        XCTAssertEqual(parsed.docker?.cpus, 4)
    }

    // MARK: - Launch

    func testAStrictContainerRunsUnderRunscWhenTheBinaryIsThere() async throws {
        let shell = FakeShell()
        try await makeRuntime(shell, sandbox: .gvisor, available: true).provision(id: "kinhin-1", route: strictRoute)
        let argv = try runArgv(shell, "kinhin-1")
        let flag = try XCTUnwrap(argv.firstIndex(of: "--runtime"))
        XCTAssertEqual(argv[flag + 1], "runsc")
        XCTAssertLessThan(
            flag, try XCTUnwrap(argv.firstIndex(of: "img")), "the runtime is a run flag, before the image")
    }

    func testTheStrictHardeningIsUnchangedUnderRunsc() async throws {
        let shell = FakeShell()
        try await makeRuntime(shell, sandbox: .gvisor, available: true).provision(id: "kinhin-1", route: strictRoute)
        let argv = try runArgv(shell, "kinhin-1")
        let drop = try XCTUnwrap(argv.firstIndex(of: "--cap-drop"))
        XCTAssertEqual(argv[drop + 1], "ALL")
        XCTAssertTrue(argv.contains("no-new-privileges"))
        XCTAssertEqual(argv.filter { $0 == "--cap-add" }.count, ContainerHardening.keptCapabilities.count)
    }

    func testWithoutTheOptionNoRuntimeFlagIsAdded() async throws {
        let shell = FakeShell()
        try await makeRuntime(shell, sandbox: nil, available: true).provision(id: "kinhin-1", route: strictRoute)
        XCTAssertFalse(try runArgv(shell, "kinhin-1").contains("--runtime"))
    }

    func testANonStrictContainerIsNotSandboxed() async throws {
        let shell = FakeShell()
        try await makeRuntime(shell, sandbox: .gvisor, available: true).provision(id: "kinhin-1", route: sharedRoute)
        XCTAssertFalse(try runArgv(shell, "kinhin-1").contains("--runtime"))
    }

    // MARK: - Refusal

    func testAStrictContainerIsRefusedBeforeAnythingStartsWithoutRunsc() async throws {
        let shell = FakeShell()
        let runtime = makeRuntime(shell, sandbox: .gvisor, available: false)
        do {
            try await runtime.provision(id: "kinhin-1", route: strictRoute)
            XCTFail("a strict container must not start without the sandbox it asks for")
        } catch let error as ContainerSandboxMissing {
            XCTAssertEqual(error.sandbox, .gvisor)
            XCTAssertTrue(error.localizedDescription.contains("runsc"), error.localizedDescription)
            XCTAssertTrue(error.localizedDescription.contains("docker.runtime_sandbox"), error.localizedDescription)
        }
        XCTAssertFalse(shell.calls.contains { $0.contains("run") }, "no container was started: \(shell.calls)")
    }

    func testTheRefusalDoesNotApplyToANonStrictContainer() async throws {
        let shell = FakeShell()
        try await makeRuntime(shell, sandbox: .gvisor, available: false).provision(id: "kinhin-1", route: sharedRoute)
        XCTAssertFalse(try runArgv(shell, "kinhin-1").contains("--runtime"))
    }

    func testTheRunscBinaryNameIsTheDockerRuntimeName() {
        XCTAssertEqual(ContainerSandbox.gvisor.runtimeName, "runsc")
        XCTAssertEqual(ContainerSandbox.gvisor.runFlags, ["--runtime", "runsc"])
    }

    // MARK: - Doctor

    func testTheDoctorNamesTheSandboxAndWhetherItsBinaryIsFound() throws {
        let cfg = try ConfigLoader.parse(base + "docker:\n  image: ci\n  runtime_sandbox: gvisor\n", host: .macOS())
        let section = try XCTUnwrap(
            DoctorReportBuilder.dockerSection(
                config: cfg, health: .ready, images: nil, imageArchitecture: nil))
        XCTAssertEqual(section.runtimeSandbox, "gvisor")
        XCTAssertEqual(section.sandboxFound, ContainerSandbox.gvisor.isInstalled)
    }

    func testTheDoctorReportsNoSandboxWhenNoneIsConfigured() throws {
        let cfg = try ConfigLoader.parse(base + "docker:\n  image: ci\n", host: .macOS())
        let section = try XCTUnwrap(
            DoctorReportBuilder.dockerSection(
                config: cfg, health: .ready, images: nil, imageArchitecture: nil))
        XCTAssertNil(section.runtimeSandbox)
        XCTAssertNil(section.sandboxFound)
    }
}
