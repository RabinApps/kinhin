import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The single-job GitLab runner bootstrap on each runtime.
final class GitLabRegistrationScriptTests: XCTestCase {
    private let route = RepoRoute(repo: "acme/api", image: "img", ephemeral: true, bootTimeout: 30)

    private func forge() -> GitLabForge {
        GitLabForge(
            credentials: .gitlab(token: "glpat", scope: "acme/api", instance: "https://git.example.com/"),
            labels: ["macos"],
            client: GitLabClient(
                credentials: GitLabCredentials(token: "glpat", scope: "acme/api", instance: "https://git.example.com/")),
            scope: .project(id: 7, path: "acme/api"))
    }

    func testScriptRunsOneJobThenDeletesItsRunner() {
        let script = RunnerBootstrap.gitlabRegistrationScript(
            instance: "https://git.example.com/", runners: [("kinhin-1", "glrt-secret")],
            binary: "/opt/gitlab-runner/gitlab-runner", baseDir: "/opt/gitlab-runner")
        XCTAssertTrue(script.contains("run-single --description \"$2\" --executor shell"))
        XCTAssertTrue(script.contains("--max-builds 1"))
        XCTAssertTrue(script.contains("-X DELETE \"$1/api/v4/runners\""), "the runner deregisters itself")
        XCTAssertTrue(script.contains("'https://git.example.com' 'kinhin-1'"), "trailing slash trimmed")
        // The token reaches the runner's shell on a pipe (stdin of the bash
        // wrapper) — never on a command line, never in a file, and it appears
        // exactly once in the script.
        XCTAssertTrue(script.contains("printf '%s' 'glrt-secret' | nohup /bin/bash"))
        XCTAssertFalse(script.contains("> token"), "no token file is written")
        XCTAssertEqual(script.components(separatedBy: "glrt-secret").count, 2)
        // Deregistration also carries the token on curl's stdin, not in a file.
        XCTAssertTrue(script.contains("printf %s \"$CI_SERVER_TOKEN\" |"))
        XCTAssertFalse(script.contains("token=<token"))
    }

    func testMissingRunnerTokenFailsRegistration() {
        XCTAssertThrowsError(
            try RunnerBootstrap.gitlabRunners(name: "kinhin-1", runnerCount: 2, tokens: ["kinhin-1-r1": "a"]))
        XCTAssertEqual(
            try RunnerBootstrap.gitlabRunners(name: "kinhin-1", runnerCount: 1, tokens: ["kinhin-1": "a"]).map(\.name),
            ["kinhin-1"])
    }

    func testEachRuntimeUsesItsOwnAgentPaths() async throws {
        let tokens = ["kinhin-1": "glrt-1"]
        let tart = try await TartRuntime(tart: FakeTart(), bootTimeout: { 30 }).registrationScript(
            forge: forge(), token: "", runnerTokens: tokens, name: "kinhin-1", runnerCount: 1, route: route,
            labels: nil)
        XCTAssertTrue(tart.contains("\"$HOME/gitlab-runner/gitlab-runner\""), tart)

        let docker = try await DockerRuntime(shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4)
            .registrationScript(
                forge: forge(), token: "", runnerTokens: tokens, name: "kinhin-1", runnerCount: 1, route: route,
                labels: nil)
        XCTAssertTrue(docker.contains("/opt/gitlab-runner/gitlab-runner"), docker)
    }

    func testOnlySharedGuestsWithSeveralRunnersUseSeparateUsers() async throws {
        let tokens = ["kinhin-1-r1": "glrt-1", "kinhin-1-r2": "glrt-2"]
        let tart = try await TartRuntime(tart: FakeTart(), bootTimeout: { 30 }).registrationScript(
            forge: forge(), token: "", runnerTokens: tokens, name: "kinhin-1", runnerCount: 2, route: route,
            labels: nil)
        XCTAssertTrue(
            tart.contains("cp \"$HOME\"/'gitlab-runner/gitlab-runner' '/opt/gitlab-runner/gitlab-runner'"), tart)
        XCTAssertTrue(tart.contains("kinhin_as kinhin-r2 /bin/bash"), tart)
        XCTAssertTrue(tart.contains("'/opt/gitlab-runner/run-2'"), tart)

        let docker = try await DockerRuntime(shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4)
            .registrationScript(
                forge: forge(), token: "", runnerTokens: tokens, name: "kinhin-1", runnerCount: 2, route: route,
                labels: nil)
        XCTAssertTrue(docker.contains("kinhin_as kinhin-r2 /bin/bash"), docker)
        XCTAssertFalse(docker.contains("cp '/opt/gitlab-runner/gitlab-runner'"), "already under /opt")

        let single = try await TartRuntime(tart: FakeTart(), bootTimeout: { 30 }).registrationScript(
            forge: forge(), token: "", runnerTokens: ["kinhin-1": "glrt-1"], name: "kinhin-1", runnerCount: 1,
            route: route, labels: nil)
        XCTAssertFalse(single.contains("kinhin_as"), single)
    }

