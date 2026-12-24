import Foundation
import Synchronization

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Atlassian's runner as a child of the helper, in its sandbox: `sandbox-exec` on a Mac, bubblewrap on Linux.
final class OutsideRunnerJava: Sendable {
    let ended = OneShotSignal()
    private let exited = OneShotSignal()
    /// The launcher's: `sandbox-exec`, which becomes Java, or bubblewrap.
    let pid: pid_t
    private let exitStatus = Locked<Int32>(0)

    var status: Int32 { exitStatus.withLock { $0 } }

    private init(_ process: Process, log: sending RotatingLogFile) throws {
        let pipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        let (exitStatus, ended, exited) = (exitStatus, ended, exited)
        process.terminationHandler = { finished in
            exitStatus.withLock { $0 = finished.terminationStatus }
            ended.fire()
            exited.fire()
        }
        try process.runWithClearSignalMask()
        pid = process.processIdentifier
        let sink = LogSink(log)
        readPipe(pipe.fileHandleForReading, onChunk: { sink.append($0) }) { sink.finish() }
    }

    static func start(_ program: OutsideRunnerProgram, log: URL) throws -> OutsideRunnerJava {
        let fifo = program.layout.secretArguments
        unlink(fifo.path)
        guard mkfifo(fifo.path, 0o600) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try program.launcher)
        process.arguments = try program.arguments
        process.environment = program.environment
        process.currentDirectoryURL = program.layout.home
        let java = try OutsideRunnerJava(
            process, log: RotatingLogFile(url: log, maxBytes: OutsideRunnerHelper.runnerLogBytes, keep: 1))
        java.feed(Data(program.secretArgument.utf8), to: fifo)
        return java
    }

    /// Hands the secret over once Java has the FIFO open for reading, and takes the FIFO away.
    private func feed(_ secret: Data, to fifo: URL) {
        let exited = Locked(false)
        let ended = self.ended
        let pid = self.pid
        Thread.detachNewThread {
            defer { unlink(fifo.path) }
            for _ in 0..<3000 where !exited.withLock({ $0 }) {
                // ENXIO until there is a reader.
                let fd = systemOpen(fifo.path, O_WRONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
                if fd >= 0 {
                    _ = OutsideRunnerFrame.writeAll(secret, to: fd)
                    _ = systemClose(fd)
                    return
                }
                if kill(pid, 0) != 0 { return }
                usleep(10_000)
            }
            Log.warn("outside-runner", "Java did not ask for its arguments")
            ended.fire()
        }
    }

    /// TERM, so the runner can tell Bitbucket; KILL after that. On a Mac the runner and its scripts are one process
    /// group. On Linux the TERM goes to `sandbox`, the first process of bubblewrap's sandbox, which is Java: bubblewrap
    /// passes no signal on. When bubblewrap ends, its sandbox ends with it (`--die-with-parent`).
    func end(sandbox: pid_t? = nil) async {
        let reaped = exited
        kill(sandbox ?? -pid, SIGTERM)
        let impatient = Task.detached { [pid] in
            try await Task.sleep(for: .seconds(5))
            kill(-pid, SIGKILL)
            // Not reaped yet, so the number is still bubblewrap's.
            if sandbox != nil { kill(pid, SIGKILL) }
        }
        await reaped.wait()
        impatient.cancel()
        kill(-pid, SIGKILL)
    }
}

/// Masks what it is given and keeps the newest part of it on disk.
private final class LogSink: Sendable {
    private struct State {
        var redactor = LogRedactor.ChunkedOutput()
        let log: RotatingLogFile

        func write(_ text: String) {
            guard !text.isEmpty else { return }
            // A full disk loses log lines, not the runner.
            try? log.append(Data(text.utf8))
        }
    }
    private let state: Mutex<State>
    private let decoder = UTF8ChunkDecoder()

    init(_ log: sending RotatingLogFile) { state = Mutex(State(log: log)) }

    func append(_ chunk: Data) {
        guard let text = decoder.decode(chunk) else { return }
        state.withLock { $0.write($0.redactor.append(text)) }
    }

    func finish() {
        let rest = decoder.flush() ?? ""
        state.withLock { $0.write($0.redactor.append(rest) + $0.redactor.finish()) }
    }
}
