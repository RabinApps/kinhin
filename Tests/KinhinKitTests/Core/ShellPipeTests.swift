import XCTest

@testable import KinhinKit

final class ShellPipeTests: XCTestCase {
    /// Short-lived children whose last bytes arrive with the hang-up: every run must end with both streams. On Linux
    /// this hung within a few dozen runs when the pipes were read through `readabilityHandler`.
    func testManyShortCommandsDeliverBothStreamsAndReturn() async throws {
        let shell = Shell()
        for run in 0..<200 {
            let result = try await shell.run(["/bin/sh", "-c", "echo out; echo err >&2"], cwd: nil, timeout: 30)
            XCTAssertEqual(result.stdout, "out\n", "run \(run)")
            XCTAssertEqual(result.stderr, "err\n", "run \(run)")
        }
    }
}
