import E2ESupport
import Foundation
import Testing

extension Infra {
    /// An experiment, not a promise: does a step outlive its runner's record? If it does, kinhin could hold a step until
    /// it has deleted the runner, as it disables an Azure agent, and `isolation: strict` might serve Bitbucket. Either
    /// answer passes; the test fails only when it learned nothing.
    @Suite(
        "Bitbucket: deleting a runner while it works", .tags(.security),
        .enabled(if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")))
    struct BitbucketRunnerDeletionTests {
        /// The runner's own lines about steps and refusals, without anything else it logs.
        private static let runnerLog = #"""
            cat /opt/bitbucket-runners/*/runner.log "$HOME"/bitbucket-runners/*/runner.log 2>/dev/null \
              | grep -E 'Executing step\.|Executing build script|Completing step|Finished executing step|Updating runner state| (401|403|404) |Unauthorized|Forbidden|Not Found' \
              | grep -viE 'secret|token|bearer' | cut -c 1-200 | tail -n 40
            """#

        @Test("whether a step finishes and reports after its runner is deleted")
        func stepOutlivesItsRunner() async throws {
            let runtime = RuntimeKind.docker
            try #require(runtime.isAvailable)
            try await Lane.with(forge: .bitbucket, runtime: runtime) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                let nonce = E2E.randomID() + E2E.randomID()
                // Output before and after the deletion, then the proof: shows which part of the log still arrives.
                let work = "for i in 1 2 3 4 5 6 7 8 9; do echo \"TICK $i\"; sleep 10; done"
                try await fixture.pushWorkflow(
                    name: "deleted", runtime: runtime, nonce: nonce, script: fixture.proofScript(extra: work))

                // The runner that took the step, by its own log: Bitbucket does not say. Its script must be running: a
                // runner deleted while it still sets the step up cannot read it and ends it with an error (2026-12-19).
                let name = try await eventually("a runner to run the step's script", timeout: 240, interval: 1) {
                    for name in await Instances.docker(image: lane.image)
                    where try await Self.log(of: name).contains("Executing build script") { return name }
                    return nil
                }
                let uuid = try #require(try await fixture.runnerID(named: name))

                // kinhin deletes the instance of a runner that is gone from the list, so it must not be watching.
                lane.daemon?.kill()
                let answer = try await fixture.deleteRunner(uuid, as: .administrator)
                print("[bitbucket] deleting the working runner: \(answer)")
                try #require((200..<300).contains(answer), "the runner was not deleted")
                #expect(try await fixture.runnerID(named: name) == nil, "still listed after it was deleted")

                var status = "running"
                let deadline = Date().addingTimeInterval(480)
                while Date() < deadline, status == "running" || status == "waiting" {
                    try await Task.sleep(for: .seconds(3))
                    status = try await fixture.runStatuses().first ?? "unknown"
                }
                let proof = try await fixture.proof(nonce: nonce)
                let ticks = try await fixture.logLines(prefix: "TICK ").count
                print("[bitbucket] the step's result after its runner was deleted: \(status)")
                print("[bitbucket] its log: \(ticks) of 9 lines, last line \(proof == nil ? "missing" : "there")")
                let containers = await Instances.docker(image: lane.image)
                print("[bitbucket] the container is still there: \(containers.contains(name))")
                print("[bitbucket] the runner's own log:\n\(try await Self.log(of: name))")
                print(await fixture.diagnostics())
                print(
                    status == "success" && proof != nil
                        ? "[bitbucket] ANSWER: yes, a step outlives its runner's record"
                        : "[bitbucket] ANSWER: no, a step does not finish normally once its runner is deleted")
            }
        }

        private static func log(of container: String) async throws -> String {
            try await Shell.run("docker", ["exec", container, "sh", "-c", runnerLog], timeout: 30).trimmedStdout
        }
    }
}
