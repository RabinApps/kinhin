import Foundation
import XCTest

@testable import KinhinKit

final class RelayJobListTests: XCTestCase {
    private func list(_ json: String) -> RelayJobList? { RelayJobList(data: Data(json.utf8)) }

    func testActiveJobsComeFirstThenFinishedOnesWithTheirResults() throws {
        let jobs = try XCTUnwrap(
            list(
                """
                {"active":[{"id":9,"name":"build","workflow":"CI","repo":"acme/web","startedAt":1765000000000},
                           {"id":"10","name":"lint","repo":"acme/api"}],
                 "jobs":[{"id":7,"name":"test","repo":"acme/api","conclusion":"success",
                          "startedAt":"2026-12-08T10:00:00Z","finishedAt":"2026-12-08T10:01:12.500Z",
                          "url":"https://github.com/acme/api/actions/runs/1/job/7"},
                         {"id":6,"name":"e2e","repo":"acme/web","conclusion":"failure"},
                         {"id":5,"name":"docs","repo":"acme/web","conclusion":"skipped"},
                         {"name":"no id"}],
                 "next":1765000000000}
                """))
        XCTAssertEqual(jobs.entries.map(\.id), [9, 10, 7, 6, 5], "an entry without an id is skipped")
        XCTAssertEqual(
            jobs.entries.map(\.state), [.running, .waiting, .succeeded, .failed, .other("skipped")])
        XCTAssertEqual(jobs.entries[0].workflow, "CI")
        XCTAssertEqual(jobs.entries[2].url?.absoluteString, "https://github.com/acme/api/actions/runs/1/job/7")
        XCTAssertEqual(try XCTUnwrap(jobs.entries[2].duration()), 72.5, accuracy: 0.01)
        XCTAssertNil(jobs.entries[3].duration(), "no start time, no duration")
        XCTAssertEqual(jobs.runningCount, 2)
        XCTAssertEqual(jobs.finishedCount, 3)
        XCTAssertTrue(jobs.hasMore)
    }

    /// The machine contract's `MachineJob` names the end `completedAt` and carries the queue time and run.
    func testTheContractsFieldsFeedTheETAHistory() throws {
        let jobs = try XCTUnwrap(
            list(
                """
                {"active":[{"id":9,"name":"build","repo":"acme/web","startedAt":1765000000000}],
                 "jobs":[{"id":7,"name":"test","workflow":"CI","repo":"acme/api","conclusion":"success",
                          "runId":42,"runAttempt":2,"queuedAt":1765000000000,
                          "startedAt":1765000010000,"completedAt":1765000082500},
                         {"id":6,"name":"e2e","repo":"acme/web","conclusion":"timed_out",
                          "startedAt":1765000000000,"completedAt":1765000060000},
                         {"id":5,"name":"docs","repo":"acme/web","conclusion":"failure","completedAt":1765000000000}],
                 "next":null}
                """))
        let entry = jobs.entries[1]
        XCTAssertEqual(try XCTUnwrap(entry.duration()), 72.5, accuracy: 0.01)
        XCTAssertEqual(entry.runID, "42")
        XCTAssertEqual(entry.runAttempt, 2)
        XCTAssertEqual(entry.queuedAt, Date(timeIntervalSince1970: 1_765_000_000))

        let since = Date(timeIntervalSince1970: 1_764_000_000)
        let history = jobs.entries.compactMap { RelayForge.finishedJob($0, since: since) }
        XCTAssertEqual(
            history.map(\.correlation.jobID), ["7", "6"], "running jobs and jobs without a start are left out")
        XCTAssertEqual(history[0].correlation.runID, "42")
        XCTAssertEqual(history[0].correlation.workflow, "CI")
        XCTAssertEqual(history[0].correlation.enqueuedAt, Date(timeIntervalSince1970: 1_765_000_000))
        XCTAssertEqual(history[0].outcome.result, .success)
        XCTAssertEqual(history[1].outcome.result, .timeout)
        XCTAssertTrue(
            jobs.entries.compactMap { RelayForge.finishedJob($0, since: Date(timeIntervalSince1970: 1_765_000_070)) }
                .map(\.correlation.jobID) == ["7"], "jobs that ended before `since` are left out")
    }

    func testAnEmptyWeekAndAnUnreadableReply() {
        XCTAssertEqual(list(#"{"jobs":[],"next":null}"#), RelayJobList(entries: []))
        XCTAssertNil(list("not json"))
        XCTAssertNil(list("[1,2]"))
    }

    func testARunningJobsDurationCountsUpToNow() throws {
        let jobs = try XCTUnwrap(list(#"{"active":[{"id":1,"repo":"r","startedAt":1000}]}"#))
        XCTAssertEqual(jobs.entries[0].name, "job")
        XCTAssertEqual(jobs.entries[0].duration(now: Date(timeIntervalSince1970: 61)), 60)
    }
}
