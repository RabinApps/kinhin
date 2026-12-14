import E2ESupport
import Foundation
import Testing

extension Infra {
    /// What `isolation:` promises CI jobs, judged by what two overlapping jobs see from inside their guests. Gitea on
    /// Apple containers; each proof body is `uname hostname pwd user markers`.
    @Suite("CI job isolation", .tags(.security), .enabled(if: RuntimeKind.appleContainer.isAvailable))
    struct JobIsolationTests {
        /// Both jobs leave a marker in `/tmp`, stay long enough to overlap, then count the markers they can see.
        private static let probe = """
            touch "/tmp/ke2e-marker-$E2E_NONCE"
            sleep 60
            export E2E_EXTRA="$(id -un) $(ls /tmp/ke2e-marker-* | wc -l | tr -d ' ')"
            """

        private func twoJobs(extraConfig: String) async throws -> [[String]] {
            var options = Lane.Options()
            options.maxRunners = 2
            options.extraConfig = extraConfig
            return try await Lane.with(forge: .gitea, runtime: .appleContainer, options: options) { lane in
                let nonces = [E2E.randomID() + E2E.randomID(), E2E.randomID() + E2E.randomID()]
                for (index, nonce) in nonces.enumerated() {
                    try await lane.fixture.pushWorkflow(
                        name: "probe-\(index)", runtime: .appleContainer, nonce: nonce,
                        script: lane.fixture.proofScript(extra: Self.probe))
                }
                var proofs: [[String]] = []
                for nonce in nonces {
                    let proof = try await lane.fixture.awaitProof(nonce: nonce, timeout: 600)
                    proofs.append(proof.split(separator: " ").map(String.init))
                }
                return proofs
            }
        }

        @Test("by default each runner has an instance to itself, whatever runners_per_vm says")
        func strictIsTheDefault() async throws {
            let proofs = try await twoJobs(extraConfig: "runners_per_vm: 2")
            try #require(proofs.allSatisfy { $0.count == 5 }, "\(proofs)")
            #expect(proofs[0][1] != proofs[1][1], "both jobs ran in one instance: \(proofs)")
            #expect(proofs.allSatisfy { $0[4] == "1" }, "a job saw the other's /tmp: \(proofs)")
        }

        @Test("shared with runner_sandbox: one instance, but separate users and /tmp")
        func sharedSandboxedRunnersAreSeparated() async throws {
            let proofs = try await twoJobs(extraConfig: "isolation: shared\nrunners_per_vm: 2\nrunner_sandbox: true")
            try #require(proofs.allSatisfy { $0.count == 5 }, "\(proofs)")
            #expect(proofs[0][1] == proofs[1][1], "the jobs did not share an instance: \(proofs)")
            #expect(proofs[0][3] != proofs[1][3], "both jobs ran as one user: \(proofs)")
            #expect(proofs.allSatisfy { $0[4] == "1" }, "a job saw the other's /tmp: \(proofs)")
        }
    }
}
