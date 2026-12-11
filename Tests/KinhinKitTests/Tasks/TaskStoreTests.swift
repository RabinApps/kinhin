import XCTest

@testable import KinhinKit

final class TaskStoreTests: XCTestCase {
    private func store(limit: Int = 3) -> TaskStore {
        TaskStore(root: TaskTestDates.temporaryDirectory(), historyLimit: limit)
    }

    private func record(_ id: String, task: String = "t", at seconds: TimeInterval, status: TaskRunStatus = .succeeded)
        -> TaskRunRecord
    {
        TaskRunRecord(
            id: id, task: task, trigger: .schedule, startedAt: Date(timeIntervalSince1970: seconds),
            endedAt: Date(timeIntervalSince1970: seconds + 5), status: status)
    }

    func testHistoryIsNewestFirstAndBounded() async throws {
        let store = store(limit: 3)
        for index in 1...5 { try await store.upsert(record("r\(index)", at: TimeInterval(index))) }
        let ids = await store.history(of: "t").map(\.id)
        XCTAssertEqual(ids, ["r5", "r4", "r3"])
        let limited = await store.history(of: "t", limit: 1).map(\.id)
        XCTAssertEqual(limited, ["r5"])
    }

    func testUpsertReplacesARunInPlace() async throws {
        let store = store()
        try await store.upsert(record("a", at: 1, status: .running))
        try await store.upsert(record("a", at: 1, status: .failed))
        let history = await store.history(of: "t")
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.status, .failed)
    }

    func testEvictedRunsLoseTheirLogsAndArtifacts() async throws {
        let store = store(limit: 1)
        try await store.upsert(record("old", at: 1))
        try await store.writeLog("old output", runID: "old")
        let artifacts = await store.artifactDirectory(task: "t", runID: "old")
        try FileManager.default.createDirectory(at: artifacts, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: artifacts.appendingPathComponent("a.txt"))
        try await store.upsert(record("new", at: 2))
        let oldLog = await store.log(runID: "old")
        XCTAssertNil(oldLog)
        XCTAssertFalse(FileManager.default.fileExists(atPath: artifacts.path))
    }

    func testRunLookupByIdAndPrefix() async throws {
        let store = store()
        try await store.upsert(record("abcd1234", at: 1))
        try await store.upsert(record("ffff0000", at: 2))
        let latest = await store.run(task: "t")
        XCTAssertEqual(latest?.id, "ffff0000")
        let byPrefix = await store.run(task: "t", id: "abcd")
        XCTAssertEqual(byPrefix?.id, "abcd1234")
        let missing = await store.run(task: "t", id: "zzz")
        XCTAssertNil(missing)
    }

    func testLogRoundTrip() async throws {
        let store = store()
        try await store.writeLog("hello\nworld\n", runID: "r")
        let text = await store.log(runID: "r")
        XCTAssertEqual(text, "hello\nworld\n")
    }

    func testEnableDisable() async throws {
        let store = store()
        try await store.setEnabled("a", false)
        try await store.setEnabled("b", false)
        try await store.setEnabled("a", true)
        let disabled = await store.disabledTasks()
        XCTAssertEqual(disabled, ["b"])
    }

    func testScheduleStatesRoundTrip() async throws {
        let store = store()
        let state = TaskScheduleState(
            nextRun: Date(timeIntervalSince1970: 100), fingerprint: "f", lastRunID: "x", lastStatus: .failed,
            lastRunAt: Date(timeIntervalSince1970: 50), lastMessage: "boom")
        try await store.saveScheduleStates(["t": state])
        let loaded = await store.scheduleStates()
        XCTAssertEqual(loaded["t"], state)
    }

    func testTriggersAreDrainedOnceOldestFirst() async throws {
        let store = store()
        try await store.enqueueTrigger(task: "b", now: Date(timeIntervalSince1970: 2))
        try await store.enqueueTrigger(task: "a", now: Date(timeIntervalSince1970: 1))
        let first = await store.drainTriggers().map(\.task)
        XCTAssertEqual(first, ["a", "b"])
        let second = await store.drainTriggers()
        XCTAssertTrue(second.isEmpty)
    }

    func testACorruptHistoryFileReadsAsEmptyInsteadOfBreakingTheScheduler() async throws {
        let store = store()
        try await store.upsert(record("a", at: 1))
        let file = store.root.appendingPathComponent("history/t.json")
        try Data("not json".utf8).write(to: file)
        let history = await store.history(of: "t")
        XCTAssertTrue(history.isEmpty)
        try await store.upsert(record("b", at: 2))
        let after = await store.history(of: "t").map(\.id)
        XCTAssertEqual(after, ["b"])
    }

    func testFilesAreOwnerOnly() async throws {
        let store = store()
        try await store.writeLog("secret-ish", runID: "r")
        let attributes = try FileManager.default.attributesOfItem(
            atPath: store.root.appendingPathComponent("logs/r.log").path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }

    /// Each store stands for a process: they share only the files.
    func testStoresSharingADirectoryLoseNoRecords() async throws {
        let root = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }  // temp files
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<20 {
                group.addTask {
                    let store = TaskStore(root: root)
                    try await store.upsert(
                        TaskRunRecord(
                            id: "r\(index)", task: "t", trigger: .manual, startedAt: Date(), status: .succeeded))
                    try await store.setEnabled("task\(index)", false)
                }
            }
            try await group.waitForAll()
        }
        let store = TaskStore(root: root)
        let runs = await store.history(of: "t")
        let disabled = await store.disabledTasks()
        XCTAssertEqual(runs.count, 20)
        XCTAssertEqual(disabled.count, 20)
    }

    func testARunWhoseProcessIsGoneIsMarkedInterrupted() async throws {
        let root = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }  // temp files
        let store = TaskStore(root: root)
        var live: FileLock? = try store.ownRun("live")
        for id in ["dead", "live"] {
            try await store.upsert(
                TaskRunRecord(id: id, task: "t", trigger: .manual, startedAt: Date(), status: .running))
        }
        try await store.interruptAbandonedRuns()
        let dead = await store.run(task: "t", id: "dead")
        let kept = await store.run(task: "t", id: "live")
        XCTAssertEqual(dead?.status, .failed)
        XCTAssertNotNil(dead?.endedAt)
        XCTAssertEqual(dead?.message, "interrupted: the process running it ended")
        XCTAssertEqual(kept?.status, .running)
        withExtendedLifetime(live) {}
        live = nil
    }
}

final class TaskLogBufferTests: XCTestCase {
    func testShortOutputIsKeptWhole() {
        var log = TaskLogBuffer(headBytes: 100, tailBytes: 100)
        log.append("hello ")
        log.append("world")
        XCTAssertEqual(log.text, "hello world")
    }

    func testLongOutputKeepsHeadAndTailAndSaysWhatWasDropped() {
        var log = TaskLogBuffer(headBytes: 10, tailBytes: 10)
        log.append(String(repeating: "a", count: 10))
        for index in 0..<100 { log.append("line\(index % 10)\n") }
        let text = log.text
        XCTAssertTrue(text.hasPrefix("aaaaaaaaaa"))
        XCTAssertTrue(text.contains("bytes of output omitted"))
        XCTAssertTrue(text.hasSuffix("line9\n"))
        XCTAssertLessThan(text.utf8.count, 120)
    }

    func testMultiByteCharactersAreNeverSplit() {
        var log = TaskLogBuffer(headBytes: 5, tailBytes: 6)
        log.append("héllo wörld ✓✓✓✓✓✓✓✓")
        XCTAssertNotNil(log.text.data(using: .utf8))
        XCTAssertFalse(log.text.contains("\u{FFFD}"))
    }

}
