import Foundation
import Synchronization
import XCTest

@testable import KinhinKit

final class TaskOutputQueueTests: XCTestCase {
    func testAFullQueueHoldsTheWriterUntilItIsReadAndLosesNothing() async {
        let queue = TaskOutputQueue(capacity: 10)
        let written = Mutex(0)
        let done = expectation(description: "writer finished")
        Thread.detachNewThread {
            for index in 0..<100 {
                queue.append(String(format: "%05d", index))
                written.withLock { $0 += 1 }
            }
            queue.finish()
            done.fulfill()
        }
        try? await Task.sleep(for: .milliseconds(100))
        // Two chunks of five bytes fill it; the third waits.
        XCTAssertEqual(written.withLock { $0 }, 2)

        var read = ""
        for await chunk in queue.stream { read += chunk }
        await fulfillment(of: [done], timeout: 5)
        XCTAssertEqual(read, (0..<100).map { String(format: "%05d", $0) }.joined())
    }

    func testCancellingTheReaderReleasesTheWriter() async {
        let queue = TaskOutputQueue(capacity: 1)
        let done = expectation(description: "writer finished")
        Thread.detachNewThread {
            for _ in 0..<100 { queue.append("x") }
            done.fulfill()
        }
        let reader = Task {
            for await _ in queue.stream { try? await Task.sleep(for: .seconds(60)) }
        }
        try? await Task.sleep(for: .milliseconds(100))
        reader.cancel()
        await fulfillment(of: [done], timeout: 5)
    }

    func testTheShellKeepsOnlyTheEndOfStreamedOutput() async throws {
        let streamed = Mutex(0)
        let result = try await Shell.$retainedOutputBytes.withValue(1_000) {
            try await Shell().run(
                ["/bin/sh", "-c", "i=0; while [ $i -lt 2000 ]; do echo 123456789; i=$((i+1)); done; echo end"],
                input: Data(), cwd: nil, timeout: 30,
                onStdout: { chunk in streamed.withLock { $0 += chunk.utf8.count } })
        }
        XCTAssertEqual(streamed.withLock { $0 }, 20_004)
        XCTAssertEqual(result.stdout.utf8.count, 1_000)
        XCTAssertTrue(result.stdout.hasSuffix("123456789\nend\n"))
    }
}
