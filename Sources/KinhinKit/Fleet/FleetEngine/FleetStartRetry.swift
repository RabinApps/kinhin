import Foundation

// FleetEngine — a start that found no usable forge is tried again, on the backoff detached accounts have. Without it a
// spent API budget or a network that was not up yet at login leaves the fleet down until a person starts it.
extension FleetEngine {
    /// Tries the start again after `delay`, then with twice the wait each time, up to five minutes, until the fleet
    /// runs or is stopped. Does nothing when that is already under way, or when another engine owns this host.
    func scheduleStartRetry(after delay: Duration = .seconds(ForgeRetryState.initialDelay)) {
        guard !hostClaimRefused.withLock({ $0 }) else { return }
        startRetry.withLock { slot in
            // A `stop()` during the failed start wins.
            guard slot == nil, !runState.withLock({ $0.stopped }) else { return }
            Log.info("engine", "the fleet did not start; trying again until it does (`kinhin stop` ends that)")
            slot = Task { [weak self] in
                var delay = delay
                while true {
                    do {
                        try await Task.sleep(for: delay)
                    } catch {
                        return  // Cancelled, and the slot is already empty.
                    }
                    guard let self else { return }
                    if await self.retryStart() { break }
                    delay = min(
                        max(delay * 2, .seconds(ForgeRetryState.initialDelay)), .seconds(ForgeRetryState.maxDelay))
                }
                // Cancelled meanwhile: the slot may hold a newer task.
                if !Task.isCancelled { self?.startRetry.withLock { $0 = nil } }
            }
        }
    }

    /// Ends the attempts and returns their task, which may still be in one.
    @discardableResult
    func cancelStartRetry() -> Task<Void, Never>? {
        let task = startRetry.withLock { slot -> Task<Void, Never>? in
            defer { slot = nil }
            return slot
        }
        task?.cancel()
        return task
    }

    /// One attempt. True when no other is needed: the fleet runs, was stopped, or belongs to another engine. The
    /// webhooks heard about the failure at the first start, so a failed attempt does not tell them again.
    func retryStart() async -> Bool {
        let isDue = runState.withLock { state -> Bool in
            guard !state.running, !state.stopped else { return false }
            state.running = true
            return true
        }
        guard isDue else { return true }
        guard await prepareStart() else { return hostClaimRefused.withLock { $0 } }
        // As in `start()`: a stop that landed meanwhile wins.
        guard running else { return true }
        await launch()
        return true
    }
}
