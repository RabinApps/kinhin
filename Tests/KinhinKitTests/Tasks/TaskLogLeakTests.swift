import XCTest

@testable import KinhinKit

/// The saved log of a run never holds a piece of a secret, and a task cannot make its files undeletable.
final class TaskLogLeakTests: XCTestCase {
    private let secret = "s3cr3t-value-123"

    private func runner(_ executor: FakeTaskExecutor, store: TaskStore, clock: TestClock? = nil) -> TaskRunner {
        TaskRunner(
            executor: executor, store: store, secrets: FakeTaskSecrets(values: ["item": secret]),
            now: {
                clock?.advance(2)
                return clock?.now ?? Date()
            },
            sleep: { seconds in if seconds > 0 { try await Task.sleep(for: .seconds(seconds)) } },
            retryDelay: { _ in 0 })
    }

    private var task: TaskDefinition {
        var task = TaskDefinition(name: "t", run: "echo hi", isolation: .none)
        task.secrets = ["TOKEN": TaskSecret(keychain: "item")]
        return task
    }

    private func lines(_ bytes: Int) -> String {
        String(repeating: String(repeating: "x", count: 99) + "\n", count: bytes / 100)
            + String(repeating: "y", count: bytes % 100)
    }

    func testASecretAcrossTheHeadCutIsNotSavedInPieces() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let head = lines(TaskLogBuffer.defaultHeadBytes - 6) + secret + "\n"
        let executor = FakeTaskExecutor(.init(output: [head, lines(TaskLogBuffer.defaultTailBytes + 4096)]))
        let record = await runner(executor, store: store).run(task, trigger: .manual)
        let saved = await store.log(runID: record.id)
        let log = try XCTUnwrap(saved)
        XCTAssertTrue(log.contains("bytes of output omitted"))
        XCTAssertFalse(log.contains("s3cr3"))
    }

    func testASecretAcrossTheTailCutIsNotSavedInPieces() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let after = lines(TaskLogBuffer.defaultTailBytes - 8)
        let executor = FakeTaskExecutor(
            .init(output: [lines(TaskLogBuffer.defaultHeadBytes + 4096), secret + "\n", after]))
        let record = await runner(executor, store: store).run(task, trigger: .manual)
        let saved = await store.log(runID: record.id)
        let log = try XCTUnwrap(saved)
        XCTAssertTrue(log.contains("bytes of output omitted"))
        XCTAssertFalse(log.contains("e-123"))
    }

    func testAHalfArrivedSecretIsNotFlushed() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let executor = FakeTaskExecutor(.init(output: ["ready\ns3cr3t-va"], holds: true))
        let runner = runner(executor, store: store, clock: TestClock(Date()))
        let definition = task
        let run = Task { await runner.run(definition, trigger: .manual) }
        var log = ""
        for _ in 0..<500 where !log.contains("ready") {
            try await Task.sleep(for: .milliseconds(10))
            if let id = await store.run(task: "t")?.id { log = await store.log(runID: id) ?? "" }
        }
        run.cancel()
        _ = await run.value
        XCTAssertTrue(log.contains("ready"))
        XCTAssertFalse(log.contains("s3cr3t"), log)
    }

    // MARK: - Undeletable artifacts

    /// A directory holding what `rm -rf` cannot remove: a `uchg` file, a mode 000 directory, and a link out of it.
    private func plant(in directory: URL, outside: URL) throws {
        let files = FileManager.default
        let closed = directory.appendingPathComponent("closed", isDirectory: true)
        try files.createDirectory(at: closed, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: closed.appendingPathComponent("inner"))
        let frozen = directory.appendingPathComponent("frozen")
        try Data("x".utf8).write(to: frozen)
        try Data("keep".utf8).write(to: outside)
        try files.createSymbolicLink(at: directory.appendingPathComponent("link"), withDestinationURL: outside)
        #if canImport(Darwin)
            XCTAssertEqual(chflags(outside.path, UInt32(UF_IMMUTABLE)), 0)
            XCTAssertEqual(chflags(frozen.path, UInt32(UF_IMMUTABLE)), 0)
        #endif
        XCTAssertEqual(chmod(closed.path, 0), 0)
        addTeardownBlock {
            #if canImport(Darwin)
                _ = chflags(outside.path, 0)
                _ = chflags(frozen.path, 0)
            #endif
            _ = chmod(closed.path, 0o700)
        }
    }

    private func assertUntouched(_ outside: URL) throws {
        XCTAssertEqual(try String(contentsOf: outside, encoding: .utf8), "keep")
        #if canImport(Darwin)
            var info = stat()
            XCTAssertEqual(stat(outside.path, &info), 0)
            XCTAssertNotEqual(info.st_flags & UInt32(UF_IMMUTABLE), 0, "a link was followed")
        #endif
    }

    func testPruningRemovesArtifactsTheTaskMadeUndeletable() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory(), historyLimit: 1)
        let old = TaskRunRecord(id: "old", task: "t", trigger: .manual, startedAt: Date(), status: .succeeded)
        try await store.upsert(old)
        let artifacts = await store.artifactDirectory(task: "t", runID: "old")
        let outside = TaskTestDates.temporaryDirectory().appendingPathComponent("outside")
        try plant(in: artifacts, outside: outside)
        var new = old
        new.id = "new"
        try await store.upsert(new)
        XCTAssertFalse(FileManager.default.fileExists(atPath: artifacts.path))
        try assertUntouched(outside)
    }

    func testARetryClearsArtifactsTheTaskMadeUndeletable() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let executor = FakeTaskExecutor(.init(files: ["new.txt": "n"]))
        var definition = task
        definition.artifacts = ["*"]
        let artifacts = await store.artifactDirectory(task: "t", runID: "fixed")
        let outside = TaskTestDates.temporaryDirectory().appendingPathComponent("outside")
        try plant(in: artifacts, outside: outside)
        let runner = TaskRunner(
            executor: executor, store: store, secrets: FakeTaskSecrets(values: ["item": secret]),
            makeID: { "fixed" })
        let record = await runner.run(definition, trigger: .manual)
        XCTAssertEqual(record.artifacts, ["new.txt"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: artifacts.appendingPathComponent("frozen").path))
        try assertUntouched(outside)
    }
}
