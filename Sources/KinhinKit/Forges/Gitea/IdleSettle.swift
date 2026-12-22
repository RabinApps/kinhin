import Synchronization

/// Holds a runner that was busy a while longer, for a server that cannot say which job runs where: a quiet job's runner
/// reads idle for a moment between its reports.
///
/// A reference type so the copies of the forge struct share what was seen.
final class IdleSettle: Sendable {
    private struct Seen {
        var idleSince: ContinuousClock.Instant?
        var hasBeenBusy = false
    }

    private let seen = Mutex<[Int: Seen]>([:])
    private let afterBusy: Duration
    /// How long after an idle reading to look again: longer than a runner takes to report a job it has just taken.
    let confirm: Duration

    /// `afterBusy` outlasts the gap between two reports, which a sparse reader could otherwise land in twice.
    init(afterBusy: Duration = .seconds(15), confirm: Duration = .seconds(1)) {
        self.afterBusy = afterBusy
        self.confirm = confirm
    }

    /// Whether to treat runner `id` as busy, given what its server says now.
    func isBusy(_ id: Int, reads busy: Bool, online: Bool, now: ContinuousClock.Instant = .now) -> Bool {
        seen.withLock { seen in
            var entry = seen[id] ?? Seen()
            defer { seen[id] = entry }
            if busy || !online {
                entry.idleSince = nil
                if busy { entry.hasBeenBusy = true }
                return busy
            }
            guard entry.hasBeenBusy else { return false }
            let since = entry.idleSince ?? now
            entry.idleSince = since
            return now - since < afterBusy
        }
    }

    /// Drops the runners the server no longer lists.
    func forget(allBut ids: Set<Int>) {
        seen.withLock { seen in seen = seen.filter { ids.contains($0.key) } }
    }
}
