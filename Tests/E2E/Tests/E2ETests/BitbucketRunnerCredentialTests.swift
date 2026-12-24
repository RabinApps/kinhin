import E2ESupport
import Foundation
import Testing

extension Infra {
    /// What decides whether `isolation: strict` can serve Bitbucket: whether a runner can be closed to further steps, and
    /// whether a step can reach its runner's credential. It prints facts; nothing is claimed about `strict` yet.
    @Suite(
        "Bitbucket: what a runner's own credential can do", .tags(.security),
        .enabled(if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")))
    struct BitbucketRunnerCredentialTests {
        @Test("whether a runner can be disabled, and what its credential may change")
        func runnerCredential() async throws {
            let fixture = try BitbucketFixture()
            try await fixture.start()
            var failure: Error?
            do { try await Self.probeCredential(fixture) } catch { failure = error }
            do { try await fixture.stop() } catch { failure = failure ?? error }
            if let failure { throw failure }
        }

        private static func probeCredential(_ fixture: BitbucketFixture) async throws {
            let run = E2E.randomID()
            let thief = try await fixture.makeProbeRunner(name: "ke2e-probe-\(run)-a")
            let other = try await fixture.makeProbeRunner(name: "ke2e-probe-\(run)-b")
            print("[bitbucket] token lifetime: \(thief.tokenLifetime.map { "\($0)s" } ?? "not stated")")
            print("[bitbucket] new runner's state: \(try await fixture.runnerState(thief.uuid) ?? "none")")

            let disabled = try await fixture.setState("DISABLED", of: thief.uuid, as: .administrator)
            print("[bitbucket] disabling, as the account: \(disabled)")
            print("[bitbucket] state afterwards: \(try await fixture.runnerState(thief.uuid) ?? "none")")
            let undone = try await fixture.setState("ONLINE", of: thief.uuid, as: .runner(thief))
            print("[bitbucket] enabling itself again, as the runner: \(undone)")
            print("[bitbucket] state afterwards: \(try await fixture.runnerState(thief.uuid) ?? "none")")

            let added = try await fixture.addRunner(as: .runner(thief), name: "ke2e-probe-\(run)-c")
            let removed = try await fixture.deleteRunner(other.uuid, as: .runner(thief))
            let control = try await fixture.deleteRunner(other.uuid, as: .administrator)
            print("[bitbucket] as the runner, add: \(added), delete another: \(removed) (as the account: \(control))")
            #expect((200..<300).contains(control) || control == 404)
            withKnownIssue("a runner's credential may manage runners", isIntermittent: true) {
                #expect(added >= 400 && removed >= 400)
            }
        }

        /// The secret is looked for by its option name and never printed. `start.sh` takes `--OAuthClientSecret` and
        /// then becomes `java`, which carries it as a `-D` property.
        private static let look = #"""
            me="$(id -un)"; seen=no; chain=""
            for p in /proc/[0-9]*; do
              if tr '\0' '\n' < "$p/cmdline" 2>/dev/null | grep -qE -- '^(--OAuthClientSecret$|-Dbitbucket\.pipelines\.runner\.oauth\.client\.secret=.)'; then
                seen="yes (process of $(stat -c %U "$p"))"
              fi
            done
            p=$$
            while [ "$p" -gt 1 ] 2>/dev/null; do
              chain="$chain $(cat "/proc/$p/comm")/$(stat -c %U "/proc/$p")"
              p="$(awk '/^PPid/ {print $2}' "/proc/$p/status")"
            done
            echo "FACT user: $me"
            echo "FACT runner secret in process arguments: $seen"
            echo "FACT parents: $chain"
            echo "FACT shell: $(readlink /proc/$$/exe), script: $(tr '\0' ' ' < /proc/$$/cmdline | grep -v -i secret)"
            echo "FACT step variables: $(env | cut -d= -f1 | grep -E '^(BITBUCKET|CI)' | sort | tr '\n' ' ')"
            echo "FACT work directory: $(stat -c '%U %a' .) $PWD"
            E2E_EXTRA="secret-readable=$seen user=$me"
            sleep 60
            """#

        /// The step is long enough to disable its runner while it works; the second one must then find another runner.
        @Test("what a step can see, and whether it survives its runner being disabled")
        func stepOnARealRunner() async throws {
            let runtime = RuntimeKind.docker
            try #require(runtime.isAvailable)
            try await Lane.with(forge: .bitbucket, runtime: runtime) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                let first = E2E.randomID() + E2E.randomID()
                try await fixture.pushWorkflow(
                    name: "look", runtime: runtime, nonce: first, script: fixture.proofScript(extra: Self.look))
                try await eventually("the step to run", timeout: 480, interval: 3) {
                    let statuses = try await fixture.runStatuses()
                    guard !statuses.contains("failure") else { throw E2EError.failed("the step failed") }
                    return statuses.contains("running") && !Instances.named(in: lane.sandbox.log()).isEmpty ? true : nil
                }
                for name in Instances.named(in: lane.sandbox.log()) {
                    guard let uuid = try await fixture.runnerID(named: name) else { continue }
                    let answers = try await fixture.setState("DISABLED", of: uuid, as: .administrator)
                    print("[bitbucket] disabling the working runner: \(answers)")
                    print("[bitbucket] its state: \(try await fixture.runnerState(uuid) ?? "none")")
                }
                let proof = try await fixture.awaitProof(nonce: first, timeout: 480)
                print("[bitbucket] the step finished: \(proof)")
                for line in try await fixture.logLines(prefix: "FACT ") { print("[bitbucket] \(line.dropFirst(5))") }
            }
        }
    }
}
