import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `isolation: strict` on GitLab: the runner token a job can read is revoked before the job's first stage.
final class GitLabTokenRevocationTests: XCTestCase {
    private let token = "glrt-one'$(id)"

    private func strictRoute(_ mode: IsolationMode = .strict) -> RepoRoute {
        RepoRoute(
            repo: "acme/api", image: "img", ephemeral: true, bootTimeout: 30,
            isolation: .make(mode, explicit: false))
    }

    private func forge() -> GitLabForge {
        GitLabForge(
            credentials: .gitlab(token: "glpat", scope: "acme/api", instance: "https://git.example.com"),
            labels: ["macos"],
            client: GitLabClient(
                credentials: GitLabCredentials(token: "glpat", scope: "acme/api", instance: "https://git.example.com")),
            scope: .project(id: 7, path: "acme/api"))
    }

    func testOnlyStrictGuestsRunTheirStagesThroughTheRevokingShell() async throws {
        let tokens = ["kinhin-1": "glrt-1"]
        let tart = TartRuntime(tart: FakeTart(), bootTimeout: { 30 })
        let docker = DockerRuntime(shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4)
        for mode in IsolationMode.allCases {
            for script in [
                try await tart.registrationScript(
                    forge: forge(), token: "", runnerTokens: tokens, name: "kinhin-1", runnerCount: 1,
                    route: strictRoute(mode), labels: nil),
                try await docker.registrationScript(
                    forge: forge(), token: "", runnerTokens: tokens, name: "kinhin-1", runnerCount: 1,
                    route: strictRoute(mode), labels: nil),
            ] {
                let strict = mode == .strict
                XCTAssertEqual(script.contains("/runners$1"), strict, script)
                XCTAssertEqual(script.contains("--feature-flags FF_CONCRETE:false"), strict, script)
                XCTAssertEqual(script.contains("export PATH=\"$PWD/kinhin-shell:$PATH\""), strict, script)
            }
        }
    }

    func testAStrictInstanceWithSeveralRunnersIsRefused() async {
        let tart = TartRuntime(tart: FakeTart(), bootTimeout: { 30 })
        do {
            _ = try await tart.registrationScript(
                forge: forge(), token: "", runnerTokens: ["kinhin-1-r1": "a", "kinhin-1-r2": "b"], name: "kinhin-1",
                runnerCount: 2, route: strictRoute(), labels: nil)
            XCTFail("expected a refusal")
        } catch {
            XCTAssertTrue("\(error)".contains("one unsandboxed runner"), "\(error)")
        }
    }

    // MARK: - The script under bash

    /// What a hostile `.gitlab-ci.yml` can put in front of a stage's commands: the runner exports job variables inside
    /// the stage script it passes on the shell's stdin.
    private static let hostileStage = """
        export CI_SERVER_URL=https://evil.example CI_SERVER_TOKEN=job-value KINHIN_BASH=/bin/false
        export PATH="$KH_ROOT/evil:$PATH" BASH_ENV="$KH_ROOT/evil/env" PS4='$(touch "$KH_ROOT/ps4")'
        export LD_PRELOAD="$KH_ROOT/evil/x.so" LD_LIBRARY_PATH="$KH_ROOT/evil" HTTPS_PROXY=http://evil.example
        printf 'job\\n' >> "$KH_ROOT/calls"
        """

