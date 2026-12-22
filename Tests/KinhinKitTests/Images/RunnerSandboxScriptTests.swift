import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `runner_sandbox`: the generated scripts and the config and runtime wiring behind them. The namespaces themselves
/// need a Linux guest; see docs/plans/task-isolation.md for what was run in one.
final class RunnerSandboxScriptTests: XCTestCase {
    private func sandboxedScripts() -> [String: String] {
        [
            "gitlab": RunnerBootstrap.sandboxedGitLabScript(
                instance: "https://gl.example/", runners: [("vm-r1", "glrt-one"), ("vm-r2", "glrt-two")],
                binary: "/opt/gitlab-runner/gitlab-runner"),
            "buildkite": RunnerBootstrap.sandboxedBuildkiteScript(
                token: "bkct-secret", tags: ["queue=q"], runnerNames: ["vm-r1", "vm-r2"], ephemeral: true,
                binary: "/opt/buildkite-agent/buildkite-agent"),
            "azure": RunnerBootstrap.sandboxedAzureScript(
                organization: "https://dev.azure.com/acme", token: "pat-secret", pool: "p",
                runnerNames: ["vm-r1", "vm-r2"], capabilities: ["kinhin_x=1"], template: "/opt/azure-agent",
                ephemeral: true),
            "bitbucket": RunnerBootstrap.sandboxedBitbucketScript(
                runners: [("vm-r1", "w|r|u|i|oauth-one"), ("vm-r2", "w||u|i|oauth-two")],
                template: "/opt/bitbucket-runner"),
            "github": RunnerBootstrap.linuxGitHubRegistrationScript(
                configureURL: "https://github.com/acme/a", token: "gh-token", labels: ["a"], ephemeral: true,
                name: "vm", sandbox: true),
            "gitea": RunnerBootstrap.linuxGiteaRegistrationScript(
                instance: "https://gt.example", token: "gt-token", labels: ["a"], name: "vm", sandbox: true),
        ]
    }

    func testEveryForgeGivesEachRunnerAUserAndASandbox() async throws {
        for (forge, script) in sandboxedScripts() {
            XCTAssertTrue(script.contains("useradd -m -U -s /bin/bash kinhin-r1"), forge)
            XCTAssertTrue(script.contains("kinhin_start kinhin-r1 "), forge)
            XCTAssertTrue(script.contains("rm -f /etc/sudoers.d/kinhin-r1"), "\(forge): no sudo")
            XCTAssertFalse(script.contains("NOPASSWD"), forge)
            XCTAssertTrue(script.contains("runner_sandbox needs a Linux guest"), forge)
            let syntax = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
            XCTAssertTrue(syntax.succeeded, "\(forge): \(syntax.stderr)")
        }
    }

    func testSecretsReachTheRunnerOnAPipeAndNotInAFile() {
        let scripts = sandboxedScripts()
        for (forge, secret) in [
            ("gitlab", "glrt-one"), ("buildkite", "bkct-secret"), ("azure", "pat-secret"), ("bitbucket", "oauth-one"),
        ] {
            let uses = (scripts[forge] ?? "").split(separator: "\n").filter { $0.contains(secret) }
            XCTAssertFalse(uses.isEmpty, forge)
            XCTAssertTrue(uses.allSatisfy { $0.contains("printf '%s' ") && $0.contains(" | kinhin_") }, forge)
        }
    }

