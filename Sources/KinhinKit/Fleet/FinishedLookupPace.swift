/// When a watch asks the forge whether a runner that was never listed has finished a job.
///
/// Where asking costs requests, it waits first, because a new runner needs some seconds to be listed, and then twice as
/// long each time. A runner that never registers would otherwise be searched for on every look, for minutes.
struct FinishedLookupPace {
    /// The first wait, in looks at the runners.
    static let firstFactor = 10
    /// The longest wait, in looks at the runners.
    static let maxFactor = 60

    private let isCostly: Bool
    private let longest: Duration
    private var pause: Duration
    private var next: ContinuousClock.Instant
    private var hadLastChance = false

    init(interval: Duration, isCostly: Bool, now: ContinuousClock.Instant) {
        self.isCostly = isCostly
        longest = interval * Self.maxFactor
        pause = interval * Self.firstFactor
        next = now + pause
    }

    /// Whether to ask now; the next wait then starts. `isLastChance` says that the runner is about to be given up on:
    /// that is worth one more question, so that a short job since the last one still counts.
    mutating func isDue(at now: ContinuousClock.Instant, isLastChance: Bool) -> Bool {
        guard isCostly else { return true }
        guard now >= next || (isLastChance && !hadLastChance) else { return false }
        hadLastChance = hadLastChance || isLastChance
        pause = min(pause * 2, longest)
        next = now + pause
        return true
    }
}
