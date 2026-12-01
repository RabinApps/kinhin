import E2ESupport
import Foundation
import Testing

extension Infra {
    /// The pipeline view's output while a job is still running: Gitea and Forgejo have no log API, so it comes from
    /// inside the instance; GitLab serves a running job's trace itself. Judged through the real daemon and CLI.
    @Suite("Live job output", .tags(.fleet), .enabled(if: E2E.dockerAvailable, "needs Docker"))
    struct LiveOutputTests {
        static let cases: [LifecycleCase] = LifecycleCase.all.filter {
            $0.runtime == .docker && [.gitea, .forgejo, .gitlab].contains($0.forge)
        }

        @Test("a running job's output reaches `kinhin pipeline --log` before the job ends", arguments: cases)
        func outputArrivesWhileTheJobRuns(_ cell: LifecycleCase) async throws {
            try await Lane.with(forge: cell.forge, runtime: cell.runtime) { lane in
                let nonce = E2E.randomID() + E2E.randomID()
                // The marker is computed, so it appears in the job's output but not in its echoed command line.
                try await lane.fixture.pushWorkflow(
                    name: "live", runtime: cell.runtime, nonce: nonce,
                    script: lane.fixture.proofScript(extra: "echo LIVE-$((7*6))-$E2E_NONCE; sleep 90"))
                let marker = "LIVE-42-\(nonce)"

                let notes = Notes()
                let started = Date()
                let seen: String
                do {
                    seen = try await eventually("the job's output in pipeline --log", timeout: 300, interval: 3) {
                        let result = try await lane.sandbox.kinhin(["pipeline", "--log"], timeout: 60)
                        notes.set("last `pipeline --log` (exit \(result.status)): \(result.output.prefix(600))")
                        if result.ok && result.stdout.contains(marker) { return result.stdout }
                        // Evidence for a failure, taken while the job is still running and its guest still exists.
                        if Date().timeIntervalSince(started) > 50, !notes.hasGuestSnapshot {
                            notes.markGuestSnapshot()
                            notes.keep(
                                "pipeline --json: \(try await lane.sandbox.kinhin(["pipeline", "--json"], timeout: 60).output.prefix(600))"
                            )
                            let names = try await Shell.run("docker", ["ps", "--format", "{{.Names}}"]).trimmedStdout
                            for name in names.split(separator: "\n")
                            where name.hasPrefix("kinhin") || name.contains("ke2e") {
                                let look = try await Shell.run(
                                    "docker",
                                    [
                                        "exec", String(name), "sh", "-c",
                                        "ls -la /opt/gitea-runner/run-* /opt/gitea-runner/run-*/joblogs 2>&1; "
                                            + "cat /opt/gitea-runner/run-*/config.yaml 2>&1; "
                                            + "tail -c 800 /opt/gitea-runner/run-*/daemon.log 2>&1; "
                                            + "ls -la /opt/actions-runner*/_diag/pages 2>&1 | head",
                                    ])
                                notes.keep("guest \(name): \(look.output.prefix(2500))")
                            }
                        }
                        return nil as String?
                    }
                } catch {
                    throw E2EError.failed("\(error)\n--- evidence ---\n\(notes.all)")
                }
                #expect(seen.contains(marker))

                // Seen while the job was still running: it sleeps 90 s after printing, and the forge agrees.
                let statuses = try await lane.fixture.runStatuses()
                #expect(statuses.contains("running"), "the output arrived only after the job ended: \(statuses)")

                // Nothing the daemon holds for the pane may leak the forge token.
                let token = await lane.fixture.token
                #expect(!seen.contains(token), "the live output printed the forge token")

                _ = try await lane.fixture.awaitProof(nonce: nonce, timeout: 300)
            }
        }
    }
}

/// What the polling saw, for a failure message.
private final class Notes: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private var snapshotTaken = false
    private var kept: [String] = []
    /// The latest observation only.
    func set(_ line: String) { lock.withLock { lines = [line] } }
    /// A one-off snapshot that stays.
    func keep(_ line: String) { lock.withLock { kept.append(line) } }
    var all: String { lock.withLock { (kept + lines).joined(separator: "\n") } }
    var hasGuestSnapshot: Bool { lock.withLock { snapshotTaken } }
    func markGuestSnapshot() { lock.withLock { snapshotTaken = true } }
}
