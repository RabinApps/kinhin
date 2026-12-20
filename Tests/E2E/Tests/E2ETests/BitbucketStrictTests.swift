import E2ESupport
import Foundation
import Testing

extension Infra {
    /// `isolation: strict` on Bitbucket: the runner stays on this Mac with its credential, and each step gets a fresh
    /// macOS VM. The judge is Bitbucket and the step itself, not kinhin's view of events.
    @Suite(
        "Bitbucket under strict", .tags(.security, .lifecycle),
        .enabled(
            if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")
                && RuntimeKind.tartMacOS.isAvailable))
    struct BitbucketStrictTests {
        /// Prints what the step finds in its guest, then stays long enough to be seen from outside.
        private static let look = """
            if [ -e "$HOME/ke2e-marker" ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
            touch "$HOME/ke2e-marker"
            echo "E2E-RUNNERS $(ps axww -o command= | grep -c '[o]auth.client' || true)"
            gateway="$(route -n get default | awk '/gateway/ {print $2}')"
            if nc -z -G 3 "$gateway" 22 2>/dev/null; then echo "E2E-MAC reachable"; else echo "E2E-MAC closed"; fi
            sleep 20
            """

        /// Waits until only runners that had no job yet are online. One that had a job is about to be replaced, and
        /// Bitbucket fails a step that comes while none is online; the two VM slots of a Mac leave no room for an overlap.
        private static func freshRunner(
            _ fixture: BitbucketFixture, after used: Set<String>
        ) async throws -> Set<String> {
            try await eventually("a runner without a job to be online", timeout: 480, interval: 3) {
                let online = Set(try await fixture.onlineRunners())
                return online.isEmpty || !online.isDisjoint(with: used) ? nil : used.union(online)
            }
        }

        /// What the helpers and their runners logged about the network: the relay's refusals, and the runner's own
        /// failures to reach Bitbucket through it or around it. A runner that cannot get out never comes online, and
        /// without these lines that looks like a slow fleet.
        private static func networkTrouble(_ lane: Lane, transient: Bool = true) -> [String] {
            let base = lane.sandbox.supportDirectory.appendingPathComponent("outside-runners")
            guard let files = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else {
                return []
            }
            // Refused by the relay, refused a tunnel, or a connection the sandbox stopped because it went around the relay.
            var signs = [
                "network relay refused", "HttpProxyConnectException", "Unexpected response code for CONNECT",
                "failed: Operation not permitted", "SocketException: Operation not permitted",
            ]
            // Also what a short outage of Bitbucket or DNS would cause.
            if transient { signs += ["UnknownHostException", "Connection refused", "ConnectTimeoutException"] }
            return files.compactMap { $0 as? URL }.filter {
                ["helper.log", "runner.log"].contains($0.lastPathComponent)
            }
            .flatMap { file in
                // A log that is gone has nothing to say.
                let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
                return text.split(separator: "\n").filter { line in signs.contains { line.contains($0) } }
                    .suffix(20).map { "\(file.lastPathComponent): \($0)" }
            }
        }

        @Test("jobs run in fresh, sealed VMs, a failing one included, and nothing is left behind")
        func jobsRunOutsideTheRunner() async throws {
            var options = Lane.Options()
            options.minRunners = 1
            options.maxRunners = 1
            options.extraConfig = "isolation: strict"
            options.startDaemon = false
            try await Lane.with(forge: .bitbucket, runtime: .tartMacOS, options: options) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                // The runner itself runs on the Mac, from the same install a host route uses.
                let installed = try await lane.sandbox.kinhin(["setup", "repair", "host-agent"], timeout: 900)
                try #require(installed.ok, "host agent install failed: \(installed.output)")
                try await lane.startDaemon()

                var used: Set<String>
                do {
                    used = try await Self.freshRunner(fixture, after: [])
                } catch {
                    let trouble = Self.networkTrouble(lane)
                    Issue.record(
                        "no runner came online; its network: \(trouble.isEmpty ? ["nothing logged"] : trouble)")
                    throw error
                }
                // The second follows at once, so it meets the runner of the first: that one has to serve it as well.
                for name in ["first", "second"] {
                    let (_, proof) = try await lane.runJob(name: name, extraStep: Self.look, timeout: 900)
                    print("[bitbucket] strict, \(name): \(proof)")
                    #expect(proof.hasPrefix("Darwin"))
                    #expect(!proof.contains(ProcessInfo.processInfo.hostName), "the job ran on the Mac: \(proof)")
                    #expect(try await fixture.logLines(prefix: "E2E-GUEST ").last == "E2E-GUEST fresh")
                    #expect(try await fixture.logLines(prefix: "E2E-RUNNERS ").last == "E2E-RUNNERS 0")
                    #expect(try await fixture.logLines(prefix: "E2E-MAC ").last == "E2E-MAC closed")
                }

                let runners = try await fixture.logLines(prefix: "Runner name: ")
                #expect(runners.count == 2 && Set(runners).count == 1, "not one runner for both steps: \(runners)")

                used = try await Self.freshRunner(fixture, after: used)
                try await lane.fixture.pushWorkflow(
                    name: "boom", runtime: .tartMacOS, nonce: E2E.randomID(), script: "exit 1")
                try await eventually("Bitbucket to report the step failed", timeout: 900, interval: 4) {
                    try await fixture.runStatuses().last == "failure" ? true : nil
                }
                _ = try await Self.freshRunner(fixture, after: used)
                let (_, proof) = try await lane.runJob(name: "after-failure", timeout: 900)
                #expect(proof.hasPrefix("Darwin"), "the fleet did not recover from a failed step")

                try await eventually("the step's VM to be deleted", timeout: 240, interval: 3) {
                    await Instances.tartClones(prefix: Instances.ownPrefix).isEmpty ? true : nil
                }
                // Every connection of the runner went through the relay, and the relay refused none of them.
                let trouble = Self.networkTrouble(lane, transient: false)
                #expect(trouble.isEmpty, "the runner's network: \(trouble)")
                let token = await fixture.token
                #expect(!lane.sandbox.log().contains(token), "the access token leaked into the log")
                #expect(lane.daemon?.isRunning == true)
                print("[bitbucket] ANSWER: yes, kinhin runs Bitbucket steps under isolation: strict")
            }
        }
    }
}
