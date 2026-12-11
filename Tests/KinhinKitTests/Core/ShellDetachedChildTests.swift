import XCTest

@testable import KinhinKit

/// A child that leaves a process in another group holding its output pipes must not hold the caller.
final class ShellDetachedChildTests: XCTestCase {
    func testAProcessThatLeavesTheGroupDoesNotHoldTheResult() async throws {
        let started = Date()
        let result = try await Shell.processGroup.run(
            ["/bin/bash", "-c", "set -m; sleep 25 & echo done; exit 7"], cwd: nil, timeout: 120)
        XCTAssertEqual(result.stdout, "done\n")
        XCTAssertEqual(result.exitCode, 7)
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

    func testATimeoutReturnsWhenAProcessThatLeftTheGroupHoldsThePipes() async throws {
        let started = Date()
        let result = try await Shell.processGroup.run(
            ["/bin/bash", "-c", "set -m; sleep 25 & wait"], cwd: nil, timeout: 1)
        XCTAssertEqual(result.exitCode, 124)
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }
}
