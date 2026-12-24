import Foundation
import Synchronization

@testable import KinhinKit

/// SSH double that "registers" the runner when its script runs.
final class FakeSSH: SSHExecuting, Sendable {
    private struct State: Sendable {
        var scripts: [String] = []
        var timeouts: [TimeInterval] = []
        /// When set, every exec fails with this text as stderr.
        var failWith: String?
        /// The exit code of a failing exec.
        var failureExitCode: Int32 = 1
        /// When set (and `failWith` is not), only the exec at this zero-based
        /// call index fails — lets tests fail a later step (e.g. the user
        /// provision script) while earlier steps succeed.
        var failOnCall: Int?
        /// When set, every exec before this instant fails with `failWith`
        /// and later execs succeed — models a guest whose sshd comes up
        /// late (independent of call index).
        var failUntil: Date?
        /// stdout returned per exec, by zero-based call index; other calls
        /// answer the default ("runner started"). The image bake's first
        /// exec is the `uname -s` guest probe ("Linux"/"Darwin").
        var stdoutByCall: [Int: String] = [:]
        /// stderr returned per exec, by zero-based call index; takes
        /// precedence over `failWith`/`failOnCall` — lets a test fail one
        /// call with a specific error (e.g. a retryable SSH timeout) while
        /// the others succeed.
        var stderrByCall: [Int: String] = [:]
        /// When set, every exec before this instant fails with `failWith`
        /// and later execs succeed — models a guest whose sshd comes up
        /// late (independent of call index).
        /// The zero-based exec call index that parks (one-shot) — the hook
        /// tests use to cancel an image bake mid-SSH. Checked continuation:
        /// a cancelled caller stays parked until `releaseBlocked()`.
        var blockOnCall: Int?
        var blockedExecs: [CheckedContinuation<Void, Error>] = []
    }

    private let state = Mutex(State())

    var scripts: [String] { state.withLock { $0.scripts } }

    private let streams = Mutex<[String]>([])

    /// One `execPinned` that had a pin. Kept apart from `scripts`, like `streamedScripts`.
    struct PinnedExec: Equatable, Sendable {
        var vm: String
        var user: String
        var ip: String
        var script: String
        var shell: GuestShell
        var timeout: TimeInterval
    }

    private let pins = Mutex(
        (vms: Set<String>(), execs: [PinnedExec](), result: ShellResult?.none, byScript: [String: ShellResult]()))
    var pinnedExecs: [PinnedExec] { pins.withLock { $0.execs } }
    /// What `execPinned` answers once the VM is pinned (default: success, no output).
    var pinnedResult: ShellResult? {
        get { pins.withLock { $0.result } }
        set { pins.withLock { $0.result = newValue } }
    }
    /// What `execPinned` answers for a script that contains the key, before `pinnedResult`.
    var pinnedResultByScript: [String: ShellResult] {
        get { pins.withLock { $0.byScript } }
        set { pins.withLock { $0.byScript = newValue } }
    }

    func pinHostKey(vm: String, publicKey: String) async throws { pins.withLock { _ = $0.vms.insert(vm) } }
    func isHostKeyPinned(vm: String) async -> Bool { pins.withLock { $0.vms.contains(vm) } }
    func forgetHostKey(vm: String) async { pins.withLock { _ = $0.vms.remove(vm) } }

    /// While set, an `execPinned` whose script contains it runs until it is cancelled, as ssh does.
    var hangingScript: String? {
        get { hanging.withLock { $0 } }
        set { hanging.withLock { $0 = newValue } }
    }
    private let hanging = Mutex<String?>(nil)

    func execPinned(
        vm: String, user: String, ip: String, script: String, shell: GuestShell, timeout: TimeInterval
    ) async throws -> ShellResult {
        let answer = try pins.withLock { pins in
            guard pins.vms.contains(vm) else { throw TartError.hostKeyNotPinned(vm: vm) }
            pins.execs.append(.init(vm: vm, user: user, ip: ip, script: script, shell: shell, timeout: timeout))
            let matched = pins.byScript.filter { script.contains($0.key) }.min { $0.key < $1.key }?.value
            return matched ?? pins.result ?? ShellResult(exitCode: 0, stdout: "", stderr: "")
        }
        if let hangingScript, script.contains(hangingScript) { try await Task.sleep(for: .seconds(3600)) }
        return answer
    }

    /// Scripts run through `stream` (the live step-output tail). Kept apart from `scripts`, which tests read as
    /// the sequence of registration/provisioning execs.
    var streamedScripts: [String] { streams.withLock { $0 } }

