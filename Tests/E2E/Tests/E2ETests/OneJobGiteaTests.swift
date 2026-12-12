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
    /// `isolation: strict` promises one job per runner: `kinhin` always registers a Gitea/Forgejo runner with
    /// `--ephemeral`, and the agent always deletes its own `.runner` file the moment it is handed a task — before
    /// the job's own script starts — whatever the server's answer was. So a job cannot read that credential at all
    /// (checked below), on an enforced server or not: `--ephemeral` changes what the *server* does with the
    /// identity, not what the local agent does with its own file.
    ///
    /// The real exploit is structural, not something job code can read and replay: on a server that does not honor
    /// `--ephemeral` (Gitea < 1.24, Forgejo < 15), the runner process itself stays registered after its job, so a
    /// second, unrelated queued job can be handed to the *same* runner — landing in the instance kinhin is about to
    /// delete, which just ran a different job's code — before the idle-grace teardown catches up with it. On an
    /// enforced server the runner is gone the moment its job ends, so the next job always lands on a fresh instance.
    /// `maxRunners: 1` keeps exactly one instance alive at a time, so "the next job reuses the first job's instance"
    /// is exactly what "took a second job" means here.
    @Suite("One job per runner: Gitea and Forgejo", .tags(.security), .enabled(if: OneJob.runtime.isAvailable))
    struct OneJobGiteaTests {
        private static let warning = "one job per runner is not enforced"

        /// Whether the job can find the runner's own registration file (its per-runner credential). `$E2E_EXTRA`
        /// carries the finding into the proof body.
        private static let credentialCheck = #"""
            F=$(find /opt/gitea-runner -name .runner 2>/dev/null | head -1)
            E2E_EXTRA="credential_readable=$([ -n "$F" ] && echo yes || echo no)"
            """#

        @Test("a second queued job cannot land on a runner that already ran one", arguments: OneJobServer.all)
        func secondJob(server: OneJobServer) async throws {
            var options = Lane.Options()
            options.forgeImage = server.image
            options.maxRunners = 1
            options.extraConfig = "healing:\n  auto: none"
            try await Lane.with(forge: server.forge, runtime: OneJob.runtime, options: options) { lane in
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
                #expect(credentialReadable == "credential_readable=no", "a job could read its own runner's credential")

                let secondReport = try await fixture.awaitProof(nonce: second, timeout: 600)
                let secondWords = secondReport.split(separator: " ").map(String.init)
                let sameInstance = firstWords[1] == secondWords[1]
                print(
                    "[\(server.image)] job 1 host \(firstWords[1]), job 2 host \(secondWords[1]), "
                        + "reused=\(sameInstance)")
                let log = lane.sandbox.log()

                if server.enforced {
                    #expect(!sameInstance, "job 2 landed on job 1's runner on a server that enforces one job")
                    #expect(!log.contains(Self.warning), "\(lane.logTail())")
                } else {
                    // This is the real limitation docs/security.md and docs/isolation.md describe: kinhin warns
                    // about it, `doctor` reports it, and the second job can land on the first job's own instance.
                    #expect(log.contains(Self.warning), "\(lane.logTail())")
                    let doctor = try await lane.sandbox.kinhin(["doctor", "--json"])
                    #expect(doctor.output.contains("one job per runner is not enforced"), "\(doctor.output)")
                }
            }
        }
    }
}
