import Foundation

/// Runs one task to its end: resolves secrets, starts an attempt on the executor, enforces the timeout, captures the
/// bounded log, retries failures, collects artifacts, destroys the instance, and records the outcome in the store.
/// It is what both the daemon's scheduler and `kinhin task run` (without a daemon) call.
public struct TaskRunner: Sendable {
    let executor: any TaskExecutor
    let store: TaskStore
    let secrets: any TaskSecretResolving
    let now: @Sendable () -> Date
    /// Sleeps `seconds`; throws `CancellationError` when cancelled. Injected so tests do not wait.
    let sleep: @Sendable (TimeInterval) async throws -> Void
    /// Seconds to wait before attempt `n + 1` after attempt `n` failed.
    let retryDelay: @Sendable (Int) -> TimeInterval
    let makeID: @Sendable () -> String

    public init(
        executor: any TaskExecutor, store: TaskStore, secrets: any TaskSecretResolving = KeychainTaskSecrets(),
        now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
        retryDelay: @escaping @Sendable (Int) -> TimeInterval = { min(30 * pow(2, Double($0 - 1)), 600) },
        makeID: @escaping @Sendable () -> String = { TaskRunRecord.newID() }
    ) {
        self.executor = executor
        self.store = store
        self.secrets = secrets
        self.now = now
        self.sleep = sleep
        self.retryDelay = retryDelay
        self.makeID = makeID
    }

    /// How one attempt ended.
    private enum Outcome: Sendable {
        case exited(Int32)
        case timedOut
        case cancelled
        case failed(TaskRunReason.Failure, retryable: Bool)
    }

    /// Runs `task` and returns its final record (also written to the store). `onOutput` sees the redacted output as it
    /// is produced. Cancelling the calling task stops the run and records it as cancelled.
    public func run(
        _ task: TaskDefinition, trigger: TaskRunTrigger, scheduledFor: Date? = nil,
        onStart: (@Sendable (TaskRunRecord) -> Void)? = nil, onOutput: (@Sendable (String) -> Void)? = nil
    ) async -> TaskRunRecord {
        let runID = makeID()
        // Held across processes until this returns: the daemon and every `kinhin task run` see the same lock.
        var slot: FileLock?
        defer { withExtendedLifetime(slot) {} }
        var refused: (status: TaskRunStatus, reason: TaskRunReason)?
        do {
            slot = try await taskSlot(task)
            if slot == nil, task.concurrency == .forbid {
                refused = (.skipped, .skipped(.alreadyRunning))
            }
        } catch is CancellationError {
            refused = (.cancelled, .cancelled)
        } catch {
            refused = (.failed, .failed(.couldNotLock(detail: error.localizedDescription)))
        }
        var record = TaskRunRecord(
            id: runID, task: task.name, trigger: trigger, scheduledFor: scheduledFor, startedAt: now(),
            status: .running, attempts: 0)
        if let refused {
            record.status = refused.status
            record.reason = refused.reason.redacted()
            record.endedAt = record.startedAt
            await persist(record)
            return record
        }
        var owner: FileLock?
        do {
            owner = try store.ownRun(runID)
        } catch {
            Log.warn("tasks", "marking run \(runID) as running failed: \(error.localizedDescription)")
        }
        defer {
            withExtendedLifetime(owner) {}
            store.disownRun(runID)
        }
        await persist(record)
        onStart?(record)
        var log = TaskLogBuffer()
        var outcome = Outcome.failed(.didNotStart, retryable: false)
        let attempts = task.retries + 1
        for attempt in 1...attempts {
            record.attempts = attempt
            if attempt > 1 { log.append("\n--- attempt \(attempt) of \(attempts) ---\n") }
            let result = await runAttempt(task, record: &record, attempt: attempt, log: &log, onOutput: onOutput)
            outcome = result
            guard attempt < attempts, isRetryable(result) else { break }
            do {
                try await sleep(retryDelay(attempt))
            } catch {
                outcome = .cancelled
                break
            }
        }
        finish(&record, outcome: outcome, timeout: task.timeout)
        record.endedAt = now()
        // The log lands before the record says the run is over: the CLI reads it right after.
        await bestEffortAsync("tasks", "writing the log of run \(record.id)") {
            try await store.writeLog(LogRedactor.redact(log.text), runID: record.id)
        }
        await persist(record)
        return record
    }

