import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The engine serves output streamed from inside the instance while the forge has none.
final class LiveLogFallbackTests: XCTestCase {
    private func makeEngine() -> FleetEngine {
        FleetEngine(
            config: makeTestConfig(), github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: .init(tokenLoader: { _, _ in "test-token" }))
    }

    private let rs = "\u{1E}"

    private func fill(_ engine: FleetEngine) {
        let buffer = engine.guestLogs.buffer(for: "vm-1")
        buffer.append("\(rs)KINHIN-STEP 1\n2026-12-01T10:00:00Z \u{1B}[32msetup\u{1B}[0m\n")
        buffer.append("\(rs)KINHIN-STEP 2\n2026-12-01T10:00:01Z running tests\n")
    }

    func testARunningStepShowsTheStepRunningNow() {
        let engine = makeEngine()
        fill(engine)
        let job = PipelineJob(id: "j", name: "CI", state: .running, isCurrent: true)
        let log = engine.liveLog(vmID: "vm-1", job: job, step: PipelineStep(name: "Run tests", state: .running))
        XCTAssertEqual(log?.text, "running tests\n")
        XCTAssertEqual(log?.scope, .step)
    }

    func testTheWholeJobOrAFinishedStepShowsEverythingStreamedSoFar() {
        let engine = makeEngine()
        fill(engine)
        let job = PipelineJob(id: "j", name: "CI", state: .running, isCurrent: true)
        let whole = engine.liveLog(vmID: "vm-1", job: job, step: nil)
        XCTAssertEqual(whole?.text, "setup\n\nrunning tests\n", "terminal escapes are cleaned")
        XCTAssertEqual(whole?.scope, .job)
        let finished = engine.liveLog(vmID: "vm-1", job: job, step: PipelineStep(name: "Set up", state: .succeeded))
        XCTAssertEqual(finished?.scope, .job)
    }

    func testAnotherJobOfTheSameRunGetsNoLiveOutput() {
        let engine = makeEngine()
        fill(engine)
        let other = PipelineJob(id: "other", name: "Lint", state: .running, isCurrent: false)
        XCTAssertNil(engine.liveLog(vmID: "vm-1", job: other, step: nil))
    }

    func testNothingLiveForAFinishedJobOrAnUnknownInstance() {
        let engine = makeEngine()
        fill(engine)
        XCTAssertNil(
            engine.liveLog(
                vmID: "vm-1", job: PipelineJob(id: "j", name: "CI", state: .succeeded, isCurrent: true), step: nil))
        XCTAssertNil(
            engine.liveLog(
                vmID: "vm-2", job: PipelineJob(id: "j", name: "CI", state: .running, isCurrent: true), step: nil))
    }

    func testSeveralRunnersOnOneVMEachGetTheirOwnOutput() {
        var config = makeTestConfig()
        config.runnersPerVM = 2
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: .init(tokenLoader: { _, _ in "test-token" }))
        let buffer = engine.guestLogs.buffer(for: "vm-1")
        buffer.append("\(rs)KINHIN-STEP 1 1 a\nfrom one\n\(rs)KINHIN-STEP 2 2 b\nfrom two\n")
        let first = PipelineJob(id: "1", name: "A", state: .running, runnerName: "vm-1-r1")
        let second = PipelineJob(id: "2", name: "B", state: .running, runnerName: "vm-1-r2")
        let elsewhere = PipelineJob(id: "3", name: "C", state: .running, runnerName: "vm-9-r1")
        XCTAssertEqual(engine.liveLog(vmID: "vm-1", job: first, step: nil)?.text, "from one\n")
        XCTAssertEqual(engine.liveLog(vmID: "vm-1", job: second, step: nil)?.text, "from two\n")
        XCTAssertNil(engine.liveLog(vmID: "vm-1", job: elsewhere, step: nil))
        let unnamed = PipelineJob(id: "4", name: "D", state: .running, isCurrent: true)
        XCTAssertNil(engine.liveLog(vmID: "vm-1", job: unnamed, step: nil), "which of two runners is unknown")
    }

    func testASingleRunnersJobNamedByTheForgeUsesItsOutput() {
        let engine = makeEngine()
        fill(engine)
        let mine = PipelineJob(id: "j", name: "CI", state: .running, runnerName: "vm-1")
        XCTAssertNotNil(engine.liveLog(vmID: "vm-1", job: mine, step: nil))
        let other = PipelineJob(id: "j", name: "CI", state: .running, runnerName: "vm-2")
        XCTAssertNil(engine.liveLog(vmID: "vm-1", job: other, step: nil))
    }

    func testAJobDoesNotShowThePreviousJobsOutputOnTheSameRunner() {
        let engine = makeEngine()
        fill(engine)  // the previous job's pages, received just now
        let started = Date().addingTimeInterval(60)  // after everything the buffer has been sent
        let next = PipelineJob(id: "j2", name: "CI", state: .running, startedAt: started, isCurrent: true)
        XCTAssertNil(engine.liveLog(vmID: "vm-1", job: next, step: nil), "its first page is not written yet")
    }
}
