import Foundation
import Synchronization

/// A completed subprocess run.
public struct ShellResult: Sendable {
    let exitCode: Int32
    public let stdout: String
    public let stderr: String
    /// Whether `Shell` stopped the command at its time limit. The exit code alone (124) cannot tell: a script's own
    /// `timeout` ends with the same one.
    let timedOut: Bool

    public var succeeded: Bool { exitCode == 0 }

    /// The part of stderr worth showing in an error: the tail (a failing script
    /// ends with its real error), minus apt/debconf chatter that is printed as
    /// a warning on every run of a minimal image and says nothing about the failure. Masked before it is cut.
    public var failureExcerpt: String {
        let noise = ["debconf:", "dpkg-preconfigure", "apt-utils", "Selecting previously", "Preparing to unpack"]
        let lines = LogRedactor.maskedEnd(stderr).split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in !line.isEmpty && !noise.contains { line.contains($0) } }
        guard !lines.isEmpty else { return stderr.isEmpty ? "no error output (exit \(exitCode))" : "exit \(exitCode)" }
        return String(lines.suffix(8).joined(separator: "\n").suffix(700))
    }

    /// Non-empty, whitespace-trimmed lines of stdout (ids, names, references).
    var outputLines: [String] {
        stdout
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    public init(exitCode: Int32, stdout: String, stderr: String, timedOut: Bool = false) {
        self.timedOut = timedOut
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

enum ShellError: LocalizedError {
    case launchFailed(String)
    /// The child wrote more than `Shell.outputLimit` allows. It was stopped and its output dropped.
    case outputLimitExceeded(Int)

    var errorDescription: String? {
        switch self {
        case .launchFailed(let why): return "Failed to launch process: \(why)"
        case .outputLimitExceeded(let limit): return "The process wrote more than \(limit) bytes and was stopped"
        }
    }
}

/// Runs subprocesses. Injectable so tests can script fake tool output.
/// Implementations must honour task cancellation: terminate the still-running
/// child and throw `CancellationError`, so a caller cancelled mid-command does
/// not sit out the command's own timeout.
public protocol ShellRunning: Sendable {
    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult

    /// Like `run`, with `input` written to the child's stdin (then closed).
    /// For scripts that carry secrets: unlike an argv element, stdin is not
    /// listed by `ps`. The default refuses, so a conformer that cannot feed
    /// stdin fails loudly instead of silently dropping the script.
    func run(_ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval) async throws -> ShellResult

    /// Like the `input` variant, handing each piece of stdout to `onStdout` as the child
    /// writes it (a long-running tail), not only in the final result. The default runs to
    /// completion and delivers all of stdout at once, so a conformer without incremental
    /// reads (a fake) still works; the pieces always concatenate to `ShellResult.stdout`.
    func run(
        _ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval,
        onStdout: @escaping @Sendable (String) -> Void
    ) async throws -> ShellResult
}

public extension ShellRunning {
    func run(_ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        throw ShellError.launchFailed("this shell runner cannot feed stdin")
    }

    func run(
        _ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval,
        onStdout: @escaping @Sendable (String) -> Void
    ) async throws -> ShellResult {
        let result = try await run(argv, input: input, cwd: cwd, timeout: timeout)
        if !result.stdout.isEmpty { onStdout(result.stdout) }
        return result
    }

    func run(_ argv: [String]) async throws -> ShellResult {
        try await run(argv, cwd: nil, timeout: 120)
    }
}

/// Real shell runner using Foundation's Process.
///
/// Honours task cancellation: cancelling the surrounding task terminates a
/// still-running child (SIGTERM) and the call throws `CancellationError` once
/// the child is reaped — nothing is left running and the pipes are still
/// drained. A command that finished before cancellation landed returns its
/// normal result. The per-call timeout watchdog (exit 124) is unchanged.
public struct Shell: ShellRunning {
    /// The most bytes (stdout and stderr together) a child run by the current task may write. Set it around a call
    /// whose output is not trusted: all of it is held in memory.
    @TaskLocal static var outputLimit: Int?

    /// When set, a result holds only this much of the end of stdout and of stderr. For a long-running child whose
    /// stdout is read as it is written, so that nothing needs all of it afterwards.
    @TaskLocal static var retainedOutputBytes: Int?

    /// Seconds a child gets to honour SIGTERM before it is killed outright.
    let killGracePeriod: TimeInterval
    /// Stop the child's whole process group, not only the child: for commands that start processes of their own
    /// (a task's script), which would otherwise live on and hold the output pipes open.
    let killsProcessGroup: Bool
    /// Seconds the pipes get to reach end-of-file after the child has exited, before they are given up on.
    let drainPeriod: TimeInterval

    public init() {
        self.init(killGracePeriod: 5)
    }

    init(killGracePeriod: TimeInterval, killsProcessGroup: Bool = false, drainPeriod: TimeInterval = 5) {
        self.killGracePeriod = killGracePeriod
        self.killsProcessGroup = killsProcessGroup
        self.drainPeriod = drainPeriod
    }

    /// The shell tasks run on this Mac with.
    public static let processGroup = Shell(killGracePeriod: 5, killsProcessGroup: true)

    public func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        try await execute(argv, input: nil, cwd: cwd, timeout: timeout)
    }

    public func run(_ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        try await execute(argv, input: input, cwd: cwd, timeout: timeout)
    }

    public func run(
        _ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval,
        onStdout: @escaping @Sendable (String) -> Void
    ) async throws -> ShellResult {
        try await execute(argv, input: input, cwd: cwd, timeout: timeout, onStdout: onStdout)
    }

    /// A child that exits without reading its stdin must not kill us with
    /// SIGPIPE when we write the input; ignored once, process-wide.
    private static let ignoreSIGPIPE: Void = {
        signal(SIGPIPE, SIG_IGN)
    }()

    private func execute(
        _ argv: [String], input: Data?, cwd: URL?, timeout: TimeInterval,
        onStdout: (@Sendable (String) -> Void)? = nil
    ) async throws -> ShellResult {
        guard let first = argv.first else {
            throw ShellError.launchFailed("empty argv")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: first)
        process.arguments = Array(argv.dropFirst())
        if let cwd {
            process.currentDirectoryURL = cwd
        }

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        // Detach stdin unless there is input to deliver: subprocesses must
        // never wait on us.
        let inPipe = input == nil ? nil : Pipe()
        process.standardInput = inPipe ?? FileHandle.nullDevice
        if input != nil { _ = Self.ignoreSIGPIPE }

        // Accumulate concurrently so large outputs cannot deadlock the pipes. Each reader signals at end-of-file, and the result
        // is read only after both have. Without that, a reader still holding its last chunk could run after the
        // snapshot, losing the output.
        let outData = DataAccumulator(tailBytes: Self.retainedOutputBytes)
        let errData = DataAccumulator(tailBytes: Self.retainedOutputBytes)
        let outDecoder = UTF8ChunkDecoder()
        let outEOF = OneShotSignal()
        let errEOF = OneShotSignal()
        let limit = Self.outputLimit
        let received = Mutex(0)
        let overLimit: @Sendable (Int) -> Bool = { count in
            guard let limit else { return false }
            let over = received.withLock { total -> Bool in
                total += count
                return total > limit
            }
            if over { terminate(process) }
            return over
        }
        let outReader = readPipe(outPipe.fileHandleForReading) { chunk in
            guard !overLimit(chunk.count) else { return }
            outData.append(chunk)
            if let onStdout, let text = outDecoder.decode(chunk) { onStdout(text) }
        } onEnd: {
            // Bytes held back for a character that never completed still belong to the stream.
            if let onStdout, let rest = outDecoder.flush() { onStdout(rest) }
            outEOF.fire()
        }
        let errReader = readPipe(errPipe.fileHandleForReading) { chunk in
            guard !overLimit(chunk.count) else { return }
            errData.append(chunk)
        } onEnd: {
            errEOF.fire()
        }

        // Awaiting exit through the termination handler (instead of a blocking
        // `waitUntilExit`) keeps a long-running child from pinning a thread of
        // the cooperative pool for its whole lifetime.
        let exit = OneShotSignal()
        process.terminationHandler = { _ in exit.fire() }
        do {
            try process.runWithClearSignalMask()
        } catch {
            throw ShellError.launchFailed("\(first): \(error.localizedDescription)")
        }
        // The status, where Linux saw the exit before Foundation did; `terminationStatus` cannot be read until then.
        let seenStatus = Mutex<Int32?>(nil)
        #if !canImport(Darwin)
            let exitWatch = watchExit(of: process.processIdentifier) { status in
                seenStatus.withLock { $0 = status }
                exit.fire()
            }
            defer { exitWatch.cancel() }
        #endif
        if let input, let inPipe {
            // Off the caller's task: a script larger than the pipe buffer
            // blocks until the child reads, and must not stall the wait below.
            let writer = inPipe.fileHandleForWriting
            Task.detached {
                // EPIPE just means the child stopped reading (it exited early).
                try? writer.write(contentsOf: input)
                // Closing a pipe the child already closed fails the same harmless way.
                try? writer.close()
            }
        }

        // Timeout watchdog: a detached task sleeps out the timeout, then
        // terminates a still-running process. A late firing after `run`
        // returned holds a dead Process; the flag read is guarded either way.
        let didTimeOut = Mutex(false)
        let watchdog = Task.detached {
            do {
                try await Task.sleep(for: .seconds(timeout))
            } catch {
                return  // cancelled: the process already exited
            }
            let shouldTerminate = didTimeOut.withLock { flag -> Bool in
                guard !flag else { return false }
                flag = true
                return true
            }
            if shouldTerminate {
                terminate(process)
            }
        }
        defer { watchdog.cancel() }

        // Cancellation: Foundation's Process ignores cooperative cancellation,
        // so without this a cancelled caller would wait out the child's own
        // timeout (up to the 600s registration script). Terminating the child
        // unblocks the wait immediately; we still reap it and drain the pipes
        // before throwing, so nothing leaks. The wait for the child is never
        // aborted — only the child's death ends it.
        //
        // Both pipes normally reach end-of-file as the child exits. A grandchild that keeps one open gets
        // `drainPeriod`; with `killsProcessGroup`, cancellation reaches it at once. A process that left the group
        // cannot be reached, so the readers are then abandoned rather than waited for.
        let wasCancelled = Mutex(false)
        await withTaskCancellationHandler {
            await exit.wait()
            // Detached: a cancelled caller must not cut the drain short, and lose output.
            let giveUp = Task.detached {
                do {
                    try await Task.sleep(for: .seconds(drainPeriod))
                } catch {
                    return  // cancelled: both pipes ended
                }
                if killsProcessGroup { terminate(process) }
                outReader.abandon()
                errReader.abandon()
            }
            await outEOF.wait()
            await errEOF.wait()
            giveUp.cancel()
        } onCancel: {
            wasCancelled.withLock { $0 = true }
            terminate(process)
        }

        // A command that finished before cancellation landed keeps its normal
        // result; one cut short by it surfaces as CancellationError, which the
        // engine's lifecycle treats as "exit without touching the store".
        if wasCancelled.withLock({ $0 }) {
            throw CancellationError()
        }
        if let limit, received.withLock({ $0 }) > limit {
            throw ShellError.outputLimitExceeded(limit)
        }

        let code = seenStatus.withLock { $0 } ?? process.terminationStatus
        let timedOut = didTimeOut.withLock { $0 }
        let actual = timedOut ? Int32(124) : code  // 124 = timeout convention
        return ShellResult(
            exitCode: actual,
            stdout: outData.text,
            stderr: errData.text,
            timedOut: timedOut
        )
    }

    /// SIGTERM a still-running child, then SIGKILL it if it ignores that: a
    /// child that traps SIGTERM would otherwise hang the caller forever.
    private func terminate(_ process: Process) {
        let pid = process.processIdentifier
        // Foundation starts the child as the leader of its own group, which outlives it while it has members.
        let group = killsProcessGroup && pid > 0 && kill(-pid, SIGTERM) == 0
        guard group || process.isRunning else { return }
        if process.isRunning { process.terminate() }
        let grace = killGracePeriod
        Task.detached {
            // This detached task is never cancelled; an early wake only sends SIGKILL sooner.
            try? await Task.sleep(for: .seconds(grace))
            if group { kill(-pid, SIGKILL) }
            if process.isRunning { kill(pid, SIGKILL) }
        }
    }
}

/// Decodes a pipe's chunks as UTF-8 without splitting a multi-byte character that straddles two reads:
/// an incomplete trailing sequence is held back until the next chunk completes it.
final class UTF8ChunkDecoder: Sendable {
    private let held = Mutex(Data())

    /// The held-back bytes, decoded as they are (an unfinished character becomes U+FFFD); nil when none are held.
    func flush() -> String? {
        held.withLock { held in
            guard !held.isEmpty else { return nil }
            defer { held = Data() }
            return String(decoding: held, as: UTF8.self)
        }
    }

    /// The text of `chunk` (plus any held-back bytes) up to the last complete character; nil when nothing is
    /// complete yet.
    func decode(_ chunk: Data) -> String? {
        held.withLock { held in
            held.append(chunk)
            // A UTF-8 character is at most 4 bytes: look back over at most the last 3 for a lead byte whose
            // sequence is not finished.
            var cut = held.count
            var back = 0
            while back < min(3, held.count) {
                let byte = held[held.count - 1 - back]
                back += 1
                if byte & 0b1100_0000 == 0b1000_0000 { continue }  // continuation byte: keep looking for its lead
                let need = byte >= 0b1111_0000 ? 4 : byte >= 0b1110_0000 ? 3 : byte >= 0b1100_0000 ? 2 : 1
                if need > back { cut = held.count - back }
                break
            }
            guard cut > 0 else { return nil }
            let text = String(decoding: held.prefix(cut), as: UTF8.self)
            held = Data(held.suffix(from: held.startIndex + cut))
            return text
        }
    }
}

/// A one-shot signal: `fire` once, and any `wait` (before or after) returns. Used for process exit and pipe EOF.
final class OneShotSignal: Sendable {
    private enum State {
        case pending
        case waiting(CheckedContinuation<Void, Never>)
        case fired
    }
    private let state = Mutex(State.pending)

    func fire() {
        let waiter = state.withLock { state -> CheckedContinuation<Void, Never>? in
            defer { state = .fired }
            if case .waiting(let continuation) = state { return continuation }
            return nil
        }
        waiter?.resume()
    }

    func wait() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let alreadyFired = state.withLock { state -> Bool in
                if case .fired = state { return true }
                state = .waiting(continuation)
                return false
            }
            if alreadyFired { continuation.resume() }
        }
    }
}
