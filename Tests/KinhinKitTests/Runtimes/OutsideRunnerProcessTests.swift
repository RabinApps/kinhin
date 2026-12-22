import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// One process told from a later one with its ID, read from `/proc` on Linux, and the end of the runner's sandbox there.
final class OutsideRunnerProcessTests: XCTestCase {
    private var children: [Process] = []
    private var scratch: OutsideRunnerScratch!

    override func setUpWithError() throws {
        scratch = try OutsideRunnerScratch()
    }

    override func tearDown() {
        for child in children where child.isRunning {
            child.terminate()
            child.waitForExit()
        }
        scratch?.remove()
    }

    /// `pid (comm) state ppid …`, the start time the 22nd field.
    private static func statLine(pid: Int, name: String, state: String = "S", start: Int = 987_654) -> String {
        let after = [state] + (4...21).map(String.init) + ["\(start)", "123456", "789", "18446744073709551615"]
        return "\(pid) (\(name)) " + after.joined(separator: " ") + "\n"
    }

    func testTheStatLineIsCountedFromItsLastParenthesis() {
        XCTAssertEqual(
            OutsideRunnerProcess.process(pid: 1234, stat: Self.statLine(pid: 1234, name: "java")),
            OutsideRunnerProcess(pid: 1234, startSeconds: 987_654, startMicroseconds: 0))
        // A name of its own choosing, with spaces, parentheses and what looks like the fields that follow.
        let odd = "a) Z 1 2 3 (b) ) X"
        XCTAssertEqual(
            OutsideRunnerProcess.process(pid: 77, stat: Self.statLine(pid: 77, name: odd, start: 42)),
            OutsideRunnerProcess(pid: 77, startSeconds: 42, startMicroseconds: 0))
        for ended in ["Z", "X", "x"] {
            XCTAssertNil(OutsideRunnerProcess.process(pid: 5, stat: Self.statLine(pid: 5, name: "sh", state: ended)))
        }
        XCTAssertNil(OutsideRunnerProcess.process(pid: 5, stat: "5 (sh) S 1 2 3"))
        XCTAssertNil(OutsideRunnerProcess.process(pid: 5, stat: "5 sh S 1 2 3"))
        XCTAssertNil(
            OutsideRunnerProcess.process(
                pid: 5, stat: Self.statLine(pid: 5, name: "sh").replacingOccurrences(of: "987654", with: "x1")))
        XCTAssertNil(OutsideRunnerProcess.process(pid: 5, stat: Self.statLine(pid: 5, name: "sh", start: -1)))
    }

    /// What earlier versions wrote still reads.
    func testTheRecordReadsAsBefore() throws {
        let old = Data(#"{"pid":321,"startSeconds":1700000000,"startMicroseconds":250}"#.utf8)
        XCTAssertEqual(
            try JSONDecoder().decode(OutsideRunnerProcess.self, from: old),
            OutsideRunnerProcess(pid: 321, startSeconds: 1_700_000_000, startMicroseconds: 250))
    }

    func testThisProcessIsFoundWithTheSameStartEachTime() throws {
        let own = try XCTUnwrap(OutsideRunnerProcess(pid: getpid()))
        XCTAssertEqual(own.pid, getpid())
        XCTAssertGreaterThan(own.startSeconds, 0)
        XCTAssertEqual(OutsideRunnerProcess(pid: getpid()), own)
        XCTAssertTrue(own.isAlive)
        XCTAssertTrue(OutsideRunnerProcess.table.contains { $0.process == own })
        XCTAssertNil(OutsideRunnerProcess(pid: 1), "not this user's, or the system's own")
    }

    private func sleeper(_ executable: String = "/bin/sleep", _ arguments: [String] = ["60"]) throws
        -> OutsideRunnerProcess
    {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: executable)
        child.arguments = arguments
        try child.runWithClearSignalMask()
        children.append(child)
        return try XCTUnwrap(OutsideRunnerProcess(pid: child.processIdentifier))
    }

    func testAnEndedProcessIsNotAlive() throws {
        let process = try sleeper()
        XCTAssertTrue(process.isAlive)
        kill(process.pid, SIGKILL)
        children.last?.waitForExit()
        XCTAssertFalse(process.isAlive)
        XCTAssertNil(OutsideRunnerProcess(pid: process.pid))
    }

