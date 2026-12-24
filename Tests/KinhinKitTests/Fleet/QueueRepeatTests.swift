import XCTest

@testable import KinhinKit

/// A repository two accounts both cover (an org account and a repo account) reports each waiting job twice; the
/// queue, the demand and a "run next" pin must see it once.
final class QueueRepeatTests: XCTestCase {
    private func job(_ id: String?, repo: String = "acme/api", assigned: Bool = false) -> ForgeJob {
        ForgeJob(
            name: "build", runnerName: nil, repository: repo,
            correlation: JobCorrelation(jobID: id, enqueuedAt: Date(timeIntervalSince1970: 1)), isAssigned: assigned)
    }

    func testASecondAccountsCopyOfAWaitingJobIsDropped() {
        var seen: Set<String> = []
        XCTAssertEqual(FleetEngine.droppingRepeats([job("1"), job("2")], seen: &seen).count, 2)
        let second = FleetEngine.droppingRepeats([job("2"), job("3")], seen: &seen)
        XCTAssertEqual(second.map { $0.correlation?.jobID }, ["3"])
    }

    func testTheSameIDInAnotherRepositoryIsAnotherJob() {
        var seen: Set<String> = []
        _ = FleetEngine.droppingRepeats([job("1")], seen: &seen)
        XCTAssertEqual(FleetEngine.droppingRepeats([job("1", repo: "acme/web")], seen: &seen).count, 1)
    }

    func testJobsWithoutAnIDAndTakenJobsStay() {
        var seen: Set<String> = []
        _ = FleetEngine.droppingRepeats([job(nil), job("1", assigned: true)], seen: &seen)
        XCTAssertEqual(FleetEngine.droppingRepeats([job(nil), job("1", assigned: true)], seen: &seen).count, 2)
    }

    func testOneAccountKeepsItsOwnRepeatedJobs() {
        var seen: Set<String> = []
        XCTAssertEqual(FleetEngine.droppingRepeats([job("1"), job("1")], seen: &seen).count, 2)
    }

    func testTheNarrowerAccountClaimsFirstAndARefusedOneLast() {
        let order = FleetEngine.repeatPrecedence([
            (account: "github", refused: false, orgScope: true),
            (account: "kinhin-docker", refused: false, orgScope: false),
            (account: "aaa", refused: true, orgScope: false),
        ])
        XCTAssertEqual(order, [1, 0, 2])
    }
}
