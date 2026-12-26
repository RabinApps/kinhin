import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A runner that never registers must not be searched for on every look at the runners: on GitHub one search is up to 60
/// requests, and the watch looks about once a second for minutes.
final class FinishedLookupPaceTests: XCTestCase {
    /// The seconds, of the first `seconds`, at which a watch that looks every second asks.
    private func asked(isCostly: Bool, seconds: Int, deadline: Int = .max) -> [Int] {
        let start = ContinuousClock.now
        var pace = FinishedLookupPace(interval: .seconds(1), isCostly: isCostly, now: start)
        return (0..<seconds).filter { pace.isDue(at: start + .seconds($0), isLastChance: $0 >= deadline) }
    }

    func testACostlyLookupWaitsLongerEachTime() {
        XCTAssertEqual(asked(isCostly: true, seconds: 300), [10, 30, 70, 130, 190, 250])
    }

    func testTheLastChanceIsUsedOnce() {
        XCTAssertEqual(asked(isCostly: true, seconds: 25, deadline: 20), [10, 20])
    }

    func testAFreeLookupIsNeverHeldBack() {
        XCTAssertEqual(asked(isCostly: false, seconds: 5), [0, 1, 2, 3, 4])
    }

    /// Lists no runner, or one with a short job, and counts how often it is asked for finished ones.
    private final class SilentForge: Forge {
        let finishedLookupCostsRequests: Bool
        /// The answer from the given lookup on.
        let finishedFrom: Int
        /// The looks at the runners, counted from 1, that show the runner with its job. A lookup outlasts the job.
        let listedIn: ClosedRange<Int>?
        let lookups = Mutex(0)
        private let looks = Mutex(0)

        init(isCostly: Bool, finishedFrom: Int = .max, listedIn: ClosedRange<Int>? = nil) {
            self.listedIn = listedIn
            finishedLookupCostsRequests = isCostly
            self.finishedFrom = finishedFrom
        }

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
        func runners() async throws -> [ForgeRunner] {
            let look = looks.withLock {
                $0 += 1
                return $0
            }
            guard let listedIn, listedIn.contains(look), lookups.withLock({ $0 }) == 0 else { return [] }
            return [ForgeRunner(id: "1", name: "kinhin-fl1", busy: true, online: true)]
        }
        func runnersReportedFinished(_ names: [String]) async -> Set<String> {
            let count = lookups.withLock {
                $0 += 1
                return $0
            }
            return count >= finishedFrom ? Set(names) : []
        }
        func deleteRunner(id: String) async throws {}
        func queuedJobs() async throws -> [ForgeJob] { [] }
        func runningJobs() async throws -> [ForgeJob] { [] }
    }

    /// Watches an instance whose runner is never listed until it is deleted; the registration deadline is one second.
    /// Returns the errors that were counted.
    private func watch(_ forge: SilentForge) async throws -> [String] {
        var config = makeTestConfig()
        config.vmBootTimeout = 1
        let recorder = RecordingTelemetryBackend()
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "t" }, exitWatchInterval: .milliseconds(20),
            watchdog: Watchdog(livenessInterval: .seconds(3600), registrationGrace: .milliseconds(200)))
        dependencies.telemetry = Telemetry(backend: recorder)
        let tart = FakeTart()
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: tart, store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: dependencies)
        var record = VMRecord(id: "kinhin-fl1", phase: .ready)
        record.runtimeID = .tart
        engine.store.upsert(record)
        tart.vms["kinhin-fl1"] = TartVM(name: "kinhin-fl1", source: "base", status: "running")
        try await engine.awaitRunnerExit(id: "kinhin-fl1", forge: forge)
        XCTAssertTrue(engine.store.all.isEmpty)
        return recorder.counters.compactMap { $0.attributes[Metric.Attr.errorType] }
    }

    func testARunnerThatNeverRegistersIsSearchedForAFewTimes() async throws {
        let forge = SilentForge(isCostly: true)
        let errors = try await watch(forge)
        XCTAssertTrue(errors.contains(TelemetryErrorType.runnerNotRegistered.rawValue))
        // The watch looks at the runners about 50 times.
        XCTAssertTrue((1...4).contains(forge.lookups.withLock { $0 }), "\(forge.lookups.withLock { $0 }) lookups")
    }

    func testAShortJobThatNoListShowedStillCounts() async throws {
        let forge = SilentForge(isCostly: true, finishedFrom: 2)
        let errors = try await watch(forge)
        XCTAssertFalse(errors.contains(TelemetryErrorType.runnerNotRegistered.rawValue))
    }

    /// The watch looks at no runner during a lookup, and on a large organization one takes longer than a short job. Asked
    /// for as soon as the new runner was not listed yet, it hid the runner whose job had run.
    func testALookupDoesNotHideAShortJob() async throws {
        let errors = try await watch(SilentForge(isCostly: true, listedIn: 2...3))
        XCTAssertFalse(errors.contains(TelemetryErrorType.runnerNotRegistered.rawValue))
    }
}
