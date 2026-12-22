import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class ImageSwapGateTests: XCTestCase {
    func testAnImageIsSwappingOnlyWhileItsBodyRuns() async throws {
        let gate = ImageSwapGate()
        XCTAssertFalse(gate.isSwapping("xcode"))

        await gate.holding("xcode") {
            XCTAssertTrue(gate.isSwapping("xcode"))
            XCTAssertFalse(gate.isSwapping("other"))
        }

        XCTAssertFalse(gate.isSwapping("xcode"))
    }

    func testTheGateIsReleasedWhenTheBodyThrows() async {
        struct Boom: Error {}
        let gate = ImageSwapGate()
        do {
            try await gate.holding("xcode") { throw Boom() }
            XCTFail("expected the error to propagate")
        } catch {}
        XCTAssertFalse(gate.isSwapping("xcode"))
    }

    func testAWaiterResumesWhenTheSwapEnds() async throws {
        let gate = ImageSwapGate()
        let resumed = Locked(false)
        try await gate.holding("xcode") {
            let waiter = Task {
                try await gate.waitUntilClear("xcode", timeout: .seconds(5))
                resumed.withLock { $0 = true }
            }
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertFalse(resumed.withLock { $0 }, "the swap is still running")
            _ = waiter
        }
        try await waitUntil(timeout: 5) { resumed.withLock { $0 } }
    }

    func testAWaiterGivesUpAfterTheTimeout() async throws {
        let gate = ImageSwapGate()
        try await gate.holding("xcode") {
            let started = ContinuousClock.now
            try await gate.waitUntilClear("xcode", timeout: .milliseconds(300))
            XCTAssertGreaterThanOrEqual(ContinuousClock.now - started, .milliseconds(250))
        }
    }

    /// The bake takes the shared gate for the delete-and-clone and gives it back, even though nothing waits on it here.
    func testABakeReleasesTheSharedGateWhenItIsDone() async throws {
        var options = ImagePreparer.Options(storedTokens: [.github])
        options.source = "ghcr.io/cirruslabs/macos-tahoe-base:latest"
        options.target = "gate-image"

        try await ImagePreparer(tart: FakeTart(), ssh: FakeSSH()).run(options)

        XCTAssertFalse(ImageSwapGate.shared.isSwapping("gate-image"))
    }
}