    /// A failed exit, a timeout and a start that hit a transient problem are worth another attempt; a refusal, a
    /// missing secret and a cancellation are not.
    private func isRetryable(_ outcome: Outcome) -> Bool {
        switch outcome {
        case .exited(let code): return code != 0
        case .timedOut: return true
        case .failed(_, let retryable): return retryable
        case .cancelled: return false
        }
    }

    /// nil when the task allows overlap, or forbids it and a run is going. `queue` waits for its turn.
    private func taskSlot(_ task: TaskDefinition) async throws -> FileLock? {
        guard task.concurrency != .allow else { return nil }
        while true {
            do {
                return try store.lockTask(task.name)
            } catch let error as POSIXError where error.code == .EWOULDBLOCK {
                guard task.concurrency == .queue else { return nil }
                try await sleep(1)
            }
        }
    }

    // MARK: - One attempt

    private func runAttempt(
        _ task: TaskDefinition, record: inout TaskRunRecord, attempt: Int, log: inout TaskLogBuffer,
        onOutput: (@Sendable (String) -> Void)?
    ) async -> Outcome {
        let secretValues: [String: String]
        do {
            secretValues = try resolveSecrets(task)
        } catch let error as TaskError {
            return .failed(.taskError(error), retryable: false)
        } catch {
            return .failed(.couldNotStart(detail: error.localizedDescription), retryable: false)
        }
        // A secret with `env: true` is also exported as the variable it is named after, so programs that read
        // their settings from the environment run unchanged. The file is still written either way.
        var environment = task.env
        for (name, secret) in task.secrets.sorted(by: { $0.key < $1.key }) where secret.env {
            guard let value = secretValues[name] else { continue }
            guard !value.contains("\0") else {
                return .failed(
                    .couldNotStart(
                        detail:
                            "secret \(name) contains a NUL byte and cannot be an environment variable; remove env: true "
                            + "to use it as a file only"),
                    retryable: false)
            }
            environment[name] = value
        }
        let execution: any TaskExecution
        do {
            execution = try await executor.start(
                TaskExecutionRequest(
                    task: task, runID: record.id, attempt: attempt, environment: environment, secrets: secretValues))
        } catch is CancellationError {
            return .cancelled
        } catch let error as TaskError {
            // A refusal (isolation not available) will not change on a retry.
            return .failed(.taskError(error), retryable: false)
        } catch {
            return .failed(.couldNotStart(detail: error.localizedDescription), retryable: true)
        }

        let runID = record.id
        let initialLog = log
        let pump = Task { [store, now] in
            var buffer = initialLog
            var flushed = now()
            var live = LogRedactor.ChunkedOutput()
            for await chunk in execution.output {
                // The log gets the masked text only: bounding it first could cut a secret into unmasked pieces.
                let shown = live.append(chunk)
                buffer.append(shown)
                if !shown.isEmpty { onOutput?(shown) }
                if now().timeIntervalSince(flushed) >= 1 {
                    flushed = now()
                    await bestEffortAsync("tasks", "writing the log of a running task") {
                        try await store.writeLog(LogRedactor.redact(buffer.text), runID: runID)
                    }
                }
            }
            let rest = live.finish()
            buffer.append(rest)
            if !rest.isEmpty { onOutput?(rest) }
            return buffer
        }
        let outcome = await withTaskCancellationHandler {
            await race(execution, timeout: task.timeout)
        } onCancel: {
            Task { await execution.cancel() }
        }
        log = await pump.value

        if case .cancelled = outcome {} else { await collect(task, execution: execution, record: &record) }
        // Teardown runs even when the caller was cancelled: a cancelled task would skip an await-based cleanup.
        do {
            try await Task.detached { try await execution.destroy() }.value
        } catch {
            // What the run left behind is a failure of the run, and its instance is not reused.
            if let error = error as? TaskError { return .failed(.taskError(error), retryable: false) }
            return .failed(.lostTask(detail: "teardown failed: \(error.localizedDescription)"), retryable: false)
        }
        return outcome
    }