    func stream(
        vm: String, user: String, ip: String, script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws -> ShellResult {
        streams.withLock { $0.append(script) }
        return ShellResult(exitCode: 0, stdout: "", stderr: "")
    }
    var timeouts: [TimeInterval] { state.withLock { $0.timeouts } }

    /// When set, every exec fails with this text as stderr.
    var failWith: String? {
        get { state.withLock { $0.failWith } }
        set { state.withLock { $0.failWith = newValue } }
    }

    /// The exit code of a failing exec (default 1).
    var failureExitCode: Int32 {
        get { state.withLock { $0.failureExitCode } }
        set { state.withLock { $0.failureExitCode = newValue } }
    }

    /// When set (and `failWith` is not), only the exec at this zero-based
    /// call index fails — lets tests fail a later step (e.g. the user
    /// provision script) while earlier steps succeed.
    var failOnCall: Int? {
        get { state.withLock { $0.failOnCall } }
        set { state.withLock { $0.failOnCall = newValue } }
    }

    /// Sets the stdout the exec at `call` (zero-based) returns. The image
    /// bake's first exec is the `uname -s` guest-OS probe.
    func setStdout(_ text: String, forCall call: Int) {
        state.withLock { $0.stdoutByCall[call] = text }
    }

    /// Makes the exec at `call` (zero-based) fail with `text` as stderr;
    /// other calls keep their normal result.
    func setStderr(_ text: String, forCall call: Int) {
        state.withLock { $0.stderrByCall[call] = text }
    }

    /// Makes every exec before `date` fail with `failWith` and later execs
    /// succeed — models a guest whose sshd starts answering late.
    var failUntil: Date? {
        get { state.withLock { $0.failUntil } }
        set { state.withLock { $0.failUntil = newValue } }
    }

    /// Parks the exec at `call` (zero-based, one-shot) until `releaseBlocked()`
    /// resumes it.
    func blockOnCall(_ call: Int) {
        state.withLock { $0.blockOnCall = call }
    }

    /// True while at least one exec is parked in `blockOnCall`.
    var isBlocked: Bool { !state.withLock { $0.blockedExecs.isEmpty } }

    /// Waits (bounded) until a parked exec exists. Polls because the flag is
    /// flipped from another task; the `try?` is fine — this is a bounded test
    /// convenience, and a cancelled waiter just returns early.
    func waitUntilBlocked(timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, !isBlocked {
            try? await Task.sleep(for: .milliseconds(10))  // bounded poll helper; cancellation ends it early
        }
    }

    /// Resumes every parked exec.
    func releaseBlocked() {
        let parked = state.withLock { state -> [CheckedContinuation<Void, Error>] in
            let parked = state.blockedExecs
            state.blockedExecs.removeAll()
            state.blockOnCall = nil
            return parked
        }
        for continuation in parked { continuation.resume() }
    }

    func exec(vm: String, user: String, ip: String, script: String, timeout: TimeInterval) async throws -> ShellResult {
        let callIndex = state.withLock { state -> Int in
            let index = state.scripts.count
            state.scripts.append(script)
            state.timeouts.append(timeout)
            return index
        }
        // Park (one-shot) before answering: the cancellation-during-bake hook.
        let shouldPark = state.withLock { state -> Bool in
            guard state.blockOnCall == callIndex else { return false }
            state.blockOnCall = nil
            return true
        }
        if shouldPark {
            try await withCheckedThrowingContinuation { continuation in
                state.withLock { $0.blockedExecs.append(continuation) }
            }
        }
        let failing: String? = state.withLock { state in
            if let stderr = state.stderrByCall[callIndex] { return stderr }
            if let until = state.failUntil {
                return Date() < until ? (state.failWith ?? "injected failure") : nil
            }
            if let idx = state.failOnCall, idx == callIndex {
                return state.failWith ?? "injected failure"
            }
            return state.failWith
        }
        let stdout = state.withLock { state in
            // The image bake's first exec is the `uname -s` guest probe
            // (GuestOS.probeScript); answer "Darwin" so VM tests keep their
            // macOS-bake shape. (Linux-guest tests override it via
            // setStdout(_:forCall:).)
            if script.trimmingCharacters(in: .whitespacesAndNewlines) == "uname -s" {
                return state.stdoutByCall[callIndex] ?? "Darwin"
            }
            return state.stdoutByCall[callIndex] ?? "runner started"
        }
        if let failing {
            return ShellResult(exitCode: failureExitCode, stdout: "", stderr: failing)
        }
        return ShellResult(exitCode: 0, stdout: stdout, stderr: "")
    }

    func allowKeys(_ key: String) async throws {
        // No-op fake; matches the production executor's no-op.
    }
}
