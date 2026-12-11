import Foundation

/// Everything the task scheduler persists, under one directory (`state/tasks/`):
///
///     schedule.json            next/last run per task          (written by the daemon)
///     disabled.json            tasks switched off              (written by `task enable|disable`)
///     queue.json               runs waiting to start           (written by the daemon)
///     history/<task>.json      the last `historyLimit` runs    (written by whoever runs the task)
///     logs/<run>.log           one bounded log per run
///     triggers/<id>.json       `task run` requests for the daemon
///     artifacts/<task>/<run>/  files collected from the run
///     store.lock               held while history or the enabled flags are changed
///     locks/<task>.lock        held by the run of a task that does not allow overlap
///     running/<run>.lock       held by the process running that run
///
/// Every write is a whole-file atomic replace, so the CLI can read while the daemon writes. History and logs are
/// bounded: a task keeps `historyLimit` runs, and a run's log and artifacts go when its record does.
public actor TaskStore {
    public nonisolated let root: URL
    public nonisolated let historyLimit: Int
    private let fileManager = FileManager.default

    public init(
        root: URL = Paths.stateDirectory.appendingPathComponent("tasks", isDirectory: true), historyLimit: Int = 50
    ) {
        self.root = root
        self.historyLimit = max(1, historyLimit)
    }

    // MARK: - Layout

    private var scheduleFile: URL { root.appendingPathComponent("schedule.json") }
    private var queueFile: URL { root.appendingPathComponent("queue.json") }
    private var disabledFile: URL { root.appendingPathComponent("disabled.json") }
    private func historyFile(_ task: String) -> URL { dir("history").appendingPathComponent("\(task).json") }
    private func logFile(_ runID: String) -> URL { dir("logs").appendingPathComponent("\(runID).log") }
    private func dir(_ name: String) -> URL { root.appendingPathComponent(name, isDirectory: true) }

    /// Where the artifacts of one run are collected.
    public func artifactDirectory(task: String, runID: String) -> URL {
        dir("artifacts").appendingPathComponent(task, isDirectory: true).appendingPathComponent(
            runID, isDirectory: true)
    }

    // MARK: - Schedule state

    public func scheduleStates() -> [String: TaskScheduleState] {
        load(scheduleFile) ?? [:]
    }

    public func saveScheduleStates(_ states: [String: TaskScheduleState]) throws {
        try write(states, to: scheduleFile)
    }

    // MARK: - Queue

    func queuedRuns() -> [String: [TaskScheduler.Pending]] {
        load(queueFile) ?? [:]
    }

    func saveQueuedRuns(_ queue: [String: [TaskScheduler.Pending]]) throws {
        try write(queue, to: queueFile)
    }

    // MARK: - Enabled flag

    public func disabledTasks() -> Set<String> {
        Set(load(disabledFile) as [String]? ?? [])
    }

    public func setEnabled(_ task: String, _ enabled: Bool) throws {
        try locked {
            var disabled = disabledTasks()
            if enabled { disabled.remove(task) } else { disabled.insert(task) }
            try write(disabled.sorted(), to: disabledFile)
        }
    }

    // MARK: - History

    /// The task's runs, newest first.
    public func history(of task: String, limit: Int? = nil) -> [TaskRunRecord] {
        let records: [TaskRunRecord] = load(historyFile(task)) ?? []
        let newestFirst = Array(records.reversed())
        return limit.map { Array(newestFirst.prefix($0)) } ?? newestFirst
    }

    /// Adds `record`, or replaces the one with the same id (a run is recorded when it starts and again when it ends).
    /// Past `historyLimit` the oldest runs are dropped with their logs and artifacts.
    public func upsert(_ record: TaskRunRecord) throws {
        try locked { try replace(record) }
    }

    private func replace(_ record: TaskRunRecord) throws {
        var records: [TaskRunRecord] = load(historyFile(record.task)) ?? []
        if let index = records.firstIndex(where: { $0.id == record.id }) {
            records[index] = record
        } else {
            records.append(record)
        }
        if records.count > historyLimit {
            for dropped in records.prefix(records.count - historyLimit) { forget(dropped) }
            records.removeFirst(records.count - historyLimit)
        }
        try write(records, to: historyFile(record.task))
    }

    /// The run with this id (or id prefix) of `task`, or the newest run when `id` is nil.
    public func run(task: String, id: String? = nil) -> TaskRunRecord? {
        let runs = history(of: task)
        guard let id else { return runs.first }
        return runs.first { $0.id == id } ?? runs.first { $0.id.hasPrefix(id) }
    }

    // MARK: - Locks (shared by every process that uses this store)

    /// The lock of a task that does not allow overlapping runs. Throws `POSIXError(.EWOULDBLOCK)` while another run,
    /// of this process or another, holds it.
    nonisolated func lockTask(_ task: String) throws -> FileLock {
        try lock("locks/\(task).lock", wait: false)
    }

    /// Marks the run as alive for as long as the lock is held. Taken before the run is first recorded.
    nonisolated func ownRun(_ runID: String) throws -> FileLock {
        try lock("running/\(runID).lock", wait: false)
    }

    /// Removes the marker of a run that has recorded its end.
    nonisolated func disownRun(_ runID: String) {
        let file = root.appendingPathComponent("running/\(runID).lock")
        bestEffort("tasks", "removing the marker of run \(runID)") {
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        }
    }

    /// Records as failed every run still `running` whose process died without saying how it ended.
    public func interruptAbandonedRuns(now: Date = Date()) throws {
        // No directory yet means no history.
        let files = (try? fileManager.contentsOfDirectory(at: dir("history"), includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            try locked {
                var records: [TaskRunRecord] = load(file) ?? []
                var abandoned: [String] = []
                for index in records.indices where records[index].status == .running {
                    let marker = root.appendingPathComponent("running/\(records[index].id).lock")
                    if fileManager.fileExists(atPath: marker.path), FileLock.isHeld(marker) { continue }
                    records[index].status = .failed
                    records[index].endedAt = now
                    records[index].message = "interrupted: the process running it ended"
                    abandoned.append(records[index].id)
                }
                guard !abandoned.isEmpty else { return }
                try write(records, to: file)
                abandoned.forEach(disownRun)
            }
        }
    }

    private nonisolated func lock(_ path: String, wait: Bool) throws -> FileLock {
        let file = root.appendingPathComponent(path)
        try Paths.createPrivateDirectory(file.deletingLastPathComponent())
        return try FileLock(url: file, wait: wait)
    }

    /// Runs one read-and-write of a file no other process may be in the middle of.
    private func locked<Result>(_ body: () throws -> Result) throws -> Result {
        let held = try lock("store.lock", wait: true)
        defer { withExtendedLifetime(held) {} }
        return try body()
    }

    private func forget(_ record: TaskRunRecord) {
        bestEffort("tasks", "removing the log of run \(record.id)") {
            if fileManager.fileExists(atPath: logFile(record.id).path) {
                try fileManager.removeItem(at: logFile(record.id))
            }
        }
        let artifacts = artifactDirectory(task: record.task, runID: record.id)
        bestEffort("tasks", "removing the artifacts of run \(record.id)") {
            if fileManager.fileExists(atPath: artifacts.path) { try fileManager.removeItem(at: artifacts) }
        }
    }

    // MARK: - Logs

    public func writeLog(_ text: String, runID: String) throws {
        try ensure(dir("logs"))
        try Paths.writePrivateFile(Data(text.utf8), to: logFile(runID))
    }

    public func log(runID: String) -> String? {
        guard let data = fileManager.contents(atPath: logFile(runID).path) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Triggers

    /// Leaves a request for the daemon to start `task` now.
    @discardableResult
    public func enqueueTrigger(task: String, now: Date = Date()) throws -> TaskTriggerRequest {
        let request = TaskTriggerRequest(id: UUID().uuidString.lowercased(), task: task, requestedAt: now)
        try write(request, to: dir("triggers").appendingPathComponent("\(request.id).json"))
        return request
    }

    /// Takes every pending request, oldest first. A request that cannot be read is moved aside, not retried forever.
    public func drainTriggers() -> [TaskTriggerRequest] {
        let files =
            // No directory yet means nothing is pending.
            (try? fileManager.contentsOfDirectory(at: dir("triggers"), includingPropertiesForKeys: nil)) ?? []
        var requests: [TaskTriggerRequest] = []
        for file in files where file.pathExtension == "json" {
            if let request: TaskTriggerRequest = load(file) { requests.append(request) }
            bestEffort("tasks", "removing the trigger \(file.lastPathComponent)") {
                try fileManager.removeItem(at: file)
            }
        }
        return requests.sorted { $0.requestedAt < $1.requestedAt }
    }

    // MARK: - Files

    private func ensure(_ directory: URL) throws {
        guard !fileManager.fileExists(atPath: directory.path) else { return }
        try Paths.createPrivateDirectory(directory)
    }

    private func write<Value: Encodable>(_ value: Value, to file: URL) throws {
        try ensure(file.deletingLastPathComponent())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            try Paths.writePrivateFile(try encoder.encode(value), to: file)
        } catch {
            throw TaskError.store("could not write \(file.lastPathComponent): \(error.localizedDescription)")
        }
    }

    /// nil when the file is missing; an unreadable file is quarantined (see `StateFile`) and reads as missing.
    private func load<Value: Decodable>(_ file: URL) -> Value? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        switch StateFile.load(file, component: "tasks", decode: { try decoder.decode(Value.self, from: $0) }) {
        case .loaded(let value): return value
        case .missing, .corrupt: return nil
        }
    }
}
