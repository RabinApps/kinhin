import Foundation

@testable import KinhinKit

/// A scripted `TaskExecutor` for the scheduler and runner tests. Each started attempt takes the next `Script` (the
/// last one repeats), so a test can say "fail twice, then succeed". Its behavior is pinned to the real
/// `HostTaskExecutor` by `FakeTaskExecutorContractTests`.
final class FakeTaskExecutor: TaskExecutor, Sendable {
    struct Script: Sendable {
        var exitCode: Int32 = 0
        var output: [String] = []
        /// Files the "instance" holds, by relative path, for `collectArtifacts`.
        var files: [String: String] = [:]
        /// The attempt does not end until `release()` (or `cancel()`).
        var holds = false
        var startError: (any Error)?
    }

    private struct State {
        var scripts: [Script]
        var requests: [TaskExecutionRequest] = []
        var gates: [String: AsyncStream<Bool>.Continuation] = [:]
        var destroyed: [String] = []
    }

    private let state: Locked<State>

    init(_ scripts: Script...) {
        state = Locked(State(scripts: scripts.isEmpty ? [Script()] : scripts))
    }

    var requests: [TaskExecutionRequest] { state.withLock { $0.requests } }
    var destroyedRunIDs: [String] { state.withLock { $0.destroyed } }

    /// Lets every held attempt finish with its scripted exit code.
    func release() {
        let gates = state.withLock { Array($0.gates.values) }
        for gate in gates { gate.yield(true) }
    }

    func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        let (script, gate, gateContinuation) = try state.withLock {
            state -> (Script, AsyncStream<Bool>, AsyncStream<Bool>.Continuation) in
            let index = min(state.requests.count, state.scripts.count - 1)
            let script = state.scripts[index]
            state.requests.append(request)
            if let error = script.startError { throw error }
            let (stream, continuation) = AsyncStream<Bool>.makeStream()
            state.gates["\(request.runID)#\(request.attempt)"] = continuation
            return (script, stream, continuation)
        }
        return FakeTaskExecution(
            script: script, gate: gate, gateContinuation: gateContinuation,
            onDestroy: { [state] in state.withLock { $0.destroyed.append(request.runID) } })
    }
}

final class FakeTaskExecution: TaskExecution, Sendable {
    let output: AsyncStream<String>
    private let continuation: AsyncStream<String>.Continuation
    private let script: FakeTaskExecutor.Script
    private let gate: AsyncStream<Bool>
    private let gateContinuation: AsyncStream<Bool>.Continuation
    private let onDestroy: @Sendable () -> Void

    init(
        script: FakeTaskExecutor.Script, gate: AsyncStream<Bool>, gateContinuation: AsyncStream<Bool>.Continuation,
        onDestroy: @escaping @Sendable () -> Void
    ) {
        self.script = script
        self.gate = gate
        self.gateContinuation = gateContinuation
        self.onDestroy = onDestroy
        (output, continuation) = AsyncStream<String>.makeStream()
        for line in script.output { continuation.yield(line) }
    }

    func wait() async throws -> Int32 {
        if script.holds {
            var released = false
            for await release in gate {
                released = release
                break
            }
            continuation.finish()
            guard released else { throw CancellationError() }
            return script.exitCode
        }
        continuation.finish()
        return script.exitCode
    }

    func cancel() async {
        // The held attempt's gate is the only way to wake it; a cancel is `false`.
        gateContinuation.yield(false)
        continuation.finish()
    }

    func collectArtifacts(matching patterns: [String], into destination: URL) async throws -> [String] {
        var copied: [String] = []
        for (path, content) in script.files.sorted(by: { $0.key < $1.key })
        where patterns.contains(where: { fnmatch($0, path, 0) == 0 }) {
            let target = destination.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: target)
            copied.append(path)
        }
        return copied
    }

    func destroy() async { onDestroy() }
}

struct FakeTaskSecrets: TaskSecretResolving {
    var values: [String: String] = [:]

    func secret(item: String) throws -> String? {
        if let value = values[item] { LogRedactor.registerSecret(value) }
        return values[item]
    }
}

/// A clock a test moves by hand.
final class TestClock: Sendable {
    private let current: Locked<Date>

    init(_ start: Date) { current = Locked(start) }

    var now: Date { current.withLock { $0 } }

    func set(_ date: Date) { current.withLock { $0 = date } }

    func advance(_ seconds: TimeInterval) { current.withLock { $0 = $0.addingTimeInterval(seconds) } }
}

enum TaskTestDates {
    /// `2026-03-08T07:00:00Z`
    static func utc(_ text: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        guard let date = formatter.date(from: text) else { preconditionFailure("bad test date \(text)") }
        return date
    }

    static func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-tasks-\(UUID().uuidString)")
        // A test fixture: the first write reports a real failure.
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
