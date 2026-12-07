import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The per-slot exit watch on a deregistering forge with two runners per VM. A slot the registration deadline drops is
/// taken back when a fresh read shows it online, and a slot that appeared and finished before the deadline is not a
/// failed registration. Both drive `awaitRunnerExit` directly over a scripted forge.
final class DeregisteredSlotWatchTests: XCTestCase {
    /// A deregistering forge whose runner listing is scripted. The watch's regular polls read `cached`; its
    /// confirmations read `fresh`, so a test can make the two reads disagree.
    final class ScriptedForge: Forge {
        struct Script: Sendable {
            var cached: [ForgeRunner] = []
            var fresh: [ForgeRunner] = []
            /// Fresh confirmations answered so far; a test waits on it to know the watch reached a decision.
            var freshReads = 0
        }

        let script = Mutex(Script())

        func set(cached: [ForgeRunner], fresh: [ForgeRunner]) {
            script.withLock {
                $0.cached = cached
                $0.fresh = fresh
            }
        }

        var freshReads: Int { script.withLock { $0.freshReads } }

        var id: ForgeID { .gitea }
        var name: String { "gitea" }
        var credentials: ForgeCredentials {
            .gitea(token: "t", scope: "team/repo", instance: "https://git.example.com")
        }
        var labels: [String] { ["macos:host"] }
        var registration: ForgeRegistration { .sharedLongLived }
        var exitSemantics: ForgeExitSemantics { .deregisters }
        func registrationURL() -> String { "https://git.example.com" }
        func mintRegistrationToken() async throws -> String { "rt" }
        func runners() async throws -> [ForgeRunner] { script.withLock { $0.cached } }
        func freshRunners() async throws -> [ForgeRunner] {
            script.withLock {
                $0.freshReads += 1
                return $0.fresh
            }
        }
        func deleteRunner(id: String) async throws {}
        func queuedJobs() async throws -> [ForgeJob] { [] }
        func runningJobs() async throws -> [ForgeJob] { [] }
    }

    private let instance = "kinhin-dr1"
    private let slot1 = "kinhin-dr1-r1"
    private let slot2 = "kinhin-dr1-r2"

    /// Two runners per VM; a one-second registration deadline keeps the tests short.
    private func makeEngine(tart: FakeTart, telemetry: RecordingTelemetryBackend) -> FleetEngine {
        var config = makeTestConfig()
        config.runnersPerVM = 2
        config.vmBootTimeout = 1
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "t" }, exitWatchInterval: .milliseconds(20),
            watchdog: Watchdog(livenessInterval: .seconds(3600), registrationGrace: .milliseconds(200)))
        dependencies.telemetry = Telemetry(backend: telemetry)
        return FleetEngine(
            config: config, github: FakeGitHub(), tart: tart, store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: dependencies)
    }

    private func addInstance(to engine: FleetEngine, tart: FakeTart) {
        var record = VMRecord(id: instance, phase: .ready)
        record.runtimeID = .tart
        engine.store.upsert(record)
        tart.vms[instance] = TartVM(name: instance, source: "base", status: "running")
    }

    private func isGone(_ engine: FleetEngine) -> Bool {
        !engine.store.all.contains { $0.id == instance }
    }

    /// A busy runner online for the watch.
    private func busy(_ name: String, id: String) -> ForgeRunner {
        ForgeRunner(id: id, name: name, busy: true, online: true)
    }

    /// Slot 1 runs; slot 2 never registers, so the deadline drops it. Then slot 1 finishes and is deregistered while
    /// slot 2 comes online busy on the fresh read: the VM must stay, because slot 2 is running a job.
    func testLateBusySlotKeepsTheVMWhenTheCompletionReadSeesIt() async throws {
        let forge = ScriptedForge()
        forge.set(cached: [busy(slot1, id: "1")], fresh: [busy(slot1, id: "1")])
        let tart = FakeTart()
        let recorder = RecordingTelemetryBackend()
        let engine = makeEngine(tart: tart, telemetry: recorder)
        addInstance(to: engine, tart: tart)
        let id = instance
        let task = Task { try await engine.awaitRunnerExit(id: id, forge: forge) }
        defer { task.cancel() }

        // The watcher reports the dropped slot once the deadline passes; slot 1 is still busy by then.
        try await waitUntil(timeout: 5) {
            recorder.counters.contains {
                $0.attributes[Metric.Attr.errorType] == TelemetryErrorType.runnerNotRegistered.rawValue
            }
        }
        // Slot 1 is deregistered. The cached list is empty, and the next fresh confirmation shows slot 2 busy.
        let reads = forge.freshReads
        forge.set(cached: [], fresh: [busy(slot2, id: "2")])
        try await waitUntil(timeout: 5) { forge.freshReads > reads }
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertFalse(isGone(engine), "the VM was deleted under a busy late runner")
        XCTAssertEqual(tart.deleteCalls, [])
    }

    /// Slot 2 is listed offline and then deregistered before the deadline, while slot 1 stays busy. Slot 2 never
    /// came online and is no longer listed, so it finished rather than failed: the VM is kept.
    func testSlotThatAppearedAndFinishedBeforeTheDeadlineIsNotAFailedRegistration() async throws {
        let forge = ScriptedForge()
        forge.set(
            cached: [busy(slot1, id: "1"), ForgeRunner(id: "2", name: slot2, busy: false, online: false)],
            fresh: [busy(slot1, id: "1"), ForgeRunner(id: "2", name: slot2, busy: false, online: false)])
        let tart = FakeTart()
        let engine = makeEngine(tart: tart, telemetry: RecordingTelemetryBackend())
        addInstance(to: engine, tart: tart)
        let id = instance
        let task = Task { try await engine.awaitRunnerExit(id: id, forge: forge) }
        defer { task.cancel() }

        // Slot 2 is deregistered before the deadline; slot 1 keeps running.
        try await Task.sleep(for: .milliseconds(300))
        forge.set(cached: [busy(slot1, id: "1")], fresh: [busy(slot1, id: "1")])
        try await Task.sleep(for: .milliseconds(1200))

        XCTAssertFalse(isGone(engine), "a finished slot was treated as a failed registration")
        XCTAssertEqual(tart.deleteCalls, [])
    }
}
