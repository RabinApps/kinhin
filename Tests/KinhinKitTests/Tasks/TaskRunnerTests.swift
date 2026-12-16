import XCTest

@testable import KinhinKit

final class TaskRunnerTests: XCTestCase {
    private func harness(
        _ executor: FakeTaskExecutor, secrets: [String: String] = [:]
    ) -> (runner: TaskRunner, store: TaskStore) {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory(), historyLimit: 20)
        let runner = TaskRunner(
            executor: executor, store: store, secrets: FakeTaskSecrets(values: secrets),
            // 0 returns at once (a retry delay); anything longer really sleeps, so a timeout test can use 50ms and
            // every other test's 1h timeout is cancelled when its process ends.
            sleep: { seconds in if seconds > 0 { try await Task.sleep(for: .seconds(seconds)) } },
            retryDelay: { _ in 0 })
        return (runner, store)
    }

    private func task(_ configure: (inout TaskDefinition) -> Void = { _ in }) -> TaskDefinition {
        var task = TaskDefinition(name: "t", run: "echo hi", isolation: .none)
        configure(&task)
        return task
    }

    func testSuccessIsRecordedWithItsLog() async throws {
        let executor = FakeTaskExecutor(.init(output: ["hello\n", "world\n"]))
        let (runner, store) = harness(executor)
        let record = await runner.run(task(), trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertEqual(record.exitCode, 0)
        XCTAssertEqual(record.attempts, 1)
        XCTAssertNotNil(record.endedAt)
        let log = await store.log(runID: record.id)
        XCTAssertEqual(log, "hello\nworld\n")
        let stored = await store.run(task: "t")
        // Stored dates are whole seconds (ISO 8601), so compare what a reader acts on.
        XCTAssertEqual([stored?.id, stored?.status.rawValue], [record.id, record.status.rawValue])
        XCTAssertEqual(executor.destroyedRunIDs, [record.id])
    }

    func testOutputStreamsToTheCallbackRedacted() async throws {
        let executor = FakeTaskExecutor(.init(output: ["token=s3cr3t-value-123\n"]))
        let (runner, _) = harness(executor, secrets: ["item": "s3cr3t-value-123"])
        let seen = Locked<[String]>([])
        let record = await runner.run(
            task { $0.secrets = ["TOKEN": TaskSecret(keychain: "item")] }, trigger: .manual,
            onOutput: { chunk in seen.withLock { $0.append(chunk) } })
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertFalse(seen.withLock { $0 }.joined().contains("s3cr3t-value-123"))
    }

    func testASecretSplitAcrossChunksIsMaskedInTheLiveOutput() async throws {
        // One secret on a line, one over two lines, one at the very end with no newline.
        let secrets = ["a": "s3cr3t-value-123", "b": "first-line-of-key\nsecond-line-of-key", "c": "trailing-secret-9"]
        let output = [
            "one s3cr3t-va", "lue-123 done\ntwo first-line-of-key\n", "second-line-", "of-key\nthree trailing-",
            "secret-9",
        ]
        let (runner, _) = harness(FakeTaskExecutor(.init(output: output)), secrets: secrets)
        let seen = Locked<[String]>([])
        _ = await runner.run(
            task {
                $0.secrets = [
                    "A": TaskSecret(keychain: "a"), "B": TaskSecret(keychain: "b"), "C": TaskSecret(keychain: "c"),
                ]
            }, trigger: .manual,
            onOutput: { chunk in seen.withLock { $0.append(chunk) } })
        let shown = seen.withLock { $0 }.joined()
        XCTAssertEqual(shown, "one [REDACTED] done\ntwo [REDACTED]\nthree [REDACTED]")
    }

    func testCompleteLinesAreShownBeforeTheTaskEnds() async throws {
        let executor = FakeTaskExecutor(.init(output: ["ready\n"], holds: true))
        let (runner, _) = harness(executor)
        let shown = expectation(description: "the line is shown while the task still runs")
        shown.assertForOverFulfill = false
        let definition = task()
        let run = Task {
            await runner.run(definition, trigger: .manual, onOutput: { if $0 == "ready\n" { shown.fulfill() } })
        }
        await fulfillment(of: [shown], timeout: 5)
        run.cancel()
        _ = await run.value
    }

    func testNonZeroExitFailsWithItsCode() async throws {
        let (runner, store) = harness(FakeTaskExecutor(.init(exitCode: 3, output: ["boom\n"])))
        let record = await runner.run(task(), trigger: .schedule)
        XCTAssertEqual(record.status, .failed)
        XCTAssertEqual(record.exitCode, 3)
        XCTAssertEqual(record.message, "exited with code 3")
        let log = await store.log(runID: record.id)
        XCTAssertEqual(log, "boom\n")
    }

    func testRetriesUntilItSucceeds() async throws {
        let executor = FakeTaskExecutor(.init(exitCode: 1), .init(exitCode: 1), .init(exitCode: 0, output: ["ok\n"]))
        let (runner, store) = harness(executor)
        let record = await runner.run(task { $0.retries = 3 }, trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertEqual(record.attempts, 3)
        XCTAssertEqual(executor.requests.map(\.attempt), [1, 2, 3])
        let log = await store.log(runID: record.id)
        XCTAssertTrue(try XCTUnwrap(log).contains("--- attempt 2 of 4 ---"))
    }

    func testGivesUpAfterTheLastRetry() async throws {
        let executor = FakeTaskExecutor(.init(exitCode: 2))
        let record = await harness(executor).runner.run(task { $0.retries = 2 }, trigger: .manual)
        XCTAssertEqual(record.status, .failed)
        XCTAssertEqual(record.attempts, 3)
        XCTAssertEqual(executor.requests.count, 3)
    }

    func testTimeoutStopsTheRunAndRecordsIt() async throws {
        let executor = FakeTaskExecutor(.init(holds: true))
        let record = await harness(executor).runner.run(task { $0.timeout = 0.05 }, trigger: .manual)
        XCTAssertEqual(record.status, .timedOut)
        XCTAssertTrue(try XCTUnwrap(record.message).contains("timeout"))
        XCTAssertEqual(executor.destroyedRunIDs, [record.id])
    }

    func testCancellingTheCallerCancelsTheRun() async throws {
        let executor = FakeTaskExecutor(.init(holds: true))
        let (runner, store) = harness(executor)
        let definition = task()
        let work = Task { await runner.run(definition, trigger: .manual) }
        while executor.requests.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        work.cancel()
        let record = await work.value
        XCTAssertEqual(record.status, .cancelled)
        let stored = await store.run(task: "t")
        XCTAssertEqual(stored?.status, .cancelled)
        XCTAssertEqual(executor.destroyedRunIDs, [record.id])
    }

    func testSecretsAreResolvedIntoTheEnvironmentNotTheRecord() async throws {
        let executor = FakeTaskExecutor()
        let (runner, store) = harness(executor, secrets: ["key-item": "value-123456"])
        let record = await runner.run(
            task {
                $0.env = ["A": "1"]
                $0.secrets = ["API_KEY": TaskSecret(keychain: "key-item")]
            }, trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertEqual(executor.requests.first?.environment, ["A": "1"], "a file-only secret is never a variable")
        XCTAssertEqual(executor.requests.first?.secrets, ["API_KEY": "value-123456"])
        let log = await store.log(runID: record.id) ?? ""
        let stored = try JSONEncoder().encode(await store.history(of: "t"))
        XCTAssertFalse(String(decoding: stored, as: UTF8.self).contains("value-123456"))
        XCTAssertFalse(log.contains("value-123456"))
    }

    func testAMissingSecretFailsWithoutStartingAnythingOrRetrying() async throws {
        let executor = FakeTaskExecutor()
        let record = await harness(executor).runner.run(
            task {
                $0.secrets = ["API_KEY": TaskSecret(keychain: "absent-item")]
                $0.retries = 3
            }, trigger: .manual)
        XCTAssertEqual(record.status, .failed)
        XCTAssertTrue(try XCTUnwrap(record.message).contains("absent-item"))
        XCTAssertTrue(executor.requests.isEmpty)
    }

    func testEveryMissingSecretIsNamedInOneFailure() async throws {
        let executor = FakeTaskExecutor()
        let record = await harness(executor, secrets: ["present-item": "value-123456"]).runner.run(
            task {
                $0.secrets = [
                    "ONE": TaskSecret(keychain: "absent-one"), "TWO": TaskSecret(keychain: "present-item"),
                    "THREE": TaskSecret(keychain: "absent-three"),
                ]
                $0.retries = 3
            }, trigger: .manual)
        XCTAssertEqual(record.status, .failed)
        let message = try XCTUnwrap(record.message)
        XCTAssertTrue(message.contains("absent-one"), message)
        XCTAssertTrue(message.contains("absent-three"), message)
        XCTAssertFalse(message.contains("present-item"), message)
        XCTAssertTrue(executor.requests.isEmpty)
    }

    func testASecretWithEnvIsAlsoExportedToTheEnvironment() async throws {
        let executor = FakeTaskExecutor(.init(output: ["token=s3cr3t-value-123\n"]))
        let (runner, store) = harness(executor, secrets: ["key-item": "s3cr3t-value-123"])
        let record = await runner.run(
            task {
                $0.isolation = .strict
                $0.env = ["A": "1"]
                $0.secrets = [
                    "API_KEY": TaskSecret(keychain: "key-item", env: true),
                    "FILE_ONLY": TaskSecret(keychain: "key-item"),
                ]
            }, trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertEqual(executor.requests.first?.environment, ["A": "1", "API_KEY": "s3cr3t-value-123"])
        XCTAssertEqual(
            executor.requests.first?.secrets, ["API_KEY": "s3cr3t-value-123", "FILE_ONLY": "s3cr3t-value-123"])
        let log = await store.log(runID: record.id) ?? ""
        XCTAssertFalse(log.contains("s3cr3t-value-123"), "an exported secret is still masked in the log")
        XCTAssertTrue(log.contains("[REDACTED]"), log)
    }

    func testAnEnvSecretWithNulFailsWithoutStartingAndIsNotRetried() async throws {
        let executor = FakeTaskExecutor()
        let (runner, _) = harness(executor, secrets: ["key-item": "bad\0value"])
        let record = await runner.run(
            task {
                $0.isolation = .strict
                $0.retries = 3
                $0.secrets = ["API_KEY": TaskSecret(keychain: "key-item", env: true)]
            }, trigger: .manual)
        XCTAssertEqual(record.status, .failed)
        XCTAssertTrue(try XCTUnwrap(record.message).contains("NUL"), record.message ?? "")
        XCTAssertTrue(executor.requests.isEmpty)
    }

    func testAFileOnlySecretWithNulStillRuns() async throws {
        let executor = FakeTaskExecutor()
        let (runner, _) = harness(executor, secrets: ["key-item": "bad\0value"])
        let record = await runner.run(
            task {
                $0.isolation = .strict
                $0.secrets = ["API_KEY": TaskSecret(keychain: "key-item")]
            }, trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertEqual(executor.requests.first?.secrets, ["API_KEY": "bad\0value"])
    }

    func testAnExecutorThatCannotStartFailsTheRunAndRetriesTransientOnes() async throws {
        let executor = FakeTaskExecutor(.init(startError: ShellError.launchFailed("no VM")), .init())
        let record = await harness(executor).runner.run(task { $0.retries = 1 }, trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertEqual(executor.requests.count, 2)
    }

    func testAnIsolationRefusalIsNotRetried() async throws {
        let executor = FakeTaskExecutor(.init(startError: TaskError.isolationUnavailable(.strict)))
        let record = await harness(executor).runner.run(task { $0.retries = 3 }, trigger: .manual)
        XCTAssertEqual(record.status, .failed)
        XCTAssertEqual(executor.requests.count, 1)
    }

    func testArtifactsAreCollectedIntoTheStore() async throws {
        let executor = FakeTaskExecutor(.init(files: ["out/a.txt": "A", "out/b.log": "B", "skip.me": "C"]))
        let (runner, store) = harness(executor)
        let record = await runner.run(task { $0.artifacts = ["out/*.txt"] }, trigger: .manual)
        XCTAssertEqual(record.artifacts, ["out/a.txt"])
        let directory = await store.artifactDirectory(task: "t", runID: record.id)
        XCTAssertEqual(try String(contentsOf: directory.appendingPathComponent("out/a.txt"), encoding: .utf8), "A")
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("skip.me").path))
    }

    func testFailedRunsStillKeepTheirArtifacts() async throws {
        let executor = FakeTaskExecutor(.init(exitCode: 1, files: ["crash.txt": "dump"]))
        let record = await harness(executor).runner.run(task { $0.artifacts = ["*.txt"] }, trigger: .manual)
        XCTAssertEqual(record.status, .failed)
        XCTAssertEqual(record.artifacts, ["crash.txt"])
    }

    func testTheDefaultExecutorFailsClosedForIsolatedTasks() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let runner = TaskRunner(
            executor: DefaultTaskExecutor(workRoot: TaskTestDates.temporaryDirectory()), store: store,
            secrets: FakeTaskSecrets())
        // Docker containers share a kernel. (Anything that would boot a VM is not tried here.)
        for (isolation, runtime) in [(TaskIsolation.strict, TaskRuntimeKind.docker), (.shared, .docker)] {
            let record = await runner.run(
                task {
                    $0.isolation = isolation
                    $0.runtime = runtime
                }, trigger: .manual)
            XCTAssertEqual(record.status, .failed)
            XCTAssertTrue(try XCTUnwrap(record.message).contains("isolation '\(isolation.rawValue)'"))
        }
    }

    /// Two runners on one store stand for the daemon and a `kinhin task run` beside it.
    func testForbidSkipsARunWhileAnotherProcessRunsTheTask() async throws {
        let executor = FakeTaskExecutor(.init(holds: true))
        let (first, store) = harness(executor)
        let other = TaskRunner(
            executor: FakeTaskExecutor(), store: TaskStore(root: store.root),
            secrets: FakeTaskSecrets(values: [:]))
        let started = expectation(description: "the first run started")
        let definition = task()
        let run = Task {
            await first.run(definition, trigger: .manual, onStart: { _ in started.fulfill() })
        }
        await fulfillment(of: [started], timeout: 5)
        let second = await other.run(definition, trigger: .manual)
        XCTAssertEqual(second.status, .skipped)
        // A live run is not mistaken for an abandoned one.
        try await store.interruptAbandonedRuns()
        let during = await store.history(of: "t").map(\.status)
        XCTAssertEqual(during, [.skipped, .running])
        run.cancel()
        _ = await run.value
        let third = await other.run(definition, trigger: .manual)
        XCTAssertEqual(third.status, .succeeded)
    }

    func testQueueWaitsForTheRunOfAnotherProcess() async throws {
        let (runner, store) = harness(FakeTaskExecutor())
        let held = Locked<FileLock?>(try store.lockTask("t"))
        let waiting = TaskRunner(
            executor: FakeTaskExecutor(), store: store, secrets: FakeTaskSecrets(values: [:]),
            // The wait for the lock ends it; the timeout's sleep is cancelled.
            sleep: { seconds in
                if seconds == 1 { held.withLock { $0 = nil } } else { try await Task.sleep(for: .seconds(seconds)) }
            })
        let record = await waiting.run(task { $0.concurrency = .queue }, trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertNil(held.withLock { $0 })
        let next = await runner.run(task(), trigger: .manual)
        XCTAssertEqual(next.status, .succeeded)
    }

    func testARetryReplacesTheFailedAttemptsArtifacts() async throws {
        let executor = FakeTaskExecutor(
            .init(exitCode: 1, files: ["report.txt": "bad", "only-first.txt": "x"]),
            .init(files: ["report.txt": "good"]))
        let (runner, store) = harness(executor)
        let record = await runner.run(
            task {
                $0.retries = 1
                $0.artifacts = ["*.txt"]
            }, trigger: .manual)
        XCTAssertEqual(record.status, .succeeded)
        XCTAssertEqual(record.artifacts, ["report.txt"])
        let directory = await store.artifactDirectory(task: "t", runID: record.id)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["report.txt"])
        XCTAssertEqual(
            try String(contentsOf: directory.appendingPathComponent("report.txt"), encoding: .utf8), "good")
    }

    func testATimeoutStopsTheHostTasksChildProcesses() async throws {
        let root = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }  // temp files
        let runner = TaskRunner(
            executor: HostTaskExecutor(workRoot: root.appendingPathComponent("work")),
            store: TaskStore(root: root.appendingPathComponent("store")), secrets: FakeTaskSecrets(values: [:]))
        let started = Date()
        let record = await runner.run(
            task {
                $0.run = "sleep 60 & wait"
                $0.timeout = 1
            }, trigger: .manual)
        XCTAssertEqual(record.status, .timedOut)
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }
}