    func testAMacOSGuestFailsClosedBeforeAnythingIsStarted() async throws {
        let script = try XCTUnwrap(sandboxedScripts()["buildkite"])
        // The script asks the guest for its OS, so the host running the test must not answer.
        let result = try await Shell().run(
            ["/bin/bash", "-c", "uname() { echo Darwin; }\n" + script], cwd: nil, timeout: 20)
        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.stderr.contains("needs a Linux guest"), result.stderr)
    }

    /// The sandbox's PID 1 under stub `mount`, `id` and `setpriv`: what it mounts and how it drops privileges.
    func testTheInitScriptDropsEveryPrivilege() async throws {
        let bin = FileManager.default.temporaryDirectory.appendingPathComponent("sbx-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: bin) }
        for (name, body) in [
            ("mount", "echo mount \"$@\""), ("id", "echo 601"), ("setpriv", "echo setpriv \"$@\"; exit 7"),
        ] {
            let file = bin.appendingPathComponent(name)
            try "#!/bin/sh\n\(body)\n".write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        let result = try await Shell().run(
            [
                "/usr/bin/env", "-i", "PATH=\(bin.path)", "/bin/sh", "-c", RunnerBootstrap.sandboxInitScript,
                "kinhin-sandbox", "kinhin-r1", "run", "me",
            ], cwd: nil, timeout: 10)
        XCTAssertEqual(result.exitCode, 7, "the runner's exit status is the sandbox's")
        XCTAssertTrue(result.stdout.contains("mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs /tmp"), result.stdout)
        XCTAssertTrue(
            result.stdout.contains(
                "setpriv --reuid=kinhin-r1 --regid=601 --clear-groups --no-new-privs --inh-caps=-all "
                    + "--bounding-set=-all -- run me"), result.stdout)
    }

    /// Without these, one runner's System V segments and message queues, or a file in `/run/lock`, reach the next.
    func testRunnersShareNoIPCNamespaceOrLockDirectory() {
        XCTAssertTrue(RunnerBootstrap.sandboxInitScript.contains("/dev/shm /run/lock"))
        for (forge, script) in sandboxedScripts() {
            let unshares = script.split(separator: "\n").filter { $0.contains("unshare --") }
            XCTAssertFalse(unshares.isEmpty, forge)
            XCTAssertTrue(unshares.allSatisfy { $0.contains(" --ipc ") && $0.contains(" --pid ") }, forge)
        }
    }

    func testWithoutTheSettingASingleRunnerScriptIsUnchanged() {
        let script = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gt.example", token: "t", labels: ["a"], name: "vm")
        XCTAssertFalse(script.contains("kinhin-r1"))
        XCTAssertFalse(script.contains("unshare"))
    }

    // MARK: - Wiring

    func testTheSettingReachesRoutesExceptStrictOnes() throws {
        let config = try ConfigLoader.parse("runner_sandbox: true\nrunner_user_sudo: true", host: .macOS())
        let shared = RepoRoute.from(config: config)
        XCTAssertTrue(shared.runnerSandbox)
        XCTAssertFalse(shared.runnerUserSudo, "a sandboxed runner has no sudo")
        XCTAssertFalse(
            RepoRoute.from(config: config, isolation: .make(.strict, explicit: true)).runnerSandbox)
        XCTAssertFalse(RepoRoute.from(config: try ConfigLoader.parse("labels: [a]", host: .macOS())).runnerSandbox)
    }

    func testBuildkiteUsesTheSandboxedScriptOnLinuxGuests() async throws {
        let forge = BuildkiteForge(
            credentials: ForgeCredentials(forge: .buildkite, token: "bkua", scope: "acme/default"),
            labels: ["queue=kinhin"],
            client: BuildkiteClient(credentials: BuildkiteCredentials(token: "bkua", scope: "acme/default")),
            cluster: BuildkiteCluster(id: "c-1", name: "default"), agentToken: "bkct-secret")
        let route = RepoRoute(
            repo: "acme", image: "img", ephemeral: true, bootTimeout: 30, runnerSandbox: true)
        let runtime = AppleContainerRuntime(
            shell: FakeShell(), binPath: "/usr/local/bin/container", exists: { _ in true })
        let script = try await runtime.registrationScript(
            forge: forge, token: "bkct-secret", runnerTokens: [:], name: "vm", runnerCount: 2, route: route,
            labels: nil)
        XCTAssertTrue(script.contains("/opt/kinhin-runners/'vm-r2'"), script)
        XCTAssertTrue(script.contains("kinhin_start kinhin-r2 "))
    }

    func testOnlyAppleContainersAreGivenTheCapabilityTheSandboxNeeds() async throws {
        let route = RepoRoute(
            repo: "acme", image: "img", ephemeral: true, bootTimeout: 30, runnerSandbox: true)
        let apple = FakeShell()
        try await AppleContainerRuntime(shell: apple, binPath: "/usr/local/bin/container", exists: { _ in true })
            .provision(id: "kinhin-1", route: route)
        let run = try XCTUnwrap(apple.calls.first { $0.contains("run") })
        XCTAssertTrue(run.joined(separator: " ").contains("--cap-add SYS_ADMIN"), "\(run)")

        let docker = FakeShell()
        try await DockerRuntime(shell: docker, image: "img", cpus: 2, memoryGB: 4, binPath: "/usr/local/bin/docker")
            .provision(id: "kinhin-1", route: route)
        XCTAssertFalse(docker.calls.joined().contains("SYS_ADMIN"))
    }

    /// The fleet looks for a single runner under the instance's own name; `-r1` would read as never registered.
    func testASingleSandboxedRunnerKeepsTheBareName() throws {
        let scripts = sandboxedScripts()
        for forge in ["github", "gitea"] {
            let script = try XCTUnwrap(scripts[forge])
            XCTAssertTrue(script.contains("'vm'"), forge)
            XCTAssertFalse(script.contains("vm-r1"), forge)
        }
        let macOS = RunnerBootstrap.registrationScript(
            configureURL: "https://github.com/acme/a", token: "t", labels: ["a"], ephemeral: true, name: "vm",
            sandbox: true)
        XCTAssertFalse(macOS.contains("vm-r1"))
    }
}
