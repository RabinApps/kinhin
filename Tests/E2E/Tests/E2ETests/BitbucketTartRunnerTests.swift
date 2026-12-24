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
        /// Atlassian does not document how a step asks for this mode, so each way is tried until one works.
        private struct Way {
            let name: String
            let platform: String
            let image: String?
        }

        private static let ways = [
            Way(name: "macos label and an image", platform: "macos", image: BitbucketTartRunner.image),
            Way(name: "macos label, no image", platform: "macos", image: nil),
            // Bitbucket plans a Docker step as a clone and a build service, which is what the runner's Tart code reads.
            Way(name: "linux (Docker) label and an image", platform: "linux", image: BitbucketTartRunner.image),
        ]

        @Test("each step gets a fresh VM and the runner's credential stays on the Mac")
        func credentialStaysOutsideTheGuest() async throws {
            let blockers = await Instances.foreign(for: .tartMacOS)
            try #require(blockers.isEmpty, "no macOS VM is free on this Mac: \(blockers)")
            let fixture = try BitbucketFixture()
            do {
                try await fixture.start()
                var works: String?
                for way in Self.ways where works == nil {
                    print("[bitbucket] trying: \(way.name)")
                    if try await attempt(way, fixture: fixture) { works = way.name }
                }
                print(
                    works.map {
                        "[bitbucket] ANSWER: yes (\($0)): two steps of one runner each ran in a fresh VM"
                    } ?? "[bitbucket] ANSWER: no, in none of \(Self.ways.count) ways; the reasons are above")
            } catch {
                try? await fixture.stop()
                throw error
            }
            try await fixture.stop()
        }

        private func attempt(_ way: Way, fixture: BitbucketFixture) async throws -> Bool {
            let id = E2E.randomID()
            let host = try await BitbucketTartRunner(id: id)
            do {
                let worked = try await run(host, way, fixture: fixture, id: id)
                if !worked { await report(host, fixture) }
                await host.stop()
                #expect(await host.vms().isEmpty, "VMs were left behind")
                return worked
            } catch {
                await report(host, fixture)
                await host.stop()
                throw error
            }
        }

        private func report(_ host: BitbucketTartRunner, _ fixture: BitbucketFixture) async {
            print("[bitbucket] the runner was given a step: \(host.tookAStep)")
            print("[bitbucket] the runner's own log:\n\(host.log)")
            print("[bitbucket] its calls to tart:\n\(host.tartCalls.joined(separator: "\n"))")
            print(await fixture.diagnostics())
        }

        private func run(_ host: BitbucketTartRunner, _ way: Way, fixture: BitbucketFixture, id: String)
            async throws -> Bool
        {
            let labels = ["self.hosted", way.platform, "ke2e.tart.\(id)"]
            let runner = try await fixture.makeHostRunner(name: "ke2e-tart-\(id)", labels: labels)
            try await host.start(runner)
            try await eventually("the runner to come online", timeout: 180, interval: 2) {
                guard host.isRunning else { throw E2EError.failed("the runner stopped before it was online") }
                return try await fixture.onlineRunners().contains(runner.name) ? true : nil
            }

            for name in ["first", "second"] {
                let nonce = E2E.randomID() + E2E.randomID()
                let before = try await fixture.runStatuses().count
                let work = """
                    if [ -e "$HOME/ke2e-marker" ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
                    touch "$HOME/ke2e-marker"
                    echo "E2E-RUNNERS $(ps axww -o command= | grep -c '[o]auth.client' || true)"
                    sleep 30
                    """
                try await fixture.pushWorkflow(
                    name: name, labels: labels, nonce: nonce, image: way.image,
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
                    if statuses.count > before { status = statuses[before] }
                }
                print("[bitbucket] \(name) step: \(status); shared files read: \(scan.files), not: \(scan.unreadable)")
                #expect(found.isEmpty, "the runner's credential is in folders its guest can read: \(found)")
                guard status == "success", try await fixture.proof(nonce: nonce) != nil else { return false }

                #expect(scan.files > 0, "no shared file was read, so nothing was checked")
                #expect(try await fixture.logLines(prefix: "E2E-GUEST ").last == "E2E-GUEST fresh")
                #expect(try await fixture.logLines(prefix: "E2E-RUNNERS ").last == "E2E-RUNNERS 0")
                try await eventually("the step's VMs to be deleted", timeout: 60) {
                    await host.vms().isEmpty ? true : nil
                }
                #expect(host.isRunning, "the runner stopped after a step")
            }
            return true
        }
    }
}
