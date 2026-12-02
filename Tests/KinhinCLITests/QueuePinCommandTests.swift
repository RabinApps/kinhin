import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin

/// `kinhin queue next` / `clear`, over the shared `FleetServing` seam.
final class QueuePinCommandTests: XCTestCase {
    /// Answers a fixed queue and records pins. A spy for this suite only.
    private final class Recorder: FleetServing {
        let calls = Mutex<[String]>([])
        let failure: EngineError?

        init(failure: EngineError? = nil) {
            self.failure = failure
        }

        func status() async throws -> FleetStatus {
            FleetStatus()
        }
        func start() async throws {}
        func stop() async throws {}
        func setPaused(_ paused: Bool) async throws {}
        func deleteVM(id: String) async throws {}
        func pipelineDetail(vmID: String) async throws -> PipelineDetail? { nil }
        func pipelineLog(vmID: String, jobID: String, stepIndex: Int?) async throws -> PipelineLog? { nil }
        func rotate(_ target: CredentialRotation.Target, token: String) async throws {}
        func requeueQueuedJobs(for forge: ForgeID) async throws {}
        func skipQueuedJobs(for forge: ForgeID) async throws {}
        func pinQueuedJob(id: String, at index: Int?) async throws {
            calls.withLock { $0.append("pin \(id)\(index.map { " at \($0)" } ?? "")") }
            if let failure { throw failure }
        }
        func unpinQueuedJob(id: String) async throws {
            calls.withLock { $0.append("unpin \(id)") }
            if let failure { throw failure }
        }
        func approveHealing(id: String) async throws {}
        func dismissHealing(id: String) async throws {}
        var logName: String { "recorder" }
    }

    func testNextPinsAndClearUnpins() async throws {
        let spy = Recorder()
        try await QueuePinCommand.run(["queue", "next", "github#7"], set: true, backend: spy)
        try await QueuePinCommand.run(["queue", "clear", "github#7"], set: false, backend: spy)
        XCTAssertEqual(spy.calls.withLock { $0 }, ["pin github#7", "unpin github#7"])
    }

    func testNextAtPlacesTheJobAmongThePinsOneBased() async throws {
        let spy = Recorder()
        try await QueuePinCommand.run(["queue", "next", "github#7", "--at", "2"], set: true, backend: spy)
        try await QueuePinCommand.run(["queue", "next", "--at", "1", "github#8"], set: true, backend: spy)
        XCTAssertEqual(spy.calls.withLock { $0 }, ["pin github#7 at 1", "pin github#8 at 0"])
    }
}