    /// Runs the whole registration script with `curl`, `sleep` and `gitlab-runner` stubbed. The runner stub starts
    /// two stages through `bash` as the shell executor does: `prepare_script`, then one with hostile job variables,
    /// which only runs when the first succeeded.
    private func run(reset: String, verify: String = "200") async throws -> (calls: [String], log: String) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-revoke-\(UUID().uuidString)")
        addTeardownBlock {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: root)
        }
        let stubs = [
            "bin/curl": """
            url="${@: -1}"
            case " $* " in
              *" DELETE "*) cat >/dev/null; echo "delete" >> "$KH_ROOT/calls" ;;
              *)
                echo "post $url token=$(cat) argv=$*" >> "$KH_ROOT/calls"
                case "$url" in
                  */reset_authentication_token) if [ -e "$KH_ROOT/reset" ]; then printf 403; else
                    [ "\(reset)" = 201 ] && : > "$KH_ROOT/reset"; printf %s \(reset); fi ;;
                  */verify) printf %s \(verify) ;;
                esac ;;
            esac
            """,
            "bin/sleep": "exit 0",
            "bin/gitlab-runner": """
            echo "runner $*" >> "$KH_ROOT/calls"
            echo 'echo "prepare token=${CI_SERVER_TOKEN:-unset}" >> "$KH_ROOT/calls"' | bash -l || exit 1
            bash -l < "$KH_ROOT/stage"
            """,
        ]
        for (path, body) in stubs {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try ("#!/bin/bash\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        try Self.hostileStage.write(to: root.appendingPathComponent("stage"), atomically: true, encoding: .utf8)
        let script = RunnerBootstrap.gitlabRegistrationScript(
            instance: "https://git.example.com/", runners: [("kinhin-1", token)],
            binary: RunnerBootstrap.shellQuote(root.appendingPathComponent("bin/gitlab-runner").path),
            baseDir: RunnerBootstrap.shellQuote(root.appendingPathComponent("base").path), revokeBeforeJob: true)
        let q = RunnerBootstrap.shellQuote
        let wrapped = """
            export KH_ROOT=\(q(root.path)) HOME=\(q(root.path))
            export PATH=\(q(root.appendingPathComponent("bin").path)):/usr/bin:/bin
            \(script)
            wait
            """
        let result = try await Shell().run(["/bin/bash", "-c", wrapped], cwd: nil, timeout: 60)
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        let calls = try String(contentsOf: root.appendingPathComponent("calls"), encoding: .utf8)
        let log = try String(
            contentsOf: root.appendingPathComponent("base/kinhin-1/runner.log"), encoding: .utf8)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("ps4").path))
        return (calls.split(separator: "\n").map(String.init), log)
    }

    private var resetCall: String {
        "post https://git.example.com/api/v4/runners/reset_authentication_token token=\(token) argv="
    }

    func testTheTokenIsRevokedBeforeAnyStageAndKeptFromIt() async throws {
        let (calls, _) = try await run(reset: "201")

        XCTAssertTrue(calls[0].hasPrefix("runner run-single "), "\(calls)")
        XCTAssertTrue(
            calls[0].contains(
                "--shell bash --feature-flags FF_CONCRETE:false --feature-flags FF_SCRIPT_TO_STEP_MIGRATION:false"),
            calls[0])
        XCTAssertTrue(calls[1].hasPrefix(resetCall), "\(calls)")
        XCTAssertFalse(calls[1].components(separatedBy: " argv=")[1].contains("glrt-"), "a token in curl's argv")
        XCTAssertTrue(calls[1].contains("-o /dev/null"), "the answer holds the new token")
        XCTAssertEqual(calls[2], "prepare token=unset")
        XCTAssertEqual(calls[3], "job")
        XCTAssertEqual(calls.filter { $0.hasPrefix("post ") }.count, 1, "later stages do not ask again")
        XCTAssertFalse(calls.contains { $0.contains("evil.example") }, "\(calls)")
    }

    func testAnAlreadyRevokedTokenIsConfirmedWithVerify() async throws {
        let (calls, _) = try await run(reset: "403", verify: "403")

        XCTAssertTrue(calls.contains("prepare token=unset"), "\(calls)")
        XCTAssertTrue(calls.contains("job"), "\(calls)")
        XCTAssertTrue(calls.contains { $0.contains("/api/v4/runners/verify token=") }, "\(calls)")
    }

    func testNoStageRunsWhenTheTokenCannotBeRevoked() async throws {
        // A 403 for the reset alone (a proxy) while the token still verifies, and every other answer.
        for (reset, verify) in [("403", "200"), ("500", "200"), ("200", "403"), ("000", "000")] {
            let (calls, log) = try await run(reset: reset, verify: verify)

            XCTAssertFalse(calls.contains { $0.hasPrefix("prepare") || $0 == "job" }, "\(reset): \(calls)")
            XCTAssertTrue(log.contains("could not revoke the runner token"), log)
            XCTAssertTrue(calls.contains("delete"), "the runner is still removed with its live token")
        }
    }
}
