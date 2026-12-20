import E2ESupport
import Foundation
import Testing

extension Infra {
    /// An experiment, not a promise: can Atlassian's runner stay on this Mac with its credential and send each step to
    /// a fresh VM? Then a job would have no credential to take more work with, and `isolation: strict` might serve
    /// Bitbucket. No kinhin runs here. A refused or failed step is an answer too; a credential in a folder shared with
    /// a guest, a reused VM or a VM left behind fails the test.
    @Suite(
        "Bitbucket: a runner outside its job's VM", .tags(.security),
        .enabled(
            if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")
                && E2E.tartAvailable && BitbucketTartRunner.program != nil && BitbucketTartRunner.image != nil))
    struct BitbucketTartRunnerTests {
        @Test("each step gets a fresh VM and the runner's credential stays on the Mac")
        func credentialStaysOutsideTheGuest() async throws {
            let blockers = await Instances.foreign(for: .tartMacOS)
            try #require(blockers.isEmpty, "no macOS VM is free on this Mac: \(blockers)")
            let id = E2E.randomID()
            let host = try await BitbucketTartRunner(id: id)
            let fixture = try BitbucketFixture()
            do {
                try await fixture.start()
                try await run(host, fixture: fixture, id: id)
            } catch {
                print("[bitbucket] the runner's own log:\n\(host.log)")
                print("[bitbucket] its calls to tart:\n\(host.tartCalls.joined(separator: "\n"))")
                await host.stop()
                try? await fixture.stop()
                throw error
            }
            await host.stop()
            #expect(await host.vms().isEmpty, "VMs were left behind")
            try await fixture.stop()
        }

        private func run(_ host: BitbucketTartRunner, fixture: BitbucketFixture, id: String) async throws {
            let labels = ["self.hosted", "macos", "ke2e.tart.\(id)"]
            let runner = try await fixture.makeHostRunner(name: "ke2e-tart-\(id)", labels: labels)
            try await host.start(runner)
            try await eventually("the runner to come online", timeout: 180, interval: 2) {
                guard host.isRunning else { throw E2EError.failed("the runner stopped before it was online") }
                return try await fixture.onlineRunners().contains(runner.name) ? true : nil
            }

            for (index, name) in ["first", "second"].enumerated() {
                let nonce = E2E.randomID() + E2E.randomID()
                let work = """
                    if [ -e "$HOME/ke2e-marker" ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
                    touch "$HOME/ke2e-marker"
                    echo "E2E-RUNNERS $(ps axww -o command= | grep -c '[o]auth.client' || true)"
                    sleep 30
                    """
                try await fixture.pushWorkflow(
                    name: name, labels: labels, nonce: nonce, image: BitbucketTartRunner.image,
                    script: fixture.proofScript(extra: work))

                // While the step runs: the runner removes some of the shared folders afterwards.
                var scan = BitbucketTartRunner.Scan()
                var found: Set<String> = []
                var status = "waiting"
                let deadline = Date().addingTimeInterval(1200)
                while Date() < deadline, status == "running" || status == "waiting" {
                    try await Task.sleep(for: .seconds(2))
                    let next = host.scanShares(for: runner)
                    found.formUnion(next.found)
                    if next.files > scan.files { scan = next }
                    let statuses = try await fixture.runStatuses()
                    if statuses.count > index { status = statuses[index] }
                }
                print("[bitbucket] \(name) step: \(status); shared files read: \(scan.files), not: \(scan.unreadable)")
                #expect(found.isEmpty, "the runner's credential is in folders its guest can read: \(found)")

                guard status == "success", try await fixture.proof(nonce: nonce) != nil else {
                    print("[bitbucket] the runner's own log:\n\(host.log)")
                    print("[bitbucket] its calls to tart:\n\(host.tartCalls.joined(separator: "\n"))")
                    print(await fixture.diagnostics())
                    print("[bitbucket] ANSWER: no, a step did not finish in a VM of its own")
                    return
                }
                #expect(scan.files > 0, "no shared file was read, so nothing was checked")
                let guests = try await fixture.logLines(prefix: "E2E-GUEST ")
                #expect(guests == Array(repeating: "E2E-GUEST fresh", count: index + 1))
                let runners = try await fixture.logLines(prefix: "E2E-RUNNERS ")
                #expect(runners == Array(repeating: "E2E-RUNNERS 0", count: index + 1))
                try await eventually("the step's VMs to be deleted", timeout: 60) {
                    await host.vms().isEmpty ? true : nil
                }
                #expect(host.isRunning, "the runner stopped after a step")
            }
            print("[bitbucket] ANSWER: yes, two steps of one runner each ran in a fresh VM, without its credential")
        }
    }
}
