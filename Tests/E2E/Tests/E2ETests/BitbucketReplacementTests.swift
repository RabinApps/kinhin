import E2ESupport
import Foundation
import Testing

extension Infra {
    /// Bitbucket fails a step at once when no matching runner is online, so a runner that has worked may go only once
    /// its replacement is online.
    @Suite(
        "Bitbucket: replacing a runner leaves no gap", .tags(.lifecycle),
        .enabled(if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")))
    struct BitbucketReplacementTests {
        @Test(
            "a runner stays online until its replacement is",
            arguments: LifecycleCase.all.filter { $0.forge == .bitbucket && $0.runtime != .host })
        func replacementComesFirst(_ cell: LifecycleCase) async throws {
            var options = Lane.Options()
            options.minRunners = 1
            options.maxRunners = 2
            try await Lane.with(forge: cell.forge, runtime: cell.runtime, options: options) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                _ = try await lane.runJob(name: "first")
                let worked = Set(try await fixture.onlineRunners())
                #expect(worked.count == 1, "expected the one runner that ran the job, saw \(worked)")

                // Sampled by the forge's own list, the one Bitbucket routes steps by.
                var gaps = 0
                var replaced = false
                let deadline = Date().addingTimeInterval(600)
                while Date() < deadline, !replaced {
                    let online = Set(try await fixture.onlineRunners())
                    if online.isEmpty { gaps += 1 }
                    replaced = !online.isEmpty && online.isDisjoint(with: worked)
                    if !replaced { try await Task.sleep(for: .seconds(1)) }
                }
                #expect(replaced, "\(worked) was never replaced")
                #expect(gaps == 0, "no runner was online in \(gaps) samples")

                let (_, proof) = try await lane.runJob(name: "second")
                #expect(proof.hasPrefix(cell.runtime.guestKernel))
            }
        }
    }
}