    /// Waits for the process or the timeout, whichever comes first; a timeout cancels the process.
    private func race(_ execution: any TaskExecution, timeout: TimeInterval) async -> Outcome {
        await withTaskGroup(of: Outcome?.self) { group in
            group.addTask {
                do {
                    return .exited(try await execution.wait())
                } catch is CancellationError {
                    return .cancelled
                } catch {
                    return .failed(.lostTask(detail: error.localizedDescription), retryable: true)
                }
            }
            group.addTask {
                do {
                    try await sleep(timeout)
                    return .timedOut
                } catch {
                    return nil  // the process ended first and cancelled the timer
                }
            }
            var decided: Outcome?
            while let next = await group.next() {
                guard let outcome = next else { continue }
                if decided == nil {
                    decided = outcome
                    if case .timedOut = outcome { await execution.cancel() }
                    group.cancelAll()
                }
            }
            return decided ?? .cancelled
        }
    }

    private func collect(_ task: TaskDefinition, execution: any TaskExecution, record: inout TaskRunRecord) async {
        guard !task.artifacts.isEmpty else { return }
        let destination = await store.artifactDirectory(task: task.name, runID: record.id)
        // A retry starts clean: an earlier attempt's files would stop the copy or pass for this one's.
        record.artifacts = []
        do {
            try RunDirectory.remove(destination)
            record.artifacts = try await execution.collectArtifacts(matching: task.artifacts, into: destination)
        } catch {
            Log.warn("tasks", "collecting the artifacts of \(task.name) failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Secrets, outcome, persistence

    /// Each secret read from the Keychain, by the name its file gets.
    private func resolveSecrets(_ task: TaskDefinition) throws -> [String: String] {
        var values: [String: String] = [:]
        var missing: [TaskMissingSecret] = []
        for (name, secret) in task.secrets {
            do {
                guard let value = try secrets.secret(item: secret.keychain) else {
                    missing.append(TaskMissingSecret(env: name, item: secret.keychain))
                    continue
                }
                values[name] = value
                mask(value, of: name)
            } catch {
                missing.append(TaskMissingSecret(env: name, item: secret.keychain, detail: error.localizedDescription))
            }
        }
        if !missing.isEmpty { throw TaskError.secretsMissing(missing) }
        return values
    }

    /// Each line of a value over several is masked too: `set -x`, `head` or a program's error can print one alone.
    private func mask(_ value: String, of name: String) {
        LogRedactor.registerSecret(value)
        let lines = value.split(whereSeparator: \.isNewline).map(String.init)
        if lines.count > 1 { lines.forEach(LogRedactor.registerSecret) }
        let length = value.trimmingCharacters(in: .whitespacesAndNewlines).count
        guard length < LogRedactor.minimumMaskedLength else { return }
        Log.warn(
            "tasks",
            "the secret \(name) is shorter than \(LogRedactor.minimumMaskedLength) characters, so it is not masked in "
                + "logs; use a longer value, or keep it out of the output")
    }

    private func finish(_ record: inout TaskRunRecord, outcome: Outcome, timeout: TimeInterval) {
        switch outcome {
        case .exited(0):
            record.status = .succeeded
            record.exitCode = 0
        case .exited(let code):
            record.status = .failed
            record.exitCode = code
            record.reason = .exited(code: code)
        case .timedOut:
            record.status = .timedOut
            record.reason = .timedOut(timeout: timeout)
        case .cancelled:
            record.status = .cancelled
            record.reason = .cancelled
        case .failed(let failure, _):
            record.status = .failed
            record.reason = .failed(failure.redacted())
        }
    }

    private func persist(_ record: TaskRunRecord) async {
        await bestEffortAsync("tasks", "recording run \(record.id) of \(record.task)") {
            try await store.upsert(record)
        }
    }
}
