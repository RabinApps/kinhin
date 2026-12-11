import Foundation

/// Runs tasks on their schedules inside the daemon. One actor owns every piece of shared state (what is running,
/// what is queued, each task's next slot), so there is no lock to get wrong.
///
/// Each `tick`:
/// 1. starts the runs `kinhin task run` left as trigger files,
/// 2. gives every scheduled task a next slot (recomputed when its schedule changed in the config),
/// 3. for each slot that has come due, either runs it, or, when it is more than `missedGrace` late (the Mac slept or
///    kinhin was down), applies the task's `missed` policy,
/// 4. applies `concurrency` when a run is still going, and
/// 5. hands the tasks that are failing or missed to the alert relay.
///
/// While draining (a restart is waited for) no run starts: due slots and queued runs are held in the persisted queue,
/// which this daemon or the next one starts, and `task run` requests stay on disk.
///
/// The clock, the sleep and the executor are injected, so the policies are tested without waiting.
public actor TaskScheduler {
    public struct Settings: Sendable {
        /// The longest the loop sleeps between ticks.
        public var tickInterval: TimeInterval = 5
        /// A slot later than this when the scheduler notices it counts as missed.
        public var missedGrace: TimeInterval = 120
        /// Runs held back by `concurrency: queue`, per task. More are recorded as skipped.
        public var maxQueued = 10
        /// How often `sweep` runs, the first time on the first tick.
        public var sweepInterval: TimeInterval = 60

        public init() {}
    }

    struct Pending: Codable, Sendable, Equatable {
        var trigger: TaskRunTrigger
        var scheduledFor: Date?
    }

    private let definitions: @Sendable () throws -> [TaskDefinition]
    let store: TaskStore
    private let runner: TaskRunner
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let publishAlerts: (@Sendable ([FleetStatusAlert]) async -> Void)?
    private let settings: Settings
    private let sweep: (@Sendable () async -> Void)?
    private var lastSweep: Date?
    private var sweeping: Task<Void, Never>?

    private var known: [TaskDefinition] = []
    private var states: [String: TaskScheduleState] = [:]
    private var statesLoaded = false
    private var active: [String: [UUID: Task<Void, Never>]] = [:]
    /// Runs waiting for an earlier one or for a drain to end. Persisted: their slots have already advanced.
    private var queue: [String: [Pending]] = [:]
    private var drainHold: DrainHold?
    private var loop: Task<Void, Never>?
    private var lastDefinitionError: String?

    public init(
        definitions: @escaping @Sendable () throws -> [TaskDefinition], store: TaskStore, runner: TaskRunner,
        now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
        alerts: (@Sendable ([FleetStatusAlert]) async -> Void)? = nil, settings: Settings = Settings(),
        sweep: (@Sendable () async -> Void)? = nil
    ) {
        self.sweep = sweep
        self.definitions = definitions
        self.store = store
        self.runner = runner
        self.now = now
        self.sleep = sleep
        self.publishAlerts = alerts
        self.settings = settings
    }

    // MARK: - Lifecycle

    /// Starts the loop. Calling it again does nothing.
    public func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let wait = await self.tick()
                do {
                    try await self.sleep(wait)
                } catch {
                    return
                }
            }
        }
    }

    /// Stops the loop and cancels every running task (each is recorded as cancelled), then waits for them.
    public func stop() async {
        loop?.cancel()
        loop = nil
        let running = active.values.flatMap { $0.values }
        for task in running { task.cancel() }
        for task in running { await task.value }
    }

    // MARK: - Drain

    /// Holds back new runs, or lifts that hold. A hold with a `lease` lifts itself unless this is called again.
    func setDraining(_ value: Bool, lease: Duration? = nil) {
        drainHold = value ? DrainHold(expires: lease.map { SuspendingClock.now + $0 }) : nil
    }

    private var isDraining: Bool { drainHold?.isActive ?? false }

    /// The runs in flight, which a restart would lose.
    var runningCount: Int { active.values.reduce(0) { $0 + $1.count } }

    /// Cancels the runs in flight, which are recorded as cancelled and have their processes stopped, then waits at
    /// most `limit` for them. The next daemon's sweep clears what is left.
    func cancelRuns(waitingAtMost limit: Duration = .seconds(15)) async {
        for task in active.values.flatMap({ $0.values }) { task.cancel() }
        let deadline = ContinuousClock.now + limit
        while runningCount > 0, ContinuousClock.now < deadline {
            do {
                try await Task.sleep(for: .milliseconds(50))
            } catch {
                return
            }
        }
    }

    /// The tasks with a run in flight, for tests and diagnostics.
    public var runningTaskNames: [String] { active.filter { !$0.value.isEmpty }.keys.sorted() }

    /// Resolves when every run started so far has ended (tests).
    func waitForRuns() async {
        while true {
            let running = active.values.flatMap { $0.values }
            guard !running.isEmpty else { return }
            for task in running { await task.value }
        }
    }

    // MARK: - Tick

    /// One pass. Returns how long the loop may sleep: until the earliest next slot, at most `tickInterval`, at least 1s.
    @discardableResult
    public func tick() async -> TimeInterval {
        let current = now()
        startSweepIfDue(current)
        refreshDefinitions()
        await loadStatesIfNeeded()
        let disabled = await store.disabledTasks()
        await advancePastQueuedSlots(current)
        await startQueued(paused: disabled)

        // While draining, requests stay on disk for whoever takes over.
        for request in isDraining ? [] : await store.drainTriggers() {
            guard let task = known.first(where: { $0.name == request.task }) else {
                Log.warn("tasks", "ignoring a request to run unknown task '\(request.task)'")
                continue
            }
            await start(task, Pending(trigger: .manual, scheduledFor: nil))
        }
        var earliest: Date?
        for task in known {
            guard let schedule = task.schedule else { continue }
            var state = states[task.name] ?? TaskScheduleState()
            if state.fingerprint != task.scheduleFingerprint || state.nextRun == nil {
                state.fingerprint = task.scheduleFingerprint
                // A new or edited schedule counts from now: slots before it were never promised.
                state.nextRun = schedule.nextRun(after: current)
                states[task.name] = state
            }
            if let slot = state.nextRun, slot <= current {
                await handleDue(
                    task, schedule: schedule, slot: slot, current: current, disabled: disabled.contains(task.name))
            }
            if let slot = states[task.name]?.nextRun { earliest = min(earliest ?? slot, slot) }
        }
        await saveStates()
        await relayAlerts()
        guard let earliest else { return settings.tickInterval }
        return max(1, min(settings.tickInterval, earliest.timeIntervalSince(current)))
    }

    /// Clears up after dead processes, beside the schedule: deleting a VM must not hold a run back.
    private func startSweepIfDue(_ current: Date) {
        guard let sweep, sweeping == nil,
            lastSweep.map({ current.timeIntervalSince($0) >= settings.sweepInterval }) ?? true
        else { return }
        lastSweep = current
        sweeping = Task { [weak self] in
            await sweep()
            await self?.sweepEnded()
        }
    }

    private func sweepEnded() {
        sweeping = nil
    }

    /// Resolves when the sweep started so far has ended (tests).
    func waitForSweep() async {
        await sweeping?.value
    }

    private func handleDue(_ task: TaskDefinition, schedule: TaskSchedule, slot: Date, current: Date, disabled: Bool)
        async
    {
        let late = current.timeIntervalSince(slot)
        var advanceFrom = slot
        defer {
            states[task.name]?.nextRun = schedule.nextRun(after: advanceFrom)
        }
        if disabled {
            advanceFrom = current
            return
        }
        guard late > settings.missedGrace else {
            if let upcoming = schedule.nextRun(after: slot), upcoming <= current { advanceFrom = current }
            await start(task, Pending(trigger: .schedule, scheduledFor: slot))
            return
        }
        advanceFrom = current
        let count = schedule.slotCount(from: slot, through: current)
        switch task.missed {
        case .runOnce:
            await start(task, Pending(trigger: .catchUp, scheduledFor: slot))
        case .skip:
            let plural = count == 1 ? "run" : "runs"
            let message =
                "missed \(count) scheduled \(plural) since \(slot.formatted(.iso8601)) while kinhin was not running"
            await record(
                TaskRunRecord(
                    id: TaskRunRecord.newID(), task: task.name, trigger: .schedule,
                    scheduledFor: slot, startedAt: current, endedAt: current, status: .missed, attempts: 0,
                    message: message))
            states[task.name]?.lastStatus = .missed
            states[task.name]?.lastMessage = message
            states[task.name]?.lastRunAt = current
        }
    }

    // MARK: - Starting runs

    /// Starts a run now for `kinhin task run`-style requests made in-process (and tests). Throws for an unknown task
    /// and, under `concurrency: forbid`, while a run is going.
    @discardableResult
    public func runNow(_ name: String) async throws -> Bool {
        refreshDefinitions()
        await loadStatesIfNeeded()
        guard let task = known.first(where: { $0.name == name }) else { throw TaskError.unknownTask(name) }
        if task.concurrency == .forbid, !(active[name]?.isEmpty ?? true) { throw TaskError.alreadyRunning(name) }
        await start(task, Pending(trigger: .manual, scheduledFor: nil))
        return true
    }

    private func start(_ task: TaskDefinition, _ pending: Pending) async {
        let running = !(active[task.name]?.isEmpty ?? true)
        if running, task.concurrency == .forbid {
            await skip(task, pending, "an earlier run is still going (concurrency: forbid)")
            return
        }
        if isDraining || (running && task.concurrency == .queue) {
            // `forbid` never lines runs up: one held through a drain is enough.
            let limit = task.concurrency == .forbid ? 1 : settings.maxQueued
            guard queue[task.name, default: []].count < limit else {
                await skip(task, pending, "the queue of waiting runs is full")
                return
            }
            queue[task.name, default: []].append(pending)
            await saveQueue()
            return
        }
        spawn(task, pending)
    }

    /// A queued run has taken its slot. A daemon that stopped after saving the queue but before saving the schedule
    /// would otherwise start that slot again. Saved before `startQueued` takes the run off the queue.
    private func advancePastQueuedSlots(_ current: Date) async {
        var changed = false
        for task in known {
            guard let schedule = task.schedule else { continue }
            for pending in queue[task.name] ?? [] {
                guard let slot = pending.scheduledFor, let next = states[task.name]?.nextRun, next <= slot else {
                    continue
                }
                // A catch-up stands for every slot missed up to now.
                states[task.name]?.nextRun = schedule.nextRun(after: pending.trigger == .catchUp ? current : slot)
                changed = true
            }
        }
        if changed { await saveStates() }
    }

    /// Starts what a drain, or the daemon before this one, left waiting.
    private func startQueued(paused: Set<String>) async {
        guard !isDraining else { return }
        var changed = false
        for name in queue.keys.sorted() {
            guard var waiting = queue[name], !waiting.isEmpty else { continue }
            guard let task = known.first(where: { $0.name == name }) else {
                // An unusable task list says nothing about which tasks exist.
                if lastDefinitionError == nil {
                    Log.warn("tasks", "dropping the queued runs of '\(name)', which is no longer configured")
                    queue[name] = nil
                    changed = true
                }
                continue
            }
            // A task paused while its run was held does not start it; a run asked for by hand still goes.
            if paused.contains(name) {
                let byHand = waiting.filter { $0.trigger == .manual }
                if byHand.count < waiting.count {
                    waiting = byHand
                    queue[name] = byHand
                    changed = true
                }
                if waiting.isEmpty { continue }
            }
            if task.concurrency == .allow {
                queue[name] = nil
                for pending in waiting { spawn(task, pending) }
            } else if active[name]?.isEmpty ?? true {
                let pending = waiting.removeFirst()
                queue[name] = waiting
                spawn(task, pending)
            } else {
                continue
            }
            changed = true
        }
        if changed { await saveQueue() }
    }

    private func spawn(_ task: TaskDefinition, _ pending: Pending) {
        let token = UUID()
        let runner = self.runner
        active[task.name, default: [:]][token] = Task { [weak self] in
            let record = await runner.run(task, trigger: pending.trigger, scheduledFor: pending.scheduledFor)
            await self?.finished(task, token: token, record: record)
        }
    }

    private func finished(_ task: TaskDefinition, token: UUID, record: TaskRunRecord) async {
        // Read before the run stops counting as active: a start during this await must still see it.
        let paused = await store.disabledTasks().contains(task.name)
        active[task.name]?[token] = nil
        // Pausing drops the scheduled runs that were waiting; a run asked for by hand still goes.
        if paused {
            queue[task.name]?.removeAll { $0.trigger != .manual }
            await saveQueue()
        }
        // A run another process's run kept out says nothing about the task's health.
        guard record.status != .skipped else { return }
        var state = states[task.name] ?? TaskScheduleState()
        state.lastRunID = record.id
        state.lastStatus = record.status
        state.lastRunAt = record.endedAt ?? now()
        state.lastMessage = record.message
        if record.status == .succeeded { state.lastSuccessAt = state.lastRunAt }
        states[task.name] = state
        // A cancelled run is the daemon stopping: do not start the queue behind it.
        if record.status != .cancelled, !isDraining, var waiting = queue[task.name], !waiting.isEmpty,
            let current = known.first(where: { $0.name == task.name })
        {
            let pending = waiting.removeFirst()
            queue[task.name] = waiting
            spawn(current, pending)
            await saveQueue()
        }
        await saveStates()
        await relayAlerts()
    }

    private func skip(_ task: TaskDefinition, _ pending: Pending, _ why: String) async {
        let current = now()
        await record(
            TaskRunRecord(
                id: TaskRunRecord.newID(), task: task.name, trigger: pending.trigger,
                scheduledFor: pending.scheduledFor, startedAt: current, endedAt: current, status: .skipped,
                attempts: 0, message: "skipped: \(why)"))
    }

    private func record(_ record: TaskRunRecord) async {
        let store = self.store
        await bestEffortAsync("tasks", "recording a \(record.status.rawValue) run of \(record.task)") {
            try await store.upsert(record)
        }
    }

    // MARK: - State

    private func refreshDefinitions() {
        do {
            known = try definitions()
            lastDefinitionError = nil
        } catch {
            // Keep running what was last valid, and say why once instead of every tick.
            let message = error.localizedDescription
            if message != lastDefinitionError {
                Log.warn("tasks", "the task list is unusable, keeping the last good one: \(message)")
            }
            lastDefinitionError = message
        }
    }

    private func loadStatesIfNeeded() async {
        guard !statesLoaded else { return }
        let savedStates = await store.scheduleStates()
        let savedQueue = await store.queuedRuns()
        // Another caller may have loaded, and changed, them during those reads.
        guard !statesLoaded else { return }
        states = savedStates
        queue = savedQueue
        statesLoaded = true
    }

    private func saveQueue() async {
        let snapshot = queue.filter { !$0.value.isEmpty }
        let store = self.store
        await bestEffortAsync("tasks", "saving the queued runs") { try await store.saveQueuedRuns(snapshot) }
    }

    private func saveStates() async {
        let snapshot = states
        let store = self.store
        await bestEffortAsync("tasks", "saving the schedule state") { try await store.saveScheduleStates(snapshot) }
    }

    /// The problems to alert on: each enabled, notifying task whose latest outcome is a failure or a miss. The set
    /// shrinks when the task next succeeds, which is what lets the dispatcher send its "resolved".
    func currentAlerts(disabled: Set<String>) -> [FleetStatusAlert] {
        known.compactMap { task in
            guard task.notify, !disabled.contains(task.name), let state = states[task.name],
                let status = state.lastStatus, status.isFailure
            else { return nil }
            let detail = state.lastMessage ?? status.rawValue
            return FleetStatusAlert(source: "task:\(task.name)", message: "task \(task.name): \(detail)")
        }
    }

    private func relayAlerts() async {
        guard let publishAlerts else { return }
        await publishAlerts(currentAlerts(disabled: await store.disabledTasks()))
    }
}
