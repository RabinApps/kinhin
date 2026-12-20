import Foundation

/// Where a shim's output goes, byte for byte.
protocol OutsideRunnerOutput: Sendable {
    /// Returns once the bytes are handed over, so a command cannot outrun the reader.
    func write(_ data: Data, to stream: OutsideRunnerFrame.Stream)
}

/// Runs one command and passes on what it prints as it comes. `Shell` keeps all of a command's output and decodes it
/// as text; a build prints for hours, and not always text. The result carries the status alone.
struct OutsideRunnerRelayShell: ShellRunning {
    let output: any OutsideRunnerOutput

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        try await run(argv, input: Data(), cwd: cwd, timeout: timeout)
    }

    func run(_ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        guard let program = argv.first else { throw ShellError.launchFailed("empty argv") }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = Array(argv.dropFirst())
        if let cwd { process.currentDirectoryURL = cwd }
        let (stdin, stdout, stderr) = (Pipe(), Pipe(), Pipe())
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        let (exited, outEnded, errEnded) = (OneShotSignal(), OneShotSignal(), OneShotSignal())
        process.terminationHandler = { _ in exited.fire() }
        do {
            try process.runWithClearSignalMask()
        } catch {
            throw ShellError.launchFailed("\(program): \(error.localizedDescription)")
        }
        let out = readPipe(stdout.fileHandleForReading, onChunk: { output.write($0, to: .stdout) }) { outEnded.fire() }
        let err = readPipe(stderr.fileHandleForReading, onChunk: { output.write($0, to: .stderr) }) { errEnded.fire() }
        let writer = stdin.fileHandleForWriting
        Task.detached {
            // A command that ended early has closed the pipe, for the write and the close alike.
            try? writer.write(contentsOf: input)
            try? writer.close()  // as above
        }
        let expiry = Task.detached {
            try await Task.sleep(for: .seconds(timeout))
            Self.end(process)
        }
        await withTaskCancellationHandler {
            await exited.wait()
            let giveUp = Task.detached {
                try await Task.sleep(for: .seconds(5))
                out.abandon()
                err.abandon()
            }
            await outEnded.wait()
            await errEnded.wait()
            giveUp.cancel()
        } onCancel: {
            Self.end(process)
        }
        expiry.cancel()
        try Task.checkCancellation()
        return ShellResult(exitCode: process.terminationStatus, stdout: "", stderr: "")
    }

    private static func end(_ process: Process) {
        guard process.isRunning else { return }
        process.terminate()
        Task.detached {
            try? await Task.sleep(for: .seconds(5))  // never cancelled
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }
}
