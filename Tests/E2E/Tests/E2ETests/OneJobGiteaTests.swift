import E2ESupport
import Foundation
import Testing

/// A server and whether it can hold a runner to one job: Gitea 1.24+ and Forgejo 15+ do.
struct OneJobServer: Sendable, CustomTestStringConvertible {
    let forge: ForgeKind
    let image: String
    let enforced: Bool
    var testDescription: String { image }

    /// `KINHIN_E2E_ONE_JOB_IMAGES` (comma separated) narrows the list.
    static let all: [OneJobServer] = [
        OneJobServer(forge: .gitea, image: "gitea/gitea:1.23", enforced: false),
        OneJobServer(forge: .gitea, image: "gitea/gitea:1.24", enforced: true),
        OneJobServer(forge: .gitea, image: "gitea/gitea:1.26", enforced: true),
        OneJobServer(forge: .forgejo, image: "codeberg.org/forgejo/forgejo:11", enforced: false),
        OneJobServer(forge: .forgejo, image: "codeberg.org/forgejo/forgejo:15", enforced: true),
    ].filter { E2E.selected("KINHIN_E2E_ONE_JOB_IMAGES", $0.image) }
}

/// Where the one-job suites run their runners: Apple containers, or with `KINHIN_E2E_LINUX_HOST=1` the Docker runtime
/// of a Linux host.
enum OneJob {
    static let runtime: RuntimeKind = E2E.linuxHost ? .docker : .appleContainer
}

extension Infra {
    /// `isolation: strict` promises one job per runner. On Gitea 1.24+ and Forgejo 15+ the server removes an ephemeral
    /// runner when its job ends, so the next job lands on a fresh instance. An older server ignores the flag and keeps
    /// the runner's credential valid for good, so `strict` starts no runner for it. `OneJobReplayTests` attacks the
    /// credential itself.
    @Suite("One job per runner: Gitea and Forgejo", .tags(.security), .enabled(if: OneJob.runtime.isAvailable))
    struct OneJobGiteaTests {
        private static let refusal = "isolation: strict refuses"

        /// Whether the job can find the runner's own registration file (its per-runner credential). `$E2E_EXTRA`
        /// carries the finding into the proof body.
        private static let credentialCheck = #"""
            F=$(find /opt/gitea-runner -name .runner 2>/dev/null | head -1)
            E2E_EXTRA="credential_readable=$([ -n "$F" ] && echo yes || echo no)"
            """#

        @Test("each job gets its own runner", arguments: OneJobServer.all.filter(\.enforced))
        func secondJob(server: OneJobServer) async throws {
            try await Lane.with(forge: server.forge, runtime: OneJob.runtime, options: Self.options(server)) { lane in
                let fixture = try #require(lane.fixture as? GiteaFixture)
                let first = E2E.randomID() + E2E.randomID()
                let second = E2E.randomID() + E2E.randomID()
                // One push: the first job is taken immediately, and the second waits in the queue while it runs.
                try await fixture.pushJobs(
                    name: "one-job", labels: fixture.jobLabels(for: OneJob.runtime),
                    jobs: [
                        (id: "first", nonce: first, script: fixture.proofScript(extra: Self.credentialCheck)),
                        (id: "second", nonce: second, script: fixture.proofScript(extra: "")),
                    ])

                let firstReport = try await fixture.awaitProof(nonce: first, timeout: 600)
                let firstWords = firstReport.split(separator: " ").map(String.init)
                let credentialReadable = firstWords.first { $0.hasPrefix("credential_readable=") }
                print("[\(server.image)] job 1: \(firstWords.last ?? firstReport)")
                #expect(credentialReadable == "credential_readable=no", "a job could read its runner's .runner file")

                let secondReport = try await fixture.awaitProof(nonce: second, timeout: 600)
                let secondWords = secondReport.split(separator: " ").map(String.init)
                print("[\(server.image)] job 1 host \(firstWords[1]), job 2 host \(secondWords[1])")
                #expect(firstWords[1] != secondWords[1], "job 2 landed on job 1's runner")
                #expect(!lane.sandbox.log().contains(Self.refusal), "\(lane.logTail())")
            }
        }

        @Test(
            "a server that cannot hold a runner to one job gets no runner",
            arguments: OneJobServer.all.filter { !$0.enforced })
        func refused(server: OneJobServer) async throws {
            try await Lane.with(forge: server.forge, runtime: OneJob.runtime, options: Self.options(server)) { lane in
                let fixture = try #require(lane.fixture as? GiteaFixture)
                let nonce = E2E.randomID() + E2E.randomID()
                try await fixture.pushWorkflow(
                    name: "one-job", runtime: OneJob.runtime, nonce: nonce, script: fixture.proofScript(extra: ""))
                _ = try await eventually("kinhin to say it refuses the server", timeout: 120, interval: 3) {
                    lane.sandbox.log().contains(Self.refusal) ? true : nil
                }
                try await Task.sleep(for: .seconds(45))
                #expect(try await fixture.proof(nonce: nonce) == nil, "a job ran on a refused server")
                #expect(await Instances.running(OneJob.runtime, image: lane.image).isEmpty)
                #expect(try await fixture.registeredRunners().isEmpty)
                let doctor = try await lane.sandbox.kinhin(["doctor", "--json"])
                #expect(doctor.output.contains("cannot limit a runner to one job"), "\(doctor.output)")
            }
        }

        private static func options(_ server: OneJobServer) -> Lane.Options {
            var options = Lane.Options()
            options.forgeImage = server.image
            options.maxRunners = 1
            options.extraConfig = "healing:\n  auto: none"
            return options
        }
    }
}