    // MARK: - The isolated script under bash

    private let tokens = ["glrt-one'$(id)", "glrt-two"]

    /// Runs the isolated script for a Linux guest with two runners, every privileged command and `curl` replaced by
    /// a stub on PATH that logs its argv, and a `gitlab-runner` stub baked in the SSH user's home.
    private func runIsolated(runnerExit: Int) async throws -> (result: ShellResult, calls: String, root: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-gitlab-\(UUID().uuidString)")
        addTeardownBlock {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: root)
        }
        let stubs = [
            "bin/sudo": """
            echo "sudo $*" >> "$KH_ROOT/calls"
            case "$*" in "rm -f /etc/sudoers.d/"*) exit 0 ;; esac
            exec "$@"
            """,
            "bin/runuser": "echo \"runuser $*\" >> \"$KH_ROOT/calls\"\nshift 3\nexec \"$@\"",
            "bin/id": """
            case "${1:-}" in
              -u) echo 1000 ;;
              -un|-gn) echo admin ;;
              *) [ -d "$KH_ROOT/homes/$1" ] ;;
            esac
            """,
            "bin/uname": "echo Linux",
            "bin/useradd": "for name; do :; done\nmkdir -p \"$KH_ROOT/homes/$name\"",
            "bin/usermod": "exit 0",
            "bin/getent": "exit 2",
            "bin/chown": "exit 0",
            "bin/mv": "[ \"$1\" = -T ] && shift\nexec /bin/mv \"$@\"",
            "bin/curl": "echo \"curl $*\" >> \"$KH_ROOT/calls\"\n{ cat; echo; } >> \"$PWD/deleted\"",
            "admin/gitlab-runner/gitlab-runner": """
            echo "gitlab-runner $* url=$CI_SERVER_URL home=$HOME" >> "$KH_ROOT/calls"
            printf %s "$CI_SERVER_TOKEN" > token-seen
            exit \(runnerExit)
            """,
        ]
        for (path, body) in stubs {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try ("#!/bin/bash\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        let script = RunnerBootstrap.isolatedGitLabRegistrationScript(
            instance: "https://git.example.com/", runners: [("kinhin-1-r1", tokens[0]), ("kinhin-1-r2", tokens[1])],
            installedBinary: "~/gitlab-runner/gitlab-runner", baseDir: root.appendingPathComponent("opt").path
        ).replacingOccurrences(
            of: "kinhin_h=\"$(eval \"printf '%s' ~$1\")\"", with: "kinhin_h=\"$KH_ROOT/homes/$1\"")
        let q = RunnerBootstrap.shellQuote
        let wrapped = """
            export KH_ROOT=\(q(root.path)) HOME=\(q(root.appendingPathComponent("admin").path))
            export PATH=\(q(root.appendingPathComponent("bin").path)):/usr/bin:/bin
            \(script)
            wait
            """
        let result = try await Shell().run(["/bin/bash", "-c", wrapped], cwd: nil, timeout: 60)
        let calls = try String(contentsOf: root.appendingPathComponent("calls"), encoding: .utf8)
        return (result, calls, root)
    }

    func testEachRunnerRunsAsItsOwnUserAndDeletesItself() async throws {
        let (result, calls, root) = try await runIsolated(runnerExit: 0)

        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        XCTAssertTrue(result.stdout.contains("2 gitlab runner(s) started"), result.stdout)
        for (index, token) in tokens.enumerated() {
            let directory = root.appendingPathComponent("opt/run-\(index + 1)")
            let seen = try String(contentsOf: directory.appendingPathComponent("token-seen"), encoding: .utf8)
            XCTAssertEqual(seen, token)
            let deleted = try String(contentsOf: directory.appendingPathComponent("deleted"), encoding: .utf8)
            XCTAssertEqual(deleted, token + "\n", "deregistered with the token on curl's stdin")
            XCTAssertTrue(calls.contains("runuser -u kinhin-r\(index + 1) -- "), calls)
            XCTAssertTrue(
                calls.contains("run-single --description kinhin-1-r\(index + 1) --executor shell --builds-dir "),
                calls)
            XCTAssertFalse(
                FileManager.default.fileExists(atPath: directory.appendingPathComponent(".kinhin-secret").path))
        }
        XCTAssertTrue(calls.contains("url=https://git.example.com home=\(root.path)/homes/kinhin-r2"), calls)
        XCTAssertFalse(calls.contains("glrt-"), "a token reached a command line")
    }

    func testRunnerThatFailsToStartFailsTheScriptAfterDeletingItself() async throws {
        let (result, calls, _) = try await runIsolated(runnerExit: 3)

        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(
            result.stdout.contains("gitlab runner 'kinhin-1-r1' exited during start-up, status 3"), result.stdout)
        XCTAssertTrue(calls.contains("curl -fsS -X DELETE https://git.example.com/api/v4/runners"), calls)
    }
}
