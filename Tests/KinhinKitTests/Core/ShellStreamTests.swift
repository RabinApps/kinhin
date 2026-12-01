import XCTest

@testable import KinhinKit

final class ShellStreamTests: XCTestCase {
    private final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var pieces: [String] = []
        func add(_ piece: String) { lock.withLock { pieces.append(piece) } }
        var all: [String] { lock.withLock { pieces } }
    }

    func testStdoutArrivesWhileTheChildIsStillRunning() async throws {
        let collector = Collector()
        let run = Task {
            try await Shell().run(
                ["/bin/sh", "-c", "echo first; sleep 2; echo second"], input: Data(), cwd: nil, timeout: 20,
                onStdout: { collector.add($0) })
        }
        try await Task.sleep(for: .milliseconds(1000))
        XCTAssertEqual(collector.all.joined(), "first\n", "the first line was delivered before the child exited")
        let result = try await run.value
        XCTAssertEqual(collector.all.joined(), "first\nsecond\n")
        XCTAssertEqual(result.stdout, "first\nsecond\n", "the final result still carries all of stdout")
    }

    func testCancellingStopsTheStreamingChild() async throws {
        let run = Task {
            try await Shell().run(
                ["/bin/sh", "-c", "while true; do echo tick; sleep 1; done"], input: Data(), cwd: nil, timeout: 60,
                onStdout: { _ in })
        }
        try await Task.sleep(for: .milliseconds(500))
        run.cancel()
        do {
            _ = try await run.value
            XCTFail("expected cancellation")
        } catch is CancellationError {}
    }

    func testAMultiByteCharacterSplitAcrossReadsIsNotCorrupted() {
        let decoder = UTF8ChunkDecoder()
        let bytes = Array("a✓b".utf8)  // ✓ is 3 bytes
        XCTAssertEqual(decoder.decode(Data(bytes[0..<2])), "a")
        XCTAssertNil(decoder.decode(Data(bytes[2..<3])))
        XCTAssertEqual(decoder.decode(Data(bytes[3...])), "✓b")
    }

    func testDefaultStreamingDeliversTheWholeResultOnce() async throws {
        struct Canned: ShellRunning {
            func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
                ShellResult(exitCode: 0, stdout: "out", stderr: "")
            }
            func run(_ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
                ShellResult(exitCode: 0, stdout: "out", stderr: "")
            }
        }
        let collector = Collector()
        _ = try await Canned().run(["x"], input: Data(), cwd: nil, timeout: 1, onStdout: { collector.add($0) })
        XCTAssertEqual(collector.all, ["out"])
    }
}
