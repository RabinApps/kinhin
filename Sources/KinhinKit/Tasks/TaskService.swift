import Foundation
import Synchronization

/// Builds the production task scheduler the daemon starts, and answers the CLI's questions from the same files.
public enum TaskService {
    /// The scheduler for this Mac: tasks and alert settings come from the config file, re-read whenever the file
    /// changes, so `kinhin task add` and a hand edit take effect without restarting the daemon.
    public static func makeScheduler(
        configURL: URL = Paths.config, store: TaskStore = TaskStore(),
        executor: any TaskExecutor = DefaultTaskExecutor()
    ) -> TaskScheduler {
        let defaultExecutor = executor as? DefaultTaskExecutor
        let source = ConfigSource(url: configURL)
        let relay = TaskAlertRelay(alerts: { source.current()?.alerts ?? .default })
        let runner = TaskRunner(executor: executor, store: store)
        return TaskScheduler(
            definitions: { try source.load().tasks }, store: store, runner: runner,
            alerts: { await relay.observe($0) },
            sweep: {
                await bestEffortAsync("tasks", "marking interrupted runs") { try await store.interruptAbandonedRuns() }
                await defaultExecutor?.sweepLeftovers()
            })
    }

    /// Caches the parsed config by the file's modification time.
    final class ConfigSource: Sendable {
        private struct Cache {
            var modified: Date?
            var config: KinhinConfig?
        }

        private let url: URL
        private let cache = Mutex(Cache())

        init(url: URL) { self.url = url }

        func load() throws -> KinhinConfig {
            // No file: nil here, and the parse below rejects it.
            let modified = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
            if let hit = cache.withLock({ $0.modified == modified ? $0.config : nil }) { return hit }
            let config = try ConfigLoader.load(from: url)
            cache.withLock { $0 = Cache(modified: modified, config: config) }
            return config
        }

        /// The config when it loads, else the last good one.
        func current() -> KinhinConfig? {
            do {
                return try load()
            } catch {
                return cache.withLock { $0.config }
            }
        }
    }
}

// MARK: - What `kinhin task list` shows

/// One row of `task list`: the task's definition joined with what the scheduler remembers.
public struct TaskOverview: Codable, Sendable, Equatable {
    public var name: String
    public var run: String
    public var schedule: String?
    public var isolation: TaskIsolation
    /// `TaskDefinition.runsIn`.
    public var runsIn: String
    public var enabled: Bool
    public var nextRun: Date?
    public var lastStatus: TaskRunStatus?
    public var lastRunAt: Date?
    public var lastRunID: String?

    public static func load(_ tasks: [TaskDefinition], store: TaskStore) async -> [TaskOverview] {
        let states = await store.scheduleStates()
        let disabled = await store.disabledTasks()
        return tasks.map { task in
            let state = states[task.name]
            let enabled = !disabled.contains(task.name)
            return TaskOverview(
                name: task.name, run: task.run, schedule: task.schedule?.summary, isolation: task.isolation,
                runsIn: task.runsIn, enabled: enabled, nextRun: enabled && task.schedule != nil ? state?.nextRun : nil,
                lastStatus: state?.lastStatus, lastRunAt: state?.lastRunAt, lastRunID: state?.lastRunID)
        }
    }
}
