import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `isolation: strict` on Azure DevOps: no job code runs before the host has let the job go.
final class AzureHoldScriptTests: XCTestCase {
    private func forge() -> AzureDevOpsForge {
        AzureDevOpsForge(
            credentials: ForgeCredentials(
                forge: .azuredevops, token: "pat", scope: "Pool", instance: "https://dev.azure.com/acme"),
            labels: ["kinhin"],
            client: AzureDevOpsClient(
                credentials: AzureDevOpsCredentials(
                    token: "pat", scope: "Pool", instance: "https://dev.azure.com/acme")),
            pool: AzureDevOpsPool(id: 12, name: "Pool"))
    }

    private func route(_ mode: IsolationMode) -> RepoRoute {
        RepoRoute(
            repo: "acme", image: "img", ephemeral: true, bootTimeout: 30, isolation: .make(mode, explicit: false))
    }

    func testOnlyStrictGuestsHoldTheirJob() async throws {
        let tart = TartRuntime(tart: FakeTart(), bootTimeout: { 30 })
        let docker = DockerRuntime(shell: FakeShell(), image: "img", cpus: 2, memoryGB: 4)
        for mode in IsolationMode.allCases {
            for script in [
                try await tart.registrationScript(
                    forge: forge(), token: "pat", runnerTokens: [:], name: "kinhin-1", runnerCount: 1,
                    route: route(mode), labels: nil),
                try await docker.registrationScript(
                    forge: forge(), token: "pat", runnerTokens: [:], name: "kinhin-1", runnerCount: 1,
                    route: route(mode), labels: nil),
            ] {
                let strict = mode == .strict
                XCTAssertEqual(script.contains("bin/Agent.Worker.real"), strict, script)
                XCTAssertEqual(script.contains("agent.disableupdate=1"), strict, script)
                XCTAssertEqual(script.contains("./run.sh --once"), !strict, "run.sh starts an updated agent again")
            }
        }
    }

    func testAStrictInstanceWithSeveralRunnersIsRefused() async {
        do {
            _ = try await TartRuntime(tart: FakeTart(), bootTimeout: { 30 }).registrationScript(
                forge: forge(), token: "pat", runnerTokens: [:], name: "kinhin-1", runnerCount: 2,
                route: route(.strict), labels: nil)
            XCTFail("expected a refusal")
        } catch {
            XCTAssertTrue("\(error)".contains("one unsandboxed runner"), "\(error)")
        }
    }

    // MARK: - The scripts under bash

    /// A stub agent whose listener starts the worker as the real one does: by path, with a pipe's descriptor as an
    /// argument and the job's message already in the pipe.
    private struct Guest {
        let root: URL
        var log: String { (try? String(contentsOf: root.appendingPathComponent("log"), encoding: .utf8)) ?? "" }

        /// The scripts name a fixed guest directory; here it is a private one.
        func local(_ script: String) -> String {
            script.replacingOccurrences(
                of: RunnerBootstrap.azureHoldDirectory, with: root.appendingPathComponent("hold").path)
        }

        func run(_ script: String, seconds: Int) async throws -> ShellResult {
            let prefix = "export HOLD_LOG='\(root.path)/log' KINHIN_HOLD_SECONDS=\(seconds)\n"
            return try await Shell().run(["/bin/bash", "-c", prefix + local(script)], cwd: root, timeout: 60)
        }

        func has(_ marker: String) -> Bool {
            FileManager.default.fileExists(atPath: root.appendingPathComponent("hold/\(marker)").path)
        }
    }

    private func makeGuest() throws -> Guest {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("azure-hold-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }  // best-effort scratch cleanup
        let stubs = [
            "template/config.sh": "exit 0",
            "template/bin/Agent.Listener": """
            printf '%s\\n' "listener $* update=$(env | grep -c '^agent.disableupdate=1$') $VSTS_AGENT_CHANNEL_TIMEOUT" \
              >> "$HOLD_LOG"
            exec 7< <(printf 'secret message')
            "$PWD/bin/Agent.Worker" spawnclient 7
            echo "worker exit $?" >> "$HOLD_LOG"
            """,
            "template/bin/Agent.Worker": """
            echo "job ${0##*/} $1 $(cat <&"$2")" >> "$HOLD_LOG"
            exit 100
            """,
        ]
        for (path, body) in stubs {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try ("#!/bin/bash\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        return Guest(root: root)
    }

    private func registration(_ guest: Guest) -> String {
        let q = RunnerBootstrap.shellQuote
        return RunnerBootstrap.azureRegistrationScript(
            organization: "https://dev.azure.com/acme", token: "pat", pool: "Pool", runnerNames: ["kinhin-1"],
            capabilities: [], template: q(guest.root.appendingPathComponent("template").path),
            baseDir: q(guest.root.appendingPathComponent("agents").path), copy: .archive, holdBeforeJob: true)
    }

    func testTheJobWaitsForTheReleaseAndKeepsItsMessage() async throws {
        let guest = try makeGuest()
        let started = try await guest.run(registration(guest), seconds: 30)
        XCTAssertTrue(started.succeeded, started.stderr)
        try await waitUntil(timeout: 10) { guest.has("held") }
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(guest.log, "listener run --once update=1 300\n", "no job code before the release")

        let released = try await guest.run(RunnerBootstrap.azureReleaseScript, seconds: 5)
        XCTAssertEqual(released.exitCode, 0, released.stderr)
        try await waitUntil(timeout: 10) { guest.log.contains("worker exit") }
        XCTAssertTrue(guest.log.contains("job Agent.Worker.real spawnclient secret message\n"), guest.log)
        XCTAssertTrue(guest.log.contains("worker exit 100"), "the worker's own exit code: \(guest.log)")

        let again = try await guest.run(RunnerBootstrap.azureReleaseScript, seconds: 0)
        XCTAssertEqual(again.exitCode, 0, "an adopting daemon may release again")
    }

    func testAJobNobodyReleasesNeverRuns() async throws {
        let guest = try makeGuest()
        let started = try await guest.run(registration(guest), seconds: 1)
        XCTAssertTrue(started.succeeded, started.stderr)
        try await waitUntil(timeout: 15) { guest.log.contains("worker exit 1\n") }
        XCTAssertFalse(guest.log.contains("job "), guest.log)
    }

    /// The holding worker can be lost to a self-update: the host has to hear about it, not take it for a release.
    func testReleasingAnAgentThatHoldsNothingFails() async throws {
        let guest = try makeGuest()
        try FileManager.default.createDirectory(
            at: guest.root.appendingPathComponent("hold"), withIntermediateDirectories: true)
        let result = try await guest.run(RunnerBootstrap.azureReleaseScript, seconds: 1)
        XCTAssertEqual(result.exitCode, RunnerBootstrap.azureNotHeldExit)
        XCTAssertFalse(guest.has("released"))
    }
}
