import Foundation

/// Keeps `tart prune --entries caches` from racing a live `tart pull`. Pulls run in the fleet engine and in
/// `kinhin image prepare`, a separate process, so an in-process lock cannot cover both. The guard therefore checks
/// the process table for a running `tart pull` or `tart clone` (a clone of a registry ref pulls it into the same
/// cache), and a marker that records when the last pull finished, so a prune
/// also waits out a grace window after any pull (the same one-hour rule the toolchain cache uses).
public struct TartPullGuard: Sendable {
    /// A pull that finished less than this long ago blocks a prune.
    static let graceWindow: TimeInterval = 60 * 60

    /// True while a `tart pull` or `tart clone` process runs on this Mac.
    let pullInProgress: @Sendable () async -> Bool
    /// Where `TartController.pull` records when the last pull finished (Unix seconds, as text).
    let markerURL: URL
    let now: @Sendable () -> Date

    public init(
        pullInProgress: @escaping @Sendable () async -> Bool,
        markerURL: URL = TartPullGuard.defaultMarkerURL,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.pullInProgress = pullInProgress
        self.markerURL = markerURL
        self.now = now
    }

    /// The guard for real runs: `pgrep` for a live pull, and the marker under the state directory.
    public static func live(shell: ShellRunning = Shell()) -> TartPullGuard {
        TartPullGuard(pullInProgress: { await pullProcessRunning(shell: shell) })
    }

    public static var defaultMarkerURL: URL {
        Paths.stateDirectory.appendingPathComponent("tart-last-pull")
    }

    /// Why a prune must wait, or nil when it may run.
    public func blockingReason() async -> String? {
        if await pullInProgress() { return "a tart pull or clone is in progress" }
        guard let finished = Self.lastPullFinished(marker: markerURL) else { return nil }
        let age = now().timeIntervalSince(finished)
        // A marker dated far in the future (clock change) must not block forever.
        guard age < Self.graceWindow, age > -Self.graceWindow else { return nil }
        return "a tart pull finished \(max(0, Int(age / 60))) min ago"
    }

    /// Records that a pull just finished. Best effort: a marker that cannot be written only means the grace window
    /// is not honoured, which is logged, not thrown, so the pull's own result is unaffected.
    public static func recordPullFinished(at date: Date = Date(), marker: URL = defaultMarkerURL) {
        do {
            try FileManager.default.createDirectory(
                at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
            try String(date.timeIntervalSince1970).write(to: marker, atomically: true, encoding: .utf8)
        } catch {
            Log.warn("tart", "could not record the last pull time: \(error.localizedDescription)")
        }
    }

    /// When the last pull finished, or nil when the marker is missing, unreadable or not a timestamp.
    static func lastPullFinished(marker: URL) -> Date? {
        // Ignoring a missing or unreadable marker only drops the one-hour grace; a pull running right now is still
        // caught by the live pgrep check, so the prune does not race it.
        guard let text = try? String(contentsOf: marker, encoding: .utf8),
            let seconds = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), seconds.isFinite
        else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    /// The `pgrep -f` pattern (extended regex): `tart pull`, and `tart clone`, which pulls a registry ref itself.
    static let pullOrClonePattern = "tart (pull|clone)"

    /// `pgrep -f` exits 0 when a process matches and 1 when none does. Any other outcome (pgrep broken, the check
    /// itself failing) counts as a pull in progress: skipping a prune is safe, racing a pull is not.
    static func pullProcessRunning(shell: ShellRunning) async -> Bool {
        do {
            let result = try await shell.run(
                ["/usr/bin/pgrep", "-f", pullOrClonePattern], cwd: nil, timeout: 10)
            switch result.exitCode {
            case 0: return true
            case 1: return false
            default: return true
            }
        } catch {
            return true
        }
    }
}
