import Foundation
import Synchronization

/// Whether the server can hold a `strict` runner to one job: Gitea 1.24+ and Forgejo 15+ register it as ephemeral.
/// An older one ignores the flag and keeps the runner's credentials good for any later job, also after its instance is
/// deleted, so `strict` starts no runner for it.
///
/// A reference type so the copies of the forge struct share one answer.
final class GiteaOneJobSupport: Sendable {
    private struct State {
        var supported: Bool?
        var checked = ContinuousClock.now
    }

    private let state = Mutex(State())
    private let recheckAfter: Duration

    init(recheckAfter: Duration = .seconds(600)) { self.recheckAfter = recheckAfter }

    /// nil while nobody knows: the registration script then decides (`RunnerBootstrap+GiteaOneJob.swift`).
    var supported: Bool? { state.withLock { $0.supported } }

    /// True when a "no" is old enough to ask again (a server upgrade).
    var needsRecheck: Bool {
        state.withLock { $0.supported == false && ContinuousClock.now - $0.checked >= recheckAfter }
    }

    func record(_ supported: Bool?) { state.withLock { $0 = State(supported: supported) } }

    /// Reads `GET /api/v1/version`: Gitea answers `1.24.0` (and since 1.27, `28.5.0`), Forgejo
    /// `15.0.0+gitea-1.22.0`. nil when unreadable.
    static func limitsRunnersToOneJob(version: String, forge: ForgeID) -> Bool? {
        let parts = version.split(whereSeparator: { !$0.isNumber }).prefix(2).compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        if version.contains("+gitea-") { return parts[0] >= 15 }
        if parts[0] == 1 { return parts[1] >= 24 }
        if forge == .forgejo { return parts[0] >= 15 }
        // Gitea went from 1.27 to 28.0: no Gitea has a major in between.
        return parts[0] >= 28 ? true : nil
    }
}
