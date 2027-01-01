import Foundation

@testable import KinhinKit

/// The decisions in `Tests/Fixtures/decisions`, which the Rust engine has to make as well. They are always recorded in
/// the same way, so a change to them is a change to what the Swift engine decides.
enum DecisionCorpus {
    /// `plans.jsonl`: single decisions, from random input.
    static func plans(count: Int, in directory: URL) throws -> String {
        let recorder = try DecisionRecorder(directory: directory)
        var dice = DecisionDice(seed: 2026)
        for _ in 0..<count {
            let input = dice.scaleInput()
            recorder.plan(input, ScalePlan.make(input))
        }
        for _ in 0..<count / 10 {
            let slots = dice.slots()
            let (free, reserve) = (dice.roll(0..<400), dice.roll(0..<50))
            let instanceGB = { (slot: ScalePlan.Slot) in slot.image == nil ? 50 : 100 }
            let admission = ScalePlan.admitByDisk(
                slots, freeDiskGB: free, reserveGB: reserve, diskPerInstanceGB: instanceGB)
            recorder.disk(
                slots, freeGB: free, reserveGB: reserve, instanceGB: instanceGB, admitted: admission.admitted,
                blocked: admission.blocked)
        }
        recordCadence(count / 10, with: &dice, to: recorder)
        for runtime in [RuntimeID.tart, .appleContainer, .docker, .host] {
            var backoff = SpawnBackoff()
            for failures in 1...15 {
                let hold = backoff.recordFailure(runtime, reason: "failed", now: DecisionDice.epoch)
                recorder.backoff(runtime, failures: failures, holdSeconds: hold)
            }
        }
        // Last, so that they change none of the others.
        for _ in 0..<count / 2 {
            let input = dice.sizedInput()
            recorder.plan(input, ScalePlan.make(input))
        }
        return try String(contentsOf: recorder.url, encoding: .utf8)
    }

    /// One loop of many passes: it remembers since when the fleet is idle.
    private static func recordCadence(_ passes: Int, with dice: inout DecisionDice, to recorder: DecisionRecorder) {
        var cadence = PollCadence()
        var now = DecisionDice.epoch
        // Mostly idle, else no pause ever gets long enough to count.
        for _ in 0..<passes {
            now += TimeInterval(dice.roll(1..<200))
            let (idle, paused, base) = (dice.chance(85), dice.chance(5), dice.pick([5, 15, 60, 90]))
            var budget: ForgeRateLimit?
            if dice.chance(40) {
                budget = ForgeRateLimit(
                    remaining: dice.pick([0, 40, 100, 240, 260, 900]), limit: 1000,
                    resetAt: now + TimeInterval(dice.roll(0..<2000)))
            }
            let next = cadence.next(base: base, idle: idle, paused: paused, budget: budget, now: now)
            recorder.cadence(base: base, idle: idle, paused: paused, budget: budget, now: now, next: next)
        }
    }
}
