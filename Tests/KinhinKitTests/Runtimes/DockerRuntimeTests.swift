import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Covers the Docker execution runtime: health probing across the Docker
/// Desktop/OrbStack/colima providers, `docker run` provision argv (resource
/// limits per slot), idempotent recovery, `docker exec` registration, boot
/// wait, teardown, the config section, and the engine lifecycle dispatching
/// through the runtime seam (no SSH, no IP).
final class DockerRuntimeTests: XCTestCase {
    private let bin = "/usr/local/bin/docker"

    // MARK: - Health

    func testHealthReportsMissingWhenBinUnresolvable() async {
        let runtime = DockerRuntime(
            shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4,
            binPath: "/nonexistent/docker",
            exists: { _ in false }
        )
        let health = await runtime.health()
        guard case .missing(let tool, _) = health else {
            return XCTFail("expected .missing, got \(health)")
        }
        XCTAssertEqual(tool, "docker")
    }

    func testHealthReportsBrokenWhenDaemonUnreachable() async {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 1, stdout: "", stderr: "Cannot connect to the Docker daemon")
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin,
            exists: { _ in true }
        )
        let health = await runtime.health()
        guard case .broken(let why) = health else {
            return XCTFail("expected .broken, got \(health)")
        }
        XCTAssertTrue(why.contains("daemon is not reachable"), why)
    }

    func testHealthReadyWhenInfoSucceeds() async {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 0, stdout: "27.3.1\n", stderr: "")
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin,
            exists: { _ in true }
        )
        let health = await runtime.health()
        XCTAssertEqual(health, .ready)
        // The probe asks `docker info` — one command covers every provider.
        XCTAssertTrue(shell.calls[0].contains("info"))
    }

    // MARK: - Provision

    func testProvisionRunsDetachedWithResourceLimits() async throws {
        let shell = FakeShell()
        let runtime = DockerRuntime(
            shell: shell, image: "ghcr.io/acme/ci", cpus: 3, memoryGB: 6,
            platform: .arm64, binPath: bin
        )
        try await runtime.provision(id: "kinhin-abc", route: makeRoute())
        XCTAssertEqual(shell.calls.count, 2)  // ps (idempotency check) + run
        let runArgv = shell.calls[1]
        XCTAssertEqual(runArgv.first, bin)
        for flag in [
            "run", "--detach", "--name", "kinhin-abc", "--cpus", "3",
            "--memory", "6144M", "--platform", "linux/arm64", "--pids-limit", "--rm",
        ] {
            XCTAssertTrue(runArgv.contains(flag), "run argv must contain \(flag): \(runArgv)")
        }
        XCTAssertTrue(runArgv.contains("ghcr.io/acme/ci"))
    }

    func testProvisionIsIdempotentForExistingContainer() async throws {
        let shell = FakeShell()
        // `docker ps --all --format {{.Names}}` finds the container → start, never run.
        shell.responses = [ShellResult(exitCode: 0, stdout: "kinhin-abc\n", stderr: "")]
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        try await runtime.provision(id: "kinhin-abc", route: makeRoute())
        let argvs = shell.calls
        XCTAssertTrue(argvs[0].contains("ps"))
        // ids (`--quiet`) would never match the kinhin- names the engine recovers by.
        XCTAssertTrue(argvs[0].contains("{{.Names}}"), "\(argvs[0])")
        XCTAssertFalse(argvs[0].contains("--quiet"))
        XCTAssertTrue(argvs[1].contains("start"), "recovery restarts the existing container: \(argvs)")
        XCTAssertFalse(argvs.contains { $0.contains("run") }, "no second container is created")
    }

    // MARK: - Registration

    func testExecScriptUsesDockerExec() async throws {
        let shell = FakeShell()
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        _ = try await runtime.cli.exec("kinhin-abc", "echo hi")
        XCTAssertEqual(
            shell.calls.first, [bin, "exec", "-i", "kinhin-abc", "/bin/bash", "-ls", "<stdin>", "echo hi"],
            "the script goes over stdin so tokens stay out of the docker CLI's argv")
    }

    func testRegistrationScriptUsesLinuxFlavors() async throws {
        let runtime = DockerRuntime(
            shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        let github = GitHubForge(
            credentials: .github(token: "t", scope: "acme/widgets"),
            labels: ["kinhin"],
            client: FakeGitHub()
        )
        let script = try await runtime.registrationScript(
            forge: github, token: "RT", name: "kinhin-1", runnerCount: 2,
            route: makeRoute(), labels: nil
        )
        XCTAssertTrue(script.contains("/opt/actions-runner"))
        XCTAssertTrue(script.contains("/opt/actions-runner-2"))
        // Multi-runner guests use one Unix user per runner (`isolatedUsers`, the default): the indexed name reaches
        // `config.sh` as a quoted positional argument of `sh -c`, not as a literal `--name` in the script.
        XCTAssertTrue(script.contains("'kinhin-1-r1'"), "runner 1 registers under its indexed name")
        XCTAssertTrue(script.contains("kinhin_as kinhin-r1 sh -c 'trap \"\" HUP; ./run.sh > run-1.log"))

        let gitea = GiteaForge(
            credentials: .gitea(token: "t", scope: "acme/widgets", instance: "https://gitea.example.com"),
            labels: ["linux:host"],
            client: GiteaClient(
                credentials: GiteaCredentials(token: "t", scope: "acme/widgets", instance: "https://gitea.example.com")),
            demandFloor: 0,
            registrationToken: "GT"
        )
        let giteaScript = try await runtime.registrationScript(
            forge: gitea, token: "GT", name: "kinhin-1", runnerCount: 1,
            route: makeRoute(), labels: nil
        )
        // Linux Gitea registration uses the gitea-runner binary baked at /opt/gitea-runner (`register`, then
        // `daemon`), not the GitHub Actions runner's config.sh. A live Gitea → Docker run found the old script
        // failing with "./config.sh: No such file or directory".
        XCTAssertTrue(giteaScript.contains("/opt/gitea-runner/gitea-runner\" register --no-interactive"))
        XCTAssertTrue(giteaScript.contains("--instance 'https://gitea.example.com'"))
        XCTAssertFalse(giteaScript.contains("config.sh"))
    }

    func testRegistrationScriptHonorsARouteImageForHumanMessages() async throws {
        let runtime = DockerRuntime(
            shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        let route = RepoRoute(
            repo: "acme/widgets", image: "tahoe-base", ephemeral: true, bootTimeout: 30, cacheMount: true,
            toolchains: .init(specs: ["node@22", "pnpm"]))
        let script = try await runtime.registrationScript(
            forge: GitHubForge(
                credentials: .github(token: "t", scope: "acme/widgets"), labels: ["kinhin"],
                client: FakeGitHub()),
            token: "RT", name: "kinhin-1", runnerCount: 1, route: route, labels: nil)
        XCTAssertTrue(script.contains("/opt/actions-runner"))
        XCTAssertTrue(script.contains("export NPM_CONFIG_CACHE=\"/var/kinhin-cache/npm\""), script)
        XCTAssertTrue(script.contains("export npm_config_store_dir=\"/var/kinhin-cache/pnpm-store\""), script)
    }

    // MARK: - Boot wait

    func testAwaitReadyPollsUntilContainerAppears() async throws {
        let shell = FakeShell()
        shell.responses = [
            ShellResult(exitCode: 0, stdout: "", stderr: ""),  // not yet
            ShellResult(exitCode: 0, stdout: "other\n", stderr: ""),  // still not ours
            ShellResult(exitCode: 0, stdout: "other\nkinhin-abc\n", stderr: ""),  // up
        ]
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        let handle = try await runtime.awaitReady(id: "kinhin-abc", timeout: 10)
        XCTAssertNil(handle, "exec transport: no address to dial")
        XCTAssertEqual(shell.calls.count, 3)
    }

    func testAwaitReadyTimesOut() async {
        let shell = FakeShell()  // always-empty ps output
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        do {
            _ = try await runtime.awaitReady(id: "kinhin-abc", timeout: 0.2)
            XCTFail("expected timeout")
        } catch let error as RuntimeWatchError {
            guard case .registrationTimeout = error else {
                return XCTFail("expected registrationTimeout, got \(error)")
            }
        } catch {
            XCTFail("unexpected error type: \(error)")
        }
    }

    // MARK: - Teardown + enumeration

    func testTeardownForceRemoves() async throws {
        let shell = FakeShell()
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        try await runtime.teardown(id: "kinhin-abc")
        XCTAssertEqual(shell.calls.first, [bin, "rm", "--force", "kinhin-abc"])
    }

    func testExistingInstanceIDsParsesPSOutput() async throws {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 0, stdout: "a\nb\nc\n", stderr: "")
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        let ids = try await runtime.existingInstanceIDs()
        XCTAssertEqual(ids, ["a", "b", "c"])

        shell.defaultResult = ShellResult(exitCode: 1, stdout: "", stderr: "Cannot connect to the Docker daemon")
        do {
            _ = try await runtime.existingInstanceIDs()
            XCTFail("a dead daemon must not read as \"no containers\"")
        } catch {}
    }

    func testStateDistinguishesRunningStoppedAndGone() async throws {
        let shell = FakeShell()
        let runtime = DockerRuntime(shell: shell, image: "img", cpus: 2, memoryGB: 4, binPath: bin)
        let ok = { (out: String) in ShellResult(exitCode: 0, stdout: out, stderr: "") }

        shell.responses = [ok("kinhin-a\n")]  // `ps`: running
        let running = try await runtime.state(id: "kinhin-a")
        XCTAssertEqual(running, .running)

        shell.responses = [ok(""), ok("kinhin-a\n")]  // `ps`, then `ps --all`: exited, not removed
        let stopped = try await runtime.state(id: "kinhin-a")
        XCTAssertEqual(stopped, .stopped)

        shell.responses = [ok(""), ok("")]  // a --rm container that exited is removed
        let gone = try await runtime.state(id: "kinhin-a")
        XCTAssertEqual(gone, .gone)

        shell.responses = []
        shell.defaultResult = ShellResult(exitCode: 1, stdout: "", stderr: "Cannot connect to the Docker daemon")
        do {
            _ = try await runtime.state(id: "kinhin-a")
            XCTFail("a dead daemon must not read as gone")
        } catch {}
    }

    // MARK: - Image sizes

    func testLocalImageSizesParsesListing() async {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(
            exitCode: 0,
            stdout: "kinhin-ci-linux:latest\t743MB\nghcr.io/acme/api:v2\t4.18GB\n<none>:<none>\t700MB\n",
            stderr: "")
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        let sizes = await runtime.localImageSizes()
        XCTAssertEqual(sizes["kinhin-ci-linux:latest"], 1)
        XCTAssertEqual(sizes["ghcr.io/acme/api:v2"], 4)
        XCTAssertEqual(sizes["<none>:<none>"], 1)
        // The listing asks `docker images` for name + size in one call.
        XCTAssertEqual(shell.calls.first?.first, bin)
        XCTAssertTrue(shell.calls.first?.contains("--format") == true)
    }

    func testLocalImageSizesEmptyWhenListingFails() async {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 1, stdout: "", stderr: "Cannot connect to the Docker daemon")
        let runtime = DockerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4,
            binPath: bin
        )
        let sizes = await runtime.localImageSizes()
        XCTAssertTrue(sizes.isEmpty, "a dead daemon must read as 'no sizes', never wrong numbers")
    }

    func testGigabytesParsesHumanUnits() {
        XCTAssertEqual(DockerRuntime.gigabytes(from: "4.18GB"), 4)
        XCTAssertEqual(DockerRuntime.gigabytes(from: "743MB"), 1)
        XCTAssertEqual(DockerRuntime.gigabytes(from: "1.5TB"), 1500)
        // Tiny images still earn 1 GB: a "0 GB" row reads as broken.
        XCTAssertEqual(DockerRuntime.gigabytes(from: "1.22kB"), 1)
        XCTAssertEqual(DockerRuntime.gigabytes(from: "500B"), 1)
        XCTAssertNil(DockerRuntime.gigabytes(from: ""))
        XCTAssertNil(DockerRuntime.gigabytes(from: "n/a"))
    }

    // MARK: - Config

    // MARK: - Helpers

    private func makeRoute(cacheMount: Bool = false) -> RepoRoute {
        RepoRoute(repo: "acme/widgets", image: "tahoe-base", ephemeral: true, bootTimeout: 30, cacheMount: cacheMount)
    }

}
