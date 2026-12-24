import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The host runtime: consent-gated config, agent health, registration
/// script shape, work-dir lifecycle, and pool routing.
final class HostRuntimeTests: XCTestCase {
    private func makeRuntime() -> (HostRuntime, FakeShell, URL) {
        let shell = FakeShell()
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-host-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (HostRuntime(shell: shell, agentDir: dir), shell, dir)
    }

    // MARK: - Config validation (the consent gate)

    func testHostRouteWithoutConsentIsRejected() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme/widgets"
                labels: [x]
                runtimes:
                  routes:
                    - pattern: "acme/scripts"
                      runtime: host
                """, host: .macOS())
        ) { error in
            guard case .invalid(let message) = error as? ConfigError else { return XCTFail("\(error)") }
            XCTAssertTrue(message.contains("consent: true"), message)
            XCTAssertTrue(message.contains("unisolated"), message)
        }
    }

    func testHostRouteWithConsentParses() throws {
        let cfg = try ConfigLoader.parse(
            """
            accounts:
              - name: github
                forge: github
                scope: "acme/widgets"
            labels: [x]
            runtimes:
              routes:
                - pattern: "acme/scripts"
                  runtime: host
                  consent: true
            """, host: .macOS())
        let route = try XCTUnwrap(cfg.runtimes?.routes.first)
        XCTAssertEqual(route.consent, true)
        XCTAssertTrue(cfg.hostRoutesConfigured)
    }

    func testHostCannotBeTheDefaultRuntime() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme/widgets"
                labels: [x]
                runtimes:
                  default: host
                """, host: .macOS())
        ) { error in
            guard case .invalid(let message) = error as? ConfigError else { return XCTFail("\(error)") }
            XCTAssertTrue(message.contains("default cannot be 'host'"), message)
        }
    }

    func testConsentIsRejectedOnNonHostRoutes() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme/widgets"
                labels: [x]
                runtimes:
                  routes:
                    - pattern: "acme/web"
                      runtime: appleContainer
                      consent: true
                """, host: .macOS())
        ) { error in
            guard case .invalid(let message) = error as? ConfigError else { return XCTFail("\(error)") }
            XCTAssertTrue(message.contains("consent applies to host routes only"), message)
        }
    }

    func testNoHostRoutesMeansNoHostRuntime() throws {
        let cfg = try ConfigLoader.parse(
            "accounts:\n  - name: github\n    forge: github\n    scope: \"acme/widgets\"\nlabels: [x]\n",
            host: .macOS())
        XCTAssertFalse(cfg.hostRoutesConfigured)
    }

    // MARK: - Health

    func testHealthMissingWhenAgentAbsent() async {
        let (runtime, _, _) = makeRuntime()
        let health = await runtime.health()
        guard case .missing(let tool, _) = health else { return XCTFail("expected missing, got \(health)") }
        XCTAssertTrue(tool.contains("host runner agent"))
    }

    func testHealthReadyWhenBothAgentsPresent() async throws {
        let (runtime, _, dir) = makeRuntime()
        FileManager.default.createFile(atPath: dir.appendingPathComponent("config.sh").path, contents: Data())
        let gitea = dir.appendingPathComponent("gitea-runner").path
        FileManager.default.createFile(atPath: gitea, contents: Data(), attributes: [.posixPermissions: 0o755])
        let health = await runtime.health()
        XCTAssertEqual(health, .ready)
    }

    func testHealthMissingWhenOnlyTheGitHubAgentIsPresent() async throws {
        let (runtime, _, dir) = makeRuntime()
        FileManager.default.createFile(atPath: dir.appendingPathComponent("config.sh").path, contents: Data())
        guard case .missing(_, let fix) = await runtime.health() else { return XCTFail("expected missing") }
        XCTAssertTrue(fix.contains("kinhin setup repair host-agent"))
    }

    // MARK: - Provision / teardown lifecycle

    func testProvisionCreatesWorkDirAndTeardownScrubsIt() async throws {
        let (runtime, _, _) = makeRuntime()
        let id = "kinhin-test123"
        try await runtime.provision(
            id: id, route: RepoRoute(repo: "acme", image: "img", ephemeral: true, bootTimeout: 5))
        let workDir = Paths.appSupport.appendingPathComponent("host-instances/\(id)", isDirectory: true)
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: workDir.path, isDirectory: &isDir)
        XCTAssertTrue(exists && isDir.boolValue)
        // Adopt path: the existing-instance enumeration sees it (the shared
        // host-instances dir may also hold dirs from earlier tests).
        let existing = try await runtime.existingInstanceIDs()
        XCTAssertTrue(existing.contains(id), "\(existing)")
        // Teardown scrubs (idempotent — a second call is a no-op).
        await runtime.teardown(id: id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: workDir.path))
        await runtime.teardown(id: id)
    }

    func testAwaitReadyReturnsNilForLocalExec() async throws {
        let (runtime, _, _) = makeRuntime()
        let ip = try await runtime.awaitReady(id: "kinhin-x", timeout: 1)
        XCTAssertNil(ip, "exec transport needs no address")
    }

    // MARK: - Registration script

    private func giteaForge(family: ForgeID = .gitea, labels: [String] = ["macos:host"]) -> GiteaForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GiteaClient(
            credentials: GiteaCredentials(token: "gt", scope: "acme", instance: "https://gitea.example.com"),
            session: URLSession(configuration: config))
        let credentials: ForgeCredentials =
            family == .forgejo
            ? .forgejo(token: "gt", scope: "acme", instance: "https://gitea.example.com")
            : .gitea(token: "gt", scope: "acme", instance: "https://gitea.example.com")
        return GiteaForge(credentials: credentials, labels: labels, client: client, registrationToken: "reg")
    }

    private func gitlabForge() -> GitLabForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GitLabClient(
            credentials: GitLabCredentials(token: "glpat", scope: "acme/api", instance: "https://git.example.com"),
            session: URLSession(configuration: config))
        return GitLabForge(
            credentials: .gitlab(token: "glpat", scope: "acme/api", instance: "https://git.example.com"),
            labels: ["macos"],
            client: client,
            scope: .project(id: 7, path: "acme/api"))
    }

    private let route = RepoRoute(repo: "acme", image: "img", ephemeral: true, bootTimeout: 5)

    func testGiteaRegistrationScriptRunsTheDaemonOnTheHost() async throws {
        let (runtime, _, agentDir) = makeRuntime()
        let script = try await runtime.registrationScript(
            forge: giteaForge(), token: "reg", name: "kinhin-g1", runnerCount: 1, route: route, labels: nil)
        XCTAssertTrue(script.contains(agentDir.appendingPathComponent("gitea-runner").path))
        XCTAssertTrue(script.contains("register --no-interactive"))
        XCTAssertTrue(script.contains("--instance 'https://gitea.example.com'"))
        XCTAssertTrue(
            script.contains("(umask 077; rm -f .kinhin-token && printf '%s' 'reg' > .kinhin-token)"),
            "the engine-supplied registration token goes to an owner-only file")
        XCTAssertTrue(script.contains("--token-file .kinhin-token"), script)
        XCTAssertFalse(script.contains("--token '"), "the token must not be passed as an argument")
        XCTAssertTrue(script.contains("--name 'kinhin-g1'"))
        XCTAssertTrue(script.contains("--labels 'macos:host,kinhin-host:host'"), script)
        XCTAssertTrue(script.contains("host-instances/kinhin-g1/gitea-1"), "state lives in the scrubbed instance dir")
        XCTAssertTrue(script.contains("workdir_parent"), "job workspaces are redirected into the instance dir")
        XCTAssertTrue(script.contains("daemon.pid"), "teardown needs the pid to stop the daemon")
        XCTAssertFalse(script.contains("--ephemeral"))
    }

    /// Run against a fake `gitea-runner`: `register` finds the token in the owner-only file, never in its arguments,
    /// and the file is gone once the script returns.
    func testHostGiteaRegisterReadsTheTokenFromAFile() async throws {
        let (runtime, _, agentDir) = makeRuntime()
        let name = "kinhin-gtok-\(UUID().uuidString.prefix(8))"
        let workDir = runtime.workDirectory(for: name)
        defer {
            try? FileManager.default.removeItem(at: workDir)
            try? FileManager.default.removeItem(at: agentDir)
        }
        let out = agentDir.appendingPathComponent("observed")
        let quotedOut = RunnerBootstrap.shellQuote(out.path)
        let fake = """
            #!/bin/bash
            case " $* " in
              *" register "*)
                printf '%s\\n' "$@" > \(quotedOut).args
                cat .kinhin-token > \(quotedOut).token
                stat -c %a .kinhin-token 2>/dev/null > \(quotedOut).mode || stat -f %Lp .kinhin-token > \(quotedOut).mode
                ;;
            esac
            exit 0

            """
        let binary = runtime.giteaRunnerBinary
        try fake.write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        let token = "re'g$(id)`id`"
        let script = runtime.giteaRegistrationScript(
            instance: "https://gitea.example.com", token: token, labels: ["macos"], name: name, runnerCount: 1)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-s"]
        let input = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.runWithClearSignalMask()
        input.fileHandleForWriting.write(Data(script.utf8))
        try input.fileHandleForWriting.close()
        process.waitForExit()
        XCTAssertEqual(process.terminationStatus, 0)

        let args = try String(contentsOf: out.appendingPathExtension("args"), encoding: .utf8)
        XCTAssertTrue(args.contains("--token-file\n.kinhin-token\n"), args)
        XCTAssertFalse(args.contains(token), "the token must not be in register's arguments")
        XCTAssertEqual(try String(contentsOf: out.appendingPathExtension("token"), encoding: .utf8), token)
        XCTAssertEqual(
            try String(contentsOf: out.appendingPathExtension("mode"), encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines), "600")
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: workDir.appendingPathComponent("gitea-1/.kinhin-token").path),
            "the token file is removed after register")
    }

    func testForgejoUsesTheSameHostFlow() async throws {
        let (runtime, _, _) = makeRuntime()
        let script = try await runtime.registrationScript(
            forge: giteaForge(family: .forgejo), token: "", name: "kinhin-f1", runnerCount: 1, route: route,
            labels: nil)
        XCTAssertTrue(script.contains("register --no-interactive"))
    }

    func testGiteaRunnersPerVMGetIndexedNames() async throws {
        let (runtime, _, _) = makeRuntime()
        let script = try await runtime.registrationScript(
            forge: giteaForge(), token: "", name: "kinhin-g2", runnerCount: 2, route: route, labels: nil)
        XCTAssertTrue(script.contains("--name 'kinhin-g2-r1'"))
        XCTAssertTrue(script.contains("--name 'kinhin-g2-r2'"), "matches the names awaitRunnerExit expects")
        XCTAssertTrue(script.contains("gitea-2"))
    }

    /// A daemon runs job code as this Mac user, and `register` takes the token in its argv: every runner must
    /// register before the first daemon starts, or runner 1's jobs could `ps` the token while runner 3 registers.
    func testGiteaHostRunnersRegisterBeforeAnyDaemonStarts() async throws {
        let (runtime, _, _) = makeRuntime()
        let script = try await runtime.registrationScript(
            forge: giteaForge(), token: "", name: "kinhin-g3", runnerCount: 3, route: route, labels: nil)
        let lastRegister = try XCTUnwrap(script.range(of: "--name 'kinhin-g3-r3'"), script)
        let firstDaemon = try XCTUnwrap(script.range(of: "daemon > daemon.log"), script)
        XCTAssertLessThan(lastRegister.lowerBound, firstDaemon.lowerBound, script)
    }

    /// GitLab on the host keeps each runner's builds, cache, log and pid
    /// inside the instance's scrubbed work dir (like the Gitea daemons).
    func testGitLabRegistrationScriptStaysInTheScrubbedInstanceDir() async throws {
        let (runtime, _, agentDir) = makeRuntime()
        let script = try await runtime.registrationScript(
            forge: gitlabForge(), token: "", runnerTokens: ["kinhin-gl1": "glrt-1"],
            name: "kinhin-gl1", runnerCount: 1, route: route, labels: nil)
        XCTAssertTrue(script.contains(agentDir.appendingPathComponent("gitlab-runner").path), script)
        XCTAssertTrue(script.contains("run-single --description \"$2\" --executor shell"))
        XCTAssertTrue(script.contains("--max-builds 1"))
        // baseDir is an already-quoted shell word, so the joined runner dir
        // carries a quote seam (`…/kinhin-gl1'/'kinhin-gl1`).
        XCTAssertTrue(
            script.contains("host-instances/kinhin-gl1'/'kinhin-gl1"), "state lives in the scrubbed instance dir")
        XCTAssertTrue(script.contains("printf '%s' 'glrt-1' | nohup"), "token arrives on a pipe, never a file")
        XCTAssertFalse(script.contains("> token"))
        XCTAssertTrue(script.contains("runner.pid"), "teardown needs the pid to stop unfinished runners")
    }

    func testTeardownStopsGitLabRunnersBeforeScrubbing() async throws {
        let (runtime, shell, _) = makeRuntime()
        let id = "kinhin-gld\(UUID().uuidString.prefix(6))"
        try await runtime.provision(id: id, route: route)
        let instanceDir = runtime.workDirectory(for: id).appendingPathComponent("\(id)-r1", isDirectory: true)
        try FileManager.default.createDirectory(at: instanceDir, withIntermediateDirectories: true)
        FileManager.default.createFile(
            atPath: instanceDir.appendingPathComponent("runner.pid").path, contents: Data("99999".utf8))
        await runtime.teardown(id: id)
        let stop = try XCTUnwrap(
            shell.calls.first { $0.last?.contains("run-single") == true },
            "a sweep for the GitLab agent ran: \(shell.calls)")
        XCTAssertTrue(stop.last?.contains("runner.pid") ?? false, "only kills a pid that is still a run-single process")
        XCTAssertFalse(FileManager.default.fileExists(atPath: runtime.workDirectory(for: id).path))
    }

    /// GitHub and GitLab runners both record `runner.pid`: a sweep for one
    /// agent must not delete (and so orphan) the other agent's live pid.
    func testStopSweepKeepsAnotherAgentsLivePidFile() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-host-tests-\(UUID().uuidString)", isDirectory: true)
        let runtime = HostRuntime(shell: Shell(), agentDir: dir)
        let id = "kinhin-sweep\(UUID().uuidString.prefix(6))"
        let runnerDir = runtime.workDirectory(for: id).appendingPathComponent("\(id)-r1", isDirectory: true)
        try FileManager.default.createDirectory(at: runnerDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: runtime.workDirectory(for: id)) }  // scratch dir
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["60"]
        try process.runWithClearSignalMask()
        defer { if process.isRunning { process.terminate() } }
        let pidFile = runnerDir.appendingPathComponent("runner.pid")
        try Data("\(process.processIdentifier)".utf8).write(to: pidFile)

        await runtime.stopRecordedAgents(id: id, pidFile: "runner.pid", command: "run-single", what: "gitlab runners")
        XCTAssertTrue(process.isRunning, "a different agent's process is left alone")
        XCTAssertTrue(FileManager.default.fileExists(atPath: pidFile.path), "and so is its pid file")

        await runtime.stopRecordedAgents(id: id, pidFile: "runner.pid", command: "sleep", what: "sleepers")
        await awaitExit(process)
        XCTAssertFalse(process.isRunning, "the owning agent's sweep stops it")
        XCTAssertFalse(FileManager.default.fileExists(atPath: pidFile.path))
    }

    /// The Bitbucket runner `exec`s `runner.sh` -> `start.sh` -> the JVM, so the recorded pid's command line no
    /// longer says `runner.sh`; the sweep matched on that and leaked the runner. It does carry the instance's
    /// unique `--workingDirectory`.
    func testBitbucketStopFindsTheRunnerByItsWorkingDirectory() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-host-tests-\(UUID().uuidString)", isDirectory: true)
        let runtime = HostRuntime(shell: Shell(), agentDir: dir)
        let id = "kinhin-bb\(UUID().uuidString.prefix(6))"
        let runnerDir = runtime.workDirectory(for: id).appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(
            at: runnerDir.appendingPathComponent("work"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: runtime.workDirectory(for: id)) }  // scratch dir
        // Stands in for the JVM: its command line names no wrapper, only the runner's arguments.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [
            "-c", "sleep 60; :", "java", "--workingDirectory", runnerDir.appendingPathComponent("work").path,
        ]
        try process.runWithClearSignalMask()
        defer { if process.isRunning { process.terminate() } }
        let pidFile = runnerDir.appendingPathComponent("runner.pid")
        try Data("\(process.processIdentifier)".utf8).write(to: pidFile)

        await runtime.stopBitbucketRunners(id: id)
        await awaitExit(process)
        XCTAssertFalse(process.isRunning, "the runner is stopped although no wrapper name is in its command line")
        XCTAssertFalse(FileManager.default.fileExists(atPath: pidFile.path))
    }

    func testHostLabelsForceTheHostSchemeAndAddTheMarker() {
        XCTAssertEqual(
            HostRuntime.hostLabels(["macos:host", "ubuntu-latest:docker://node:20", "arm64", "arm64:host"]),
            ["macos:host", "ubuntu-latest:host", "arm64:host", "kinhin-host:host"],
            "docker-scheme and bare labels must not make the daemon start containers; duplicates collapse")
    }

    func testTeardownStopsGiteaDaemonsBeforeScrubbing() async throws {
        let (runtime, shell, _) = makeRuntime()
        let id = "kinhin-gtd\(UUID().uuidString.prefix(6))"
        try await runtime.provision(id: id, route: route)
        let instanceDir = runtime.workDirectory(for: id).appendingPathComponent("gitea-1", isDirectory: true)
        try FileManager.default.createDirectory(at: instanceDir, withIntermediateDirectories: true)
        await runtime.teardown(id: id)
        let stop = try XCTUnwrap(shell.calls.first { $0.last?.contains("daemon.pid") == true }, "\(shell.calls)")
        XCTAssertTrue(stop.last?.contains("gitea-runner.* daemon") ?? false, "only kills a pid that is still a daemon")
        XCTAssertFalse(FileManager.default.fileExists(atPath: runtime.workDirectory(for: id).path))
    }

    func testTeardownOfAGitHubInstanceRunsNoShellCommands() async throws {
        let (runtime, shell, _) = makeRuntime()
        let id = "kinhin-ghd\(UUID().uuidString.prefix(6))"
        try await runtime.provision(id: id, route: route)
        await runtime.teardown(id: id)
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testRegistrationScriptRedirectsWorkDirAndMergesHostLabel() async throws {
        let (runtime, _, agentDir) = makeRuntime()
        FileManager.default.createFile(atPath: agentDir.appendingPathComponent("config.sh").path, contents: Data())
        let github = GitHubForge(
            credentials: .github(token: "t", scope: "acme/widgets"),
            labels: ["kinhin"], client: FakeGitHub())
        let script = try await runtime.registrationScript(
            forge: github, token: "T", name: "kinhin-host1", runnerCount: 1,
            route: RepoRoute(repo: "acme", image: "img", ephemeral: true, bootTimeout: 5),
            labels: ["kinhin", "kinhin-host"])
        XCTAssertTrue(script.contains("--labels 'kinhin,kinhin-host'"))
        XCTAssertTrue(script.contains("kinhin-host1"))
        XCTAssertTrue(script.contains("host-instances/kinhin-host1"), "work dir is per-instance")
        XCTAssertTrue(script.contains("cd ~/actions-runner") == false, "the VM cd is overridden")
        // Executed through bash on the host, cwd = agent dir.
        try await runtime.provision(
            id: "kinhin-host1", route: RepoRoute(repo: "acme", image: "img", ephemeral: true, bootTimeout: 5))
    }

    /// The host runs every runner as the Mac's own user: no per-runner users, no prelude, no toolchain copy.
    func testHostMultiRunnerScriptKeepsTheSharedLayout() async throws {
        let (runtime, _, agentDir) = makeRuntime()
        FileManager.default.createFile(atPath: agentDir.appendingPathComponent("config.sh").path, contents: Data())
        let github = GitHubForge(
            credentials: .github(token: "t", scope: "acme/widgets"),
            labels: ["kinhin"], client: FakeGitHub())
        let script = try await runtime.registrationScript(
            forge: github, token: "T", name: "kinhin-host1", runnerCount: 3,
            route: RepoRoute(repo: "acme", image: "img", ephemeral: true, bootTimeout: 5),
            labels: ["kinhin", "kinhin-host"])
        // Not "kinhin-r": the script carries paths under this Mac's home, and CI runs as the user `kinhin-rN`.
        XCTAssertFalse(script.contains("kinhin_as"), "the Mac's own user runs every runner")
        XCTAssertFalse(script.contains("useradd"), script)
        XCTAssertFalse(script.contains("kinhin_copy_tree"), "no toolchain copy on the host")
        XCTAssertFalse(script.contains("kinhin_home_of"), script)
        XCTAssertEqual(script.components(separatedBy: "nohup ./run.sh").count - 1, 3, "three shared-layout runners")
    }

    // MARK: - Pool labels

    /// The fleet's architecture label is the host's own, as a runner self-labels (arm64 on Apple Silicon, x64 here).
    func testHostPoolRegistersWithExclusiveMarker() {
        let fleet = ["self-hosted", LinuxPlatform.native.runnerLabel]
        let labels = RuntimePool.labelsFor(.host, fleetLabels: fleet)
        XCTAssertEqual(
            labels, ["self-hosted", LinuxPlatform.native.runnerLabel, "kinhin-host"],
            "host runners always carry the opt-in marker")
    }

    func testHostPoolJoinsRoutingWhenConfigured() {
        let routes = [KinhinConfig.RuntimeConfig.Route(pattern: "acme/scripts", runtime: .host, consent: true)]
        let model = RuntimeConfigModel(
            config: KinhinConfig.RuntimeConfig(defaultRuntime: .tart, routes: routes),
            fleetLabels: ["kinhin"], hostConfigured: true)
        XCTAssertTrue(model.poolExists(.host))
        // A job from the routed repo lands in the host pool.
        let job = ForgeJob(name: "build", runnerName: nil, repository: "acme/scripts")
        let defaultPool = RuntimePool(runtime: .tart, labels: ["kinhin"])
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: model.pools)
        XCTAssertEqual(decision.pool.runtime, .host)
        // Unrouted jobs never touch the host pool.
        let other = ForgeJob(name: "build", runnerName: nil, repository: "acme/other")
        let fallback = RuntimeRouter.assign(job: other, config: model, defaultPool: defaultPool, pools: model.pools)
        XCTAssertEqual(fallback.pool.runtime, .tart)
    }

    // MARK: - Capacity

    func testHostSlotsParticipateInTheBudgetPartition() {
        let partition = RuntimeCapacity.partition(
            hostUsableCPU: 8, hostUsableMemoryGB: 16,
            weights: ["host": 0.5],
            defaultRuntime: .tart,
            shape: { id in id == .host ? (1, 1) : (4, 8) }
        )
        // Host gets half the budget: floor(8*0.5/1)=4 CPU, floor(16*0.5/1)=8 GB → 4.
        XCTAssertEqual(partition.caps[.host], 4)
        // Tart keeps the remainder: 4 CPU / 8 GB with shape 4/8 → 1.
        XCTAssertEqual(partition.caps[.tart], 1, "tart gets the remainder, at its VM shape")
    }

    /// `Process.waitForExit()` blocks the main thread, and Foundation may
    /// deliver the exit on the main queue, so an async test killing its child
    /// from outside could wait forever (it hung kinhin's CI). Poll with an
    /// await instead, which frees the main thread between checks.
    private func awaitExit(_ process: Process, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning, Date() < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }
}
