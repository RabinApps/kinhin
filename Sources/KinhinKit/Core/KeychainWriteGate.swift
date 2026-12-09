import Foundation

/// The gate that lets one keychain write run at a time.
///
/// A caller that has to wait for a write whose caller gave up waits up to its own deadline. A write that never
/// finishes keeps the gate shut, so later writes fail fast like it did.
final class KeychainWriteGate: Sendable {
    /// The flag, guarded by the gate's lock.
    private struct State {
        var isHeld = false
    }

    private let state = Locked(State())

    /// Takes the gate, waiting up to `timeout` for a write that is still running.
    ///
    /// The check and the set happen in one `withLock`, so a second caller cannot see the gate free in between.
    /// `inside` runs under the same lock, after the check and before the set: a test uses it to show that a caller
    /// which tries in that window is still refused. Production callers leave it out.
    func take(timeout: TimeInterval, inside: (@Sendable () -> Void)? = nil) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            let taken = state.withLock { state in
                guard !state.isHeld else { return false }
                inside?()
                state.isHeld = true
                return true
            }
            if taken { return true }
            if Date() >= deadline { return false }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    /// Waits up to `timeout` for the write holding the gate to finish. A caller whose write timed out uses it to
    /// learn whether that write has landed before it gives up: the gate frees only once the worker's SecItem call
    /// has returned, so the Keychain then holds whatever that call left behind.
    func waitUntilFree(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while state.withLock({ $0.isHeld }) {
            if Date() >= deadline { return false }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return true
    }

    /// Frees the gate for the next write.
    func release() {
        state.withLock { $0.isHeld = false }
    }
}