    /// Children by the parent's ID in their `stat` lines, live ones only, and none that started before the parent:
    /// that one had the ID from an earlier process.
    func testChildrenAreFoundByTheirParentsID() {
        let parent = OutsideRunnerProcess(pid: 500, startSeconds: 1000, startMicroseconds: 0)
        func line(_ pid: Int, parent: Int, state: String = "S", start: Int = 1001) -> String {
            Self.statLine(pid: pid, name: "x) \(parent) (", state: state, start: start)
                .replacingOccurrences(of: ") \(state) 4 ", with: ") \(state) \(parent) ")
        }
        let stats: [pid_t: String] = [
            501: line(501, parent: 500), 502: line(502, parent: 501), 503: line(503, parent: 500, state: "Z"),
            504: line(504, parent: 500, start: 999), 499: line(499, parent: 500, start: 1000), 505: "505 (y) S",
        ]
        XCTAssertEqual(OutsideRunnerProcess.parentID(stat: stats[501] ?? ""), 500)
        XCTAssertEqual(
            OutsideRunnerProcess.children(of: parent, stats: stats).map(\.pid), [499, 501])
        XCTAssertNil(OutsideRunnerProcess.parentID(stat: "505 (y) S"))
    }

    // MARK: - The sandbox on Linux

    /// bubblewrap's child is found from bubblewrap itself, recorded, and ended by `reap`.
    func testTheChildOfAStartedSandboxIsRecordedAndReaped() async throws {
        #if canImport(Darwin)
            throw XCTSkip("on macOS the sandbox itself tells its processes")
        #else
            let shell = try sleeper("/bin/sh", ["-c", "/bin/sleep 60; true"])
            XCTAssertTrue(
                OutsideRunnerProcess.children(of: try XCTUnwrap(OutsideRunnerProcess(pid: getpid())))
                    .contains(shell))
            let reaper = OutsideRunnerReaper(layout: scratch.layout)
            let first = try await reaper.recordChild(ofBubblewrap: shell)
            XCTAssertEqual(reaper.recorded, first)
            XCTAssertNotEqual(first.pid, shell.pid)
            await reaper.reap()
            XCTAssertFalse(first.isAlive)
            children.last?.waitForExit()
            XCTAssertNil(reaper.recorded)
        #endif
    }

    /// The recorded first process of the sandbox ends, and the record goes with it.
    func testReapEndsTheRecordedSandbox() async throws {
        #if canImport(Darwin)
            throw XCTSkip("on macOS the sandbox itself tells its processes")
        #else
            let reaper = OutsideRunnerReaper(layout: scratch.layout)
            let sandbox = try sleeper()
            try reaper.record(sandbox)
            XCTAssertEqual(reaper.recorded, sandbox)
            await reaper.reap()
            children.last?.waitForExit()
            XCTAssertFalse(sandbox.isAlive)
            XCTAssertNil(reaper.recorded)
            XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.layout.sandboxProcess.path))
        #endif
    }

    /// A process that was given the recorded one's ID later started at another time, and is left alone.
    func testAnotherProcessWithTheRecordedIDIsLeftAlone() async throws {
        #if canImport(Darwin)
            throw XCTSkip("on macOS the sandbox itself tells its processes")
        #else
            let reaper = OutsideRunnerReaper(layout: scratch.layout)
            let later = try sleeper()
            try reaper.record(
                OutsideRunnerProcess(
                    pid: later.pid, startSeconds: later.startSeconds - 1, startMicroseconds: later.startMicroseconds))
            await reaper.reap()
            XCTAssertTrue(later.isAlive)
            XCTAssertNil(reaper.recorded)
            // An earlier start's sandbox that is still there ends before the next one starts.
            try reaper.record(later)
            try reaper.prepare()
            children.last?.waitForExit()
            XCTAssertFalse(later.isAlive)
            XCTAssertNil(reaper.recorded)
        #endif
    }

    func testReapWithNothingRecordedDoesNothing() async {
        await OutsideRunnerReaper(layout: scratch.layout).reap()
        XCTAssertNil(OutsideRunnerReaper(layout: scratch.layout).recorded)
    }
}
