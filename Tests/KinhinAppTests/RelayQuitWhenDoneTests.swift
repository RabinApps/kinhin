import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// Quit When It's Done: asks only while a Relay job runs, stops taking Relay jobs while it waits, quits once the job
/// ends (without asking again), and taking it back resumes Relay jobs.
@MainActor
final class RelayQuitWhenDoneTests: XCTestCase {
    private final class Fleet: Sendable {
        let running = Mutex(true)
        let draining = Mutex<[Bool]>([])
    }

    private func make(_ fleet: Fleet, quits: @escaping () -> Void = {}) -> RelayQuitWhenDone {
        RelayQuitWhenDone(
            jobRunning: { fleet.running.withLock { $0 } },
            setDraining: { on in fleet.draining.withLock { $0.append(on) } }, quit: quits,
            pollInterval: .milliseconds(10))
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition())
    }

    func testItAsksOnlyWhileARelayJobRuns() async {
        let fleet = Fleet()
        let controller = make(fleet)
        let asksWhileRunning = await controller.shouldAsk()
        XCTAssertTrue(asksWhileRunning)
        fleet.running.withLock { $0 = false }
        let asksWhenIdle = await controller.shouldAsk()
        XCTAssertFalse(asksWhenIdle)
    }

    func testItStopsTakingJobsThenQuitsOnceTheJobEnds() async {
        let fleet = Fleet()
        var quits = 0
        let controller = make(fleet) { quits += 1 }
        var changes = 0
        controller.onChange = { changes += 1 }
        controller.start()
        XCTAssertTrue(controller.isWaiting)
        await waitUntil { fleet.draining.withLock { $0 } == [true] }
        XCTAssertEqual(quits, 0, "the job still runs")
        fleet.running.withLock { $0 = false }
        await waitUntil { quits == 1 }
        XCTAssertFalse(controller.isWaiting)
        let asks = await controller.shouldAsk()
        XCTAssertFalse(asks, "the quit it starts doesn't ask again")
        XCTAssertEqual(changes, 2)
    }

    func testTakingItBackResumesRelayJobs() async {
        let fleet = Fleet()
        var quits = 0
        let controller = make(fleet) { quits += 1 }
        controller.start()
        await waitUntil { fleet.draining.withLock { $0 } == [true] }
        controller.cancel()
        XCTAssertFalse(controller.isWaiting)
        await waitUntil { fleet.draining.withLock { $0 } == [true, false] }
        fleet.running.withLock { $0 = false }
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(quits, 0)
    }

    func testQuitNowQuitsWithoutAsking() async {
        let fleet = Fleet()
        var quits = 0
        let controller = make(fleet) { quits += 1 }
        controller.start()
        controller.quitNow()
        XCTAssertEqual(quits, 1)
        let asks = await controller.shouldAsk()
        XCTAssertFalse(asks)
    }
}

/// The crash report offer's evidence: a launch mark the last session didn't clear, its recorded reason, and a report
/// that is redacted and bounded.
final class RelayCrashReportTests: XCTestCase {
    func testAMarkLeftBehindMeansTheLastSessionCrashed() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("crash-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }  // scratch cleanup
        let report = RelayCrashReport(directory: directory)
        XCTAssertFalse(report.launch().crashed, "a first launch")
        report.quitNormally()
        XCTAssertFalse(report.launch().crashed, "the last session quit normally")
        report.record(reason: "index out of range")
        let next = report.launch()
        XCTAssertTrue(next.crashed)
        XCTAssertEqual(next.reason, "index out of range")
        XCTAssertNil(report.launch().reason, "a reason is reported once")
    }

    func testTheReportIsRedactedAndBounded() {
        let token = "ghp_" + String(repeating: "a", count: 36)
        let message = RelayCrashReport.message(
            reason: "boom", logTail: "token \(token)\n" + String(repeating: "x", count: 40_000), version: "1.2.3")
        XCTAssertTrue(message.hasPrefix("kinhin 1.2.3 quit unexpectedly"))
        XCTAssertTrue(message.contains("Error: boom"))
        XCTAssertFalse(message.contains(token))
        XCTAssertLessThanOrEqual(message.utf8.count, RelayCrashReport.maxBytes + 4)
    }
}
