import XCTest

@testable import KinhinKit

/// A child that leaves a process in another group holding its output pipes must not hold the caller.
///
/// macOS only: swift-corelibs `Process` appears to report an exit only once the processes that inherited its monitoring
/// descriptor have gone too, so on Linux such a process still holds the caller until it ends.
final class ShellDetachedChildTests: XCTestCase {
    override func setUpWithError() throws {
        #if !canImport(Darwin)
            throw XCTSkip("a process that leaves the group still holds the caller on Linux")
        #endif
    }

    func testAProcessThatLeavesTheGroupDoesNotHoldTheResult() async throws {
        let started = Date()
        let result = try await Shell.processGroup.run(
            ["/bin/bash", "-c", "set -m; sleep 25 & echo done; exit 0"], cwd: nil, timeout: 120)
        XCTAssertEqual(result.stdout, "done\n")
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }

    func testCancellingReturnsWhenAProcessThatLeftTheGroupHoldsThePipes() async throws {
        let started = Date()
        let task = Task {
            try await Shell.processGroup.run(
                ["/bin/bash", "-c", "set -m; sleep 25 & wait"], cwd: nil, timeout: 120)
        }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected CancellationError")
        } catch is CancellationError {
            // expected
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }
}
