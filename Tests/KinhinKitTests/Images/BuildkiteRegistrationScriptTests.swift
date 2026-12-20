import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The single-job Buildkite agent bootstrap on each runtime. The scripts are
/// executed under /bin/bash against a stub `buildkite-agent`.
final class BuildkiteRegistrationScriptTests: XCTestCase {
    private let route = RepoRoute(repo: "acme", image: "img", ephemeral: true, bootTimeout: 30)
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = FileManager.default.temporaryDirectory.appendingPathComponent("bk-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        // Stop any stub agents a test left running.
        if let pids = FileManager.default.enumerator(atPath: workDir.path) {
            for case let path as String in pids where path.hasSuffix("agent.pid") {
                if let text = try? String(contentsOf: workDir.appendingPathComponent(path), encoding: .utf8),
                    let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines))
                {
                    kill(pid, SIGKILL)
                }
            }
        }
        try? FileManager.default.removeItem(at: workDir)
        super.tearDown()
    }

    private func forge() -> BuildkiteForge {
        BuildkiteForge(
            credentials: ForgeCredentials(forge: .buildkite, token: "bkua", scope: "acme/default"),
            labels: ["queue=kinhin"],
            client: BuildkiteClient(credentials: BuildkiteCredentials(token: "bkua", scope: "acme/default")),
            cluster: BuildkiteCluster(id: "c-1", name: "default"), agentToken: "bkct-secret")
    }

    // MARK: - Harness

    /// A stub agent: records its argv and the token it was handed, then
    /// either stays alive (`body` = "exec sleep 60") or fails/finishes.
    private func stubAgent(_ body: String) throws -> URL {
        let path = workDir.appendingPathComponent("buildkite-agent")
        let script = """
            #!/bin/bash
            echo "$@" > "$PWD/argv"
            echo "${BUILDKITE_AGENT_TOKEN:-unset}" > "$PWD/token-seen"
            \(body)
            """
        try script.write(to: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path.path)
        return path
    }

    private func run(_ script: String) async throws -> ShellResult {
        let file = workDir.appendingPathComponent("register.sh")
        try script.write(to: file, atomically: true, encoding: .utf8)
        let path = try NohupStub.path(
            installingInto: workDir.appendingPathComponent("bin"), before: "/usr/bin:/bin")
        return try await Shell().run(["/usr/bin/env", "-i", "PATH=\(path)", "/bin/bash", file.path])
    }

    /// Whether `pid` is still running. A killed agent whose launching script has exited stays a zombie until something
    /// reaps it (PID 1 does not here), and `kill(pid, 0)` still succeeds on a zombie, so a zombie counts as stopped.
    private func isRunning(_ pid: Int32) async throws -> Bool {
        guard kill(pid, 0) == 0 else { return false }
        let state = try await Shell().run(["/bin/ps", "-o", "stat=", "-p", "\(pid)"]).stdout
        return !state.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("Z")
    }

    private func agentDir(_ name: String) -> URL {
        workDir.appendingPathComponent("agents").appendingPathComponent(name)
    }

    private func read(_ name: String, _ file: String) -> String {
        (try? String(contentsOf: agentDir(name).appendingPathComponent(file), encoding: .utf8)) ?? ""
    }

    private func script(
        names: [String], tags: [String] = ["queue=kinhin", "os=macos"], ephemeral: Bool = true,
        token: String = "bkct-secret"
    ) throws -> String {
        let binary = workDir.appendingPathComponent("buildkite-agent").path
        return RunnerBootstrap.buildkiteRegistrationScript(
            token: token, tags: tags, runnerNames: names, ephemeral: ephemeral,
            binary: RunnerBootstrap.shellQuote(binary),
            baseDir: RunnerBootstrap.shellQuote(workDir.appendingPathComponent("agents").path), settleSeconds: 1)
    }

    // MARK: - Registration

    func testAgentsStartOneJobEachWithTheirTokenInTheEnvironment() async throws {
        _ = try stubAgent("exec sleep 60")
        let result = try await run(script(names: ["kinhin-1-r1", "kinhin-1-r2"]))
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        XCTAssertTrue(result.stdout.contains("2 buildkite agent(s) started"), result.stdout)
        for name in ["kinhin-1-r1", "kinhin-1-r2"] {
            XCTAssertEqual(
                read(name, "argv").trimmingCharacters(in: .whitespacesAndNewlines),
                "start --name \(name) --tags queue=kinhin,os=macos --disconnect-after-job --build-path "
                    + "\(agentDir(name).path)/builds --plugins-path \(agentDir(name).path)/plugins")
            XCTAssertEqual(read(name, "token-seen").trimmingCharacters(in: .whitespacesAndNewlines), "bkct-secret")
            XCTAssertFalse(
                FileManager.default.fileExists(atPath: agentDir(name).appendingPathComponent("token").path),
                "the token file is deleted once the agent has read it")
        }
    }

    func testPersistentPoolsKeepTheirAgents() async throws {
        _ = try stubAgent("exec sleep 60")
        let result = try await run(script(names: ["kinhin-1"], ephemeral: false))
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        XCTAssertFalse(read("kinhin-1", "argv").contains("--disconnect-after-job"))
    }

    func testAnAgentThatCannotRegisterFailsTheScriptWithItsLog() async throws {
        _ = try stubAgent("echo 'bad agent token: 401' >&2; exit 1")
        let result = try await run(script(names: ["kinhin-1"]))
        XCTAssertEqual(result.exitCode, 1)
        XCTAssertTrue(result.stdout.contains("exited immediately"), result.stdout)
        XCTAssertTrue(result.stdout.contains("bad agent token: 401"), "the agent's own log is shown: \(result.stdout)")
        XCTAssertFalse(result.stdout.contains("started"))
    }

    func testOneFailedAgentStopsTheOthers() async throws {
        // The second agent fails; the first would live on.
        _ = try stubAgent(
            """
            case "$*" in *kinhin-1-r2*) echo 'unknown queue' >&2; exit 3 ;; esac
            exec sleep 60
            """)
        let result = try await run(script(names: ["kinhin-1-r1", "kinhin-1-r2"]))
        XCTAssertEqual(result.exitCode, 1)
        XCTAssertTrue(result.stdout.contains("unknown queue"), result.stdout)
        let pid = try XCTUnwrap(
            Int32(read("kinhin-1-r1", "agent.pid").trimmingCharacters(in: .whitespacesAndNewlines)))
        try await Task.sleep(nanoseconds: 300_000_000)
        let running = try await isRunning(pid)
        XCTAssertFalse(running, "the healthy agent was stopped with the failed registration")
    }

    func testAnAgentThatAlreadyFinishedItsJobIsNotAFailure() async throws {
        _ = try stubAgent("exit 0")
        let result = try await run(script(names: ["kinhin-1"]))
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
    }

    // MARK: - Runner users

    /// Runs the isolated script under bash with the user, ownership and privilege commands stubbed. `sudo` and
    /// `runuser` log their argv and run the command as the current user.
    private func runIsolated(os: String, agentBody: String, ephemeral: Bool = true) async throws -> ShellResult {
        let stubs = [
            "sudo": """
            echo "sudo $*" >> "$KH_LOG"
            while [ $# -gt 0 ]; do case "$1" in -H) shift ;; -u) shift 2 ;; --) shift; break ;; *) break ;; esac; done
            case "$*" in "rm -f /etc/sudoers.d/"*) exit 0 ;; esac
            exec "$@"
            """,
            "launchctl": "echo \"launchctl $*\" >> \"$KH_LOG\"\nshift 2\nexec \"$@\"",
            "runuser": "echo \"runuser $*\" >> \"$KH_LOG\"\nshift 3\nexec \"$@\"",
            "id": "case \"${1:-}\" in -u) echo 1000 ;; -un|-gn) echo admin ;; *) exit 1 ;; esac",
            "uname": "echo \(os)",
            "useradd": "exit 0", "usermod": "exit 0", "getent": "exit 2", "security": "exit 0",
            "dscl": "[ \"$2\" != -read ]",
            "chown": "echo \"chown $*\" >> \"$KH_LOG\"",
            "chmod": "case \"$1\" in +a|-N) exit 0 ;; esac\nexec /bin/chmod \"$@\"",
        ]
        let bin = workDir.appendingPathComponent("bin")
        let homes = workDir.appendingPathComponent("homes")
        // The binary is baked in the SSH user's home, as in a Tart guest.
        let baked = workDir.appendingPathComponent("admin/buildkite-agent")
        for dir in [bin, baked, homes.appendingPathComponent("kinhin-r1"), homes.appendingPathComponent("kinhin-r2")] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        for (name, body) in stubs {
            let url = bin.appendingPathComponent(name)
            try ("#!/bin/bash\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        try FileManager.default.moveItem(
            at: try stubAgent(agentBody), to: baked.appendingPathComponent("buildkite-agent"))

        let q = RunnerBootstrap.shellQuote
        let script = RunnerBootstrap.isolatedBuildkiteRegistrationScript(
            token: "bkct-s'ecret", tags: ["queue=kinhin", "os=linux"], runnerNames: ["kinhin-1-r1", "kinhin-1-r2"],
            ephemeral: ephemeral, agentSource: "~/buildkite-agent/buildkite-agent",
            installDirectory: workDir.appendingPathComponent("opt").path, settleSeconds: 2
        )
        .replacingOccurrences(of: "kinhin_h=\"$(eval \"printf '%s' ~$1\")\"", with: "kinhin_h=\(q(homes.path))/$1")
        .replacingOccurrences(of: "$kinhin_sudo mkdir -p /Users/", with: "$kinhin_sudo mkdir -p \(q(homes.path))/")
        let file = workDir.appendingPathComponent("isolated.sh")
        try script.write(to: file, atomically: true, encoding: .utf8)
        return try await Shell().run(
            [
                "/usr/bin/env", "-i", "PATH=\(bin.path):/usr/bin:/bin",
                "HOME=\(workDir.appendingPathComponent("admin").path)",
                "KH_LOG=\(workDir.appendingPathComponent("calls").path)", "/bin/bash", file.path,
            ], cwd: nil, timeout: 60)
    }

    private func isolatedFile(_ index: Int, _ name: String) -> String {
        let url = workDir.appendingPathComponent("opt/run-\(index)/\(name)")
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    private func assertSharedGuestAgentsRunAsTheirOwnUsers(os: String, runAs: (Int) -> String) async throws {
        // Short-lived: the agents outlive the check, then end by themselves.
        let result = try await runIsolated(os: os, agentBody: "exec sleep 4")

        XCTAssertTrue(result.succeeded, "\(os): \(result.stdout)\(result.stderr)")
        XCTAssertTrue(result.stdout.contains("2 buildkite agent(s) started"), result.stdout)
        let opt = workDir.appendingPathComponent("opt").path
        let calls = try String(contentsOf: workDir.appendingPathComponent("calls"), encoding: .utf8)
        XCTAssertFalse(calls.contains("s'ecret"), "the token reached an argv: \(calls)")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: opt + "/buildkite-agent"))
        for index in 1...2 {
            let argv = isolatedFile(index, "argv")
            XCTAssertTrue(
                argv.hasPrefix("start --name kinhin-1-r\(index) --tags queue=kinhin,os=linux --disconnect-after-job "),
                argv)
            XCTAssertTrue(argv.contains("/opt/run-\(index)/builds --plugins-path "), argv)
            XCTAssertEqual(isolatedFile(index, "token-seen"), "bkct-s'ecret\n")
            XCTAssertNotNil(Int32(isolatedFile(index, "agent.pid").trimmingCharacters(in: .newlines)))
            XCTAssertFalse(FileManager.default.fileExists(atPath: "\(opt)/run-\(index)/.kinhin-secret"))
            XCTAssertTrue(calls.contains(runAs(index)), calls)
            XCTAssertTrue(calls.contains("chown -R kinhin-r\(index):"), calls)
        }
    }

    func testSharedLinuxGuestAgentsEachRunAsTheirOwnUser() async throws {
        try await assertSharedGuestAgentsRunAsTheirOwnUsers(os: "Linux") { "runuser -u kinhin-r\($0) --" }
    }

    func testSharedMacGuestAgentsEachRunAsTheirOwnUser() async throws {
        try await assertSharedGuestAgentsRunAsTheirOwnUsers(os: "Darwin") { "sudo -H -u kinhin-r\($0) --" }
    }

    func testASharedGuestAgentThatCannotRegisterFailsTheScriptWithItsLog() async throws {
        let result = try await runIsolated(
            os: "Linux",
            agentBody: """
                case "$*" in *kinhin-1-r2*) echo 'unknown queue'; exit 3 ;; esac
                exec sleep 4
                """)

        XCTAssertEqual(result.exitCode, 1, result.stdout + result.stderr)
        XCTAssertTrue(
            result.stdout.contains("buildkite agent 'kinhin-1-r2' exited during start-up, status 3"), result.stdout)
        XCTAssertTrue(result.stdout.contains("unknown queue"), result.stdout)
        XCTAssertFalse(result.stdout.contains("started"), result.stdout)
    }

    func testASharedGuestAgentThatFinishedItsJobIsNotAFailure() async throws {
        let result = try await runIsolated(os: "Linux", agentBody: "exit 0", ephemeral: false)

        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        XCTAssertFalse(isolatedFile(1, "argv").contains("--disconnect-after-job"))
    }

    func testOnlySharedGuestsWithSeveralRunnersAreIsolated() async throws {
        let runtimes: [any Runtime] = [
            TartRuntime(tart: FakeTart(), bootTimeout: { 30 }),
            DockerRuntime(shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4),
            HostRuntime(shell: FakeShell(), agentDir: workDir.appendingPathComponent("host")),
        ]
        for (position, runtime) in runtimes.enumerated() {
            for count in [1, 2] {
                let script = try await runtime.registrationScript(
                    forge: forge(), token: "bkct-secret", runnerTokens: [:], name: "kinhin-1", runnerCount: count,
                    route: route, labels: nil)
                let shared = position < 2 && count == 2
                XCTAssertEqual(script.contains("kinhin_as kinhin-r2"), shared, script)
            }
        }
    }

    // MARK: - Tags

    func testPoolLabelsAddOnlyNewKeyValueTags() {
        XCTAssertEqual(
            RunnerBootstrap.buildkiteTags(
                accountLabels: ["queue=kinhin"], poolLabels: ["macos", "queue=other", "runtime=docker"]),
            ["queue=kinhin", "runtime=docker"],
            "the account's queue wins; GitHub-style labels mean nothing to Buildkite")
        XCTAssertEqual(
            RunnerBootstrap.buildkiteTags(accountLabels: ["queue=kinhin"], poolLabels: nil), ["queue=kinhin"])
    }

    func testRuntimeMarkersTravelAsARuntimeTag() {
        XCTAssertEqual(
            RunnerBootstrap.buildkiteTags(accountLabels: ["queue=kinhin"], poolLabels: ["macos", "kinhin-docker"]),
            ["queue=kinhin", "kinhin-runtime=docker"])
        XCTAssertEqual(
            RunnerBootstrap.buildkiteTags(accountLabels: ["queue=kinhin"], poolLabels: ["kinhin-container"]),
            ["queue=kinhin", "kinhin-runtime=container"])
        XCTAssertEqual(
            RunnerBootstrap.buildkiteTags(accountLabels: ["queue=kinhin"], poolLabels: ["kinhin-host"]),
            ["queue=kinhin", "kinhin-runtime=host"])
    }

    // MARK: - Install

    private func tarball(member: String, in dir: URL) async throws {
        let src = dir.appendingPathComponent("src")
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try "#!/bin/sh\n".write(to: src.appendingPathComponent(member), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: src.appendingPathComponent(member).path)
        let result = try await Shell().run(
            ["/usr/bin/tar", "czf", dir.appendingPathComponent("agent.tar.gz").path, "-C", src.path, member])
        XCTAssertTrue(result.succeeded, result.stderr)
        try FileManager.default.removeItem(at: src)
    }

    func testExtractionDoesNotDependOnTheArchivesMemberPrefix() async throws {
        let dir = workDir.appendingPathComponent("install")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try await tarball(member: "buildkite-agent", in: dir)
        let result = try await run(
            "set -euo pipefail\ncd '\(dir.path)'\n"
                + RunnerBootstrap.buildkiteAgentExtractScript(archive: "agent.tar.gz"))
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: dir.appendingPathComponent("buildkite-agent").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("agent.tar.gz").path))
    }

    func testAnArchiveWithoutTheBinaryFailsTheInstall() async throws {
        let dir = workDir.appendingPathComponent("install")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try await tarball(member: "something-else", in: dir)
        let result = try await run(
            "set -euo pipefail\ncd '\(dir.path)'\n"
                + RunnerBootstrap.buildkiteAgentExtractScript(archive: "agent.tar.gz"))
        XCTAssertEqual(result.exitCode, 1)
        XCTAssertTrue(result.stderr.contains("missing from the release archive"), result.stderr)
    }

    // MARK: - Job acquisition

    func testTheAgentIsToldWhichJobToAcquire() async throws {
        let job = "00000000-0000-4000-8000-000000000001"
        let agent = try stubAgent(
            "echo \"${BUILDKITE_AGENT_ACQUIRE_JOB:-unset}\" > \"$PWD/job-seen\"\nexec sleep 60")
        let script = RunnerBootstrap.buildkiteRegistrationScript(
            token: "bkjat_one", tags: ["queue=kinhin"], runnerNames: ["kinhin-1"],
            binary: RunnerBootstrap.shellQuote(agent.path), baseDir: RunnerBootstrap.shellQuote(workDir.path),
            acquireJob: job, settleSeconds: 2)

        let result = try await run(script)

        XCTAssertEqual(result.exitCode, 0, result.stdout + result.stderr)
        let seen = workDir.appendingPathComponent("kinhin-1/job-seen")
        XCTAssertEqual(try String(contentsOf: seen, encoding: .utf8), "\(job)\n")
    }

    func testEveryLayoutPassesTheAcquiredJob() async throws {
        let job = "00000000-0000-4000-8000-000000000001"
        let sandboxed = RepoRoute(repo: "acme", image: "img", ephemeral: true, bootTimeout: 30, runnerSandbox: true)
        let agentDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let tart = TartRuntime(tart: FakeTart(), bootTimeout: { 30 })
        let runtimes: [(any Runtime, RepoRoute)] = [
            (tart, route), (tart, sandboxed),
            (DockerRuntime(shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4), route),
            (HostRuntime(shell: FakeShell(), agentDir: agentDir), route),
        ]
        for (runtime, route) in runtimes {
            let script = try await runtime.registrationScript(
                forge: forge(), token: "bkjat_one", runnerTokens: ["kinhin-1": job], name: "kinhin-1",
                runnerCount: 1, route: route, labels: nil)
            XCTAssertTrue(script.contains("BUILDKITE_AGENT_ACQUIRE_JOB"), script)
            XCTAssertTrue(script.contains(job), script)
        }
    }

    // MARK: - Runtimes

    func testEachRuntimeUsesItsOwnAgentPaths() async throws {
        let tart = try await TartRuntime(tart: FakeTart(), bootTimeout: { 30 }).registrationScript(
            forge: forge(), token: "bkct-secret", runnerTokens: [:], name: "kinhin-1", runnerCount: 1, route: route,
            labels: nil)
        XCTAssertTrue(tart.contains("\"$HOME/buildkite-agent/buildkite-agent\""), tart)

        let docker = try await DockerRuntime(shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4)
            .registrationScript(
                forge: forge(), token: "bkct-secret", runnerTokens: [:], name: "kinhin-1", runnerCount: 1,
                route: route, labels: ["kinhin-docker"])
        XCTAssertTrue(docker.contains("/opt/buildkite-agent/buildkite-agent"), docker)
        XCTAssertTrue(docker.contains("queue=kinhin,kinhin-runtime=docker"), "the marker is a tag: \(docker)")

        let agentDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let host = try await HostRuntime(shell: FakeShell(), agentDir: agentDir).registrationScript(
            forge: forge(), token: "bkct-secret", runnerTokens: [:], name: "kinhin-1", runnerCount: 1, route: route,
            labels: nil)
        XCTAssertTrue(host.contains(agentDir.appendingPathComponent("buildkite-agent").path), host)
        XCTAssertTrue(host.contains("host-instances/kinhin-1"), "agents live in the scrubbed instance dir")
    }
}
