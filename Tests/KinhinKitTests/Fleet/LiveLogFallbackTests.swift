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
}
