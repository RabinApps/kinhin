import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class BenchmarkRegistryTests: XCTestCase {
    private var harness: BenchHarness!

    override func setUp() {
        super.setUp()
        harness = BenchHarness()
    }

    override func tearDown() {
        harness.cleanUp()
        super.tearDown()
    }

    func testAStartedRunFinishesWithItsReportAndProgress() async throws {
        let registry = BenchmarkRegistry()
        let id = try registry.start(
            options: BenchmarkOptions(suites: [.boot], runtimes: [.tart]), environment: harness.makeEnvironment())
        XCTAssertEqual(registry.status(runID: id)?.runID, id)
        await registry.wait(runID: id)

        let status = try XCTUnwrap(registry.status(runID: id))
        XCTAssertEqual(status.state, .finished)
        XCTAssertEqual(status.report?.runID, id)
        XCTAssertEqual(status.progress.completed.map(\.name), ["boot"])
        XCTAssertNil(status.error)
        XCTAssertEqual(registry.status(runID: nil)?.runID, id, "no id means the latest run")
    }

    func testAFailedRunReportsItsError() async throws {
        harness.missingImages = [.tart]
        let registry = BenchmarkRegistry()
        let id = try registry.start(
            options: BenchmarkOptions(suites: [.boot], runtimes: [.tart]), environment: harness.makeEnvironment())
        await registry.wait(runID: id)
        let status = try XCTUnwrap(registry.status(runID: id))
        XCTAssertEqual(status.state, .failed)
        XCTAssertTrue(status.error?.contains("kinhin image prepare") == true, status.error ?? "")
        XCTAssertNil(status.report)
    }

    func testOnlyOneRunAtATime() async throws {
        harness.ssh.blockOnCall(0)
        let registry = BenchmarkRegistry()
        let first = try registry.start(
            options: BenchmarkOptions(suites: [.boot], runtimes: [.tart]), environment: harness.makeEnvironment())
        await harness.ssh.waitUntilBlocked()
        XCTAssertThrowsError(
            try registry.start(
                options: BenchmarkOptions(suites: [.boot], runtimes: [.tart]), environment: harness.makeEnvironment())
        ) { error in
            guard case BenchmarkError.alreadyRunning(let running) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(running, first)
        }
        XCTAssertEqual(registry.status(runID: first)?.state, .running)
        harness.ssh.releaseBlocked()
        await registry.wait(runID: first)
        XCTAssertEqual(registry.status(runID: first)?.state, .finished)
    }

    func testCancellingMarksTheRunCancelledAndCleansUp() async throws {
        harness.ssh.blockOnCall(0)
        let registry = BenchmarkRegistry()
        let id = try registry.start(
            options: BenchmarkOptions(suites: [.boot], runtimes: [.tart]), environment: harness.makeEnvironment())
        await harness.ssh.waitUntilBlocked()
        registry.cancel(runID: id)
        harness.ssh.releaseBlocked()
        await registry.wait(runID: id)
        XCTAssertEqual(registry.status(runID: id)?.state, .cancelled)
        XCTAssertTrue(harness.tart.vms.isEmpty)
    }

    /// A cancelled probe reports tart as not installed; the run must still end as cancelled.
    func testCancellingDuringTheHostProbeEndsAsCancelled() async throws {
        let (probing, probe) = AsyncStream.makeStream(of: Void.self)
        var environment = harness.makeEnvironment()
        environment.health = { _, _ in
            probe.yield()
            try? await Task.sleep(for: .seconds(60))
            return .missing(tool: "tart", fix: "brew install tart")
        }
        let registry = BenchmarkRegistry()
        let id = try registry.start(
            options: BenchmarkOptions(suites: [.boot], runtimes: [.tart]), environment: environment)
        for await _ in probing { break }
        registry.cancel(runID: id)
        await registry.wait(runID: id)

        let status = try XCTUnwrap(registry.status(runID: id))
        XCTAssertEqual(status.state, .cancelled)
        XCTAssertEqual(status.error, "cancelled")
        XCTAssertTrue(harness.tart.cloneCalls.isEmpty)
    }

    /// The same for a later step that reports its own failure instead of the cancel.
    func testAFailureCausedByACancelEndsAsCancelled() async throws {
        let fleet = FailingOnCancelFleet()
        let registry = BenchmarkRegistry()
        let id = try registry.start(
            options: BenchmarkOptions(suites: [.boot], runtimes: [.tart]),
            environment: harness.makeEnvironment(fleet: fleet))
        for await _ in fleet.pausing { break }
        registry.cancel(runID: id)
        await registry.wait(runID: id)

        let status = try XCTUnwrap(registry.status(runID: id))
        XCTAssertEqual(status.state, .cancelled)
        XCTAssertEqual(status.error, "cancelled")
    }

    func testInvalidOptionsAreRejectedBeforeAnythingStarts() {
        XCTAssertThrowsError(
            try BenchmarkRegistry().start(
                options: BenchmarkOptions(iterations: 0), environment: harness.makeEnvironment()))
        XCTAssertTrue(harness.tart.cloneCalls.isEmpty)
    }

    func testUnknownRunsHaveNoStatus() {
        XCTAssertNil(BenchmarkRegistry().status(runID: "bench-nope"))
        XCTAssertNil(BenchmarkRegistry().status(runID: nil))
    }

    func testStatusCodableRoundTrip() throws {
        let status = BenchmarkRunStatus(
            runID: "bench-1", state: .running,
            progress: BenchmarkProgress(phase: "running", suite: "boot", runtime: "tart", step: "clone"),
            startedAt: Date(timeIntervalSince1970: 1_800_000_000), elapsedSeconds: 12)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(BenchmarkRunStatus.self, from: encoder.encode(status)), status)
        XCTAssertEqual(status.progress.line, "boot › tart › clone")
    }
}

/// A fleet whose pause, once cancelled, fails with an error of its own.
private final class FailingOnCancelFleet: BenchmarkFleetControlling {
    struct PauseFailed: Error {}

    let pausing: AsyncStream<Void>
    private let signal: AsyncStream<Void>.Continuation

    init() {
        (pausing, signal) = AsyncStream.makeStream(of: Void.self)
    }

    func impact() async throws -> BenchmarkFleetImpact {
        BenchmarkFleetImpact(active: 0, busy: 0, running: true, paused: false)
    }

    func setPaused(_ paused: Bool) async throws {
        guard paused else { return }
        signal.yield()
        try? await Task.sleep(for: .seconds(60))
        throw PauseFailed()
    }
}
