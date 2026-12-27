import Foundation
import Synchronization

/// Writes down what the engine decides, one JSON object per line, so that another engine can be given the same input
/// and must come to the same answer (`docs/plans/rust-flutter/rust-core.md`, "Traces and shadow mode").
///
/// Off unless `KINHIN_TRACE_DIR` names a directory. It only watches: no decision waits for it or depends on it, and a
/// recorder that cannot write logs that once and stops. A trace names accounts, repositories, jobs and labels, so it
/// stays on this machine, readable by its owner alone. It holds no token and no config.
final class DecisionRecorder: Sendable {
    static let environmentKey = "KINHIN_TRACE_DIR"
    /// The version of the format. A reader refuses one it does not know.
    static let version = 1
    /// A trace stops growing here. A fleet left recording must not fill the disk.
    static let maxBytes = 256 * 1024 * 1024

    private struct Output {
        /// Nil once writing failed or the file is full.
        var file: FileHandle?
        var room: Int
    }

    let url: URL
    private let output: Mutex<Output>

    /// Starts a new file in `directory`, which is created for its owner alone when it is missing. One that exists keeps
    /// its permissions: it may be any folder of the user's.
    init(directory: URL, maxBytes: Int = DecisionRecorder.maxBytes) throws {
        if !FileManager.default.fileExists(atPath: directory.path) {
            try Paths.createPrivateDirectory(directory)
        }
        try Paths.requireTrustedOwner(of: directory)
        url = directory.appendingPathComponent("decisions-\(UUID().uuidString).jsonl")
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_APPEND | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        output = Mutex(Output(file: FileHandle(fileDescriptor: fd, closeOnDealloc: true), room: maxBytes))
    }

    /// The recorder `environment` asks for; nil when it asks for none, or for one that cannot be started.
    static func from(environment: [String: String]) -> DecisionRecorder? {
        guard let path = environment[environmentKey], !path.isEmpty else { return nil }
        do {
            let recorder = try DecisionRecorder(directory: URL(fileURLWithPath: path, isDirectory: true))
            Log.info("decisions", "recording this engine's decisions in \(recorder.url.path)")
            return recorder
        } catch {
            Log.warn("decisions", "not recording decisions: \(error.localizedDescription)")
            return nil
        }
    }

    private struct Line<Body: Encodable>: Encodable {
        let v = DecisionRecorder.version
        let kind: String
        let body: Body
    }

    /// Adds one line. Dates are seconds since 2001 with their fractions, as in the engine's own state files.
    func write(_ kind: String, _ body: some Encodable) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let line = try encoder.encode(Line(kind: kind, body: body)) + Data("\n".utf8)
            let isFull = try output.withLock { output -> Bool in
                guard let file = output.file else { return false }
                guard line.count <= output.room else {
                    output.file = nil
                    return true
                }
                output.room -= line.count
                try file.write(contentsOf: line)
                return false
            }
            if isFull { Log.warn("decisions", "the trace is full; not recording any more") }
        } catch {
            output.withLock { $0.file = nil }
            Log.warn("decisions", "stopped recording decisions: \(error.localizedDescription)")
        }
    }
}

// MARK: - What is recorded

extension DecisionRecorder {
    /// The queue as each forge gave it, and where each waiting job is to run.
    func queue(_ accounts: [QueueTrace.Account], pins: [String], placed: [QueueTrace.Place]) {
        write(
            "queue",
            QueueTrace(accounts: accounts, pins: pins.isEmpty ? nil : pins, placed: placed))
    }

    /// What the pass starts and deletes, with everything that was decided from.
    func plan(_ input: ScalePlan.Input, _ plan: ScalePlan) {
        write("plan", PlanTrace(input: .init(input), plan: .init(plan)))
    }

    /// Which of the planned instances the disk holds.
    func disk(
        _ slots: [ScalePlan.Slot], freeGB: Int, reserveGB: Int, instanceGB: (ScalePlan.Slot) -> Int,
        admitted: [ScalePlan.Slot], blocked: (runtime: RuntimeID, availableGB: Int, neededGB: Int)?
    ) {
        write(
            "disk",
            DiskTrace(
                freeGB: freeGB, reserveGB: reserveGB,
                slots: slots.map { .init(slot: .init($0), instanceGB: instanceGB($0)) },
                admitted: admitted.map(SlotTrace.init),
                blocked: blocked.map {
                    .init(runtime: $0.runtime.rawValue, availableGB: $0.availableGB, neededGB: $0.neededGB)
                }))
    }

    /// An instance that starts, with the isolation and the runners it is built with, and the labels they register.
    func start(_ record: VMRecord, idle: Bool, labels: [String]?) {
        write("start", StartTrace(record, idle: idle, labels: labels))
    }

    /// The planned instances in `planned` that are not in `kept`, and why they do not start.
    func skip(_ planned: [ScalePlan.Slot], keeping kept: [ScalePlan.Slot], because reason: SkipTrace.Reason) {
        var left = kept
        for slot in planned {
            if let index = left.firstIndex(of: slot) {
                left.remove(at: index)
            } else {
                write("skip", SkipTrace(slot: .init(slot), reason: reason, detail: nil))
            }
        }
    }

    /// A planned instance that `strict` or the account's scope refuses.
    func refuse(_ slot: ScalePlan.Slot, detail: String) {
        write("skip", SkipTrace(slot: .init(slot), reason: .refused, detail: detail))
    }

    /// An instance that is deleted because it was built with less isolation than its account now needs.
    func retire(_ record: VMRecord) {
        write("retire", RetireTrace(record: PlanTrace.scrubbed(record)))
    }

    /// How long the loop waits for its next pass.
    func cadence(
        base: Int, idle: Bool, paused: Bool, budget: ForgeRateLimit?, now: Date,
        next: (seconds: Int, slowdown: PollCadence.Slowdown?)
    ) {
        write(
            "cadence",
            CadenceTrace(
                base: base, idle: idle, paused: paused,
                budget: budget.map { .init(remaining: $0.remaining, limit: $0.limit, resetAt: $0.resetAt) }, now: now,
                seconds: next.seconds, slowdown: next.slowdown?.rawValue))
    }

    /// How long `runtime` starts nothing after this many failures in a row (0: it goes on).
    func backoff(_ runtime: RuntimeID, failures: Int, holdSeconds: TimeInterval) {
        write("backoff", BackoffTrace(runtime: runtime.rawValue, failures: failures, holdSeconds: holdSeconds))
    }
}
