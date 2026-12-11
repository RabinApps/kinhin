import XCTest

@testable import KinhinKit

final class TaskScheduleTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC") ?? .current

    func testEveryAddsTheInterval() {
        let base = TaskTestDates.utc("2026-06-10T00:00:00Z")
        XCTAssertEqual(TaskSchedule.every(21_600).nextRun(after: base), TaskTestDates.utc("2026-06-10T06:00:00Z"))
    }

    func testSlotCountCountsTheFirstSlotAndEveryLaterOneUpToNow() throws {
        let hourly = TaskSchedule.cron(try CronExpression("0 * * * *"), timeZone: utc)
        let first = TaskTestDates.utc("2026-06-10T01:00:00Z")
        XCTAssertEqual(hourly.slotCount(from: first, through: TaskTestDates.utc("2026-06-10T01:30:00Z")), 1)
        XCTAssertEqual(hourly.slotCount(from: first, through: TaskTestDates.utc("2026-06-10T04:00:00Z")), 4)
        XCTAssertEqual(
            TaskSchedule.every(3_600).slotCount(from: first, through: TaskTestDates.utc("2026-06-10T04:00:00Z")), 4)
        XCTAssertEqual(hourly.slotCount(from: first, through: TaskTestDates.utc("2026-06-10T00:00:00Z")), 0)
    }

    func testSlotCountIsCapped() throws {
        let everyMinute = TaskSchedule.cron(try CronExpression("* * * * *"), timeZone: utc)
        XCTAssertEqual(
            everyMinute.slotCount(
                from: TaskTestDates.utc("2026-01-01T00:00:00Z"), through: TaskTestDates.utc("2026-06-01T00:00:00Z"),
                cap: 50), 50)
    }

    func testSummaries() throws {
        XCTAssertEqual(TaskSchedule.every(21_600).summary, "every 6h")
        XCTAssertEqual(
            TaskSchedule.cron(try CronExpression("0 3 * * *"), timeZone: utc).summary, "0 3 * * * (\(utc.identifier))")
    }

    func testDurationParsing() throws {
        XCTAssertEqual(try TaskDuration.parse("90s"), 90)
        XCTAssertEqual(try TaskDuration.parse("30m"), 1_800)
        XCTAssertEqual(try TaskDuration.parse(" 6H "), 21_600)
        XCTAssertEqual(try TaskDuration.parse("1d"), 86_400)
        XCTAssertEqual(try TaskDuration.parse("2w"), 1_209_600)
        XCTAssertEqual(try TaskDuration.parse("45"), 45)
        for bad in ["", "h", "0m", "-5m", "1.5h", "6 hours", "m6"] {
            XCTAssertThrowsError(try TaskDuration.parse(bad), bad)
        }
    }

    func testDurationFormattingIsTheShortestExactSpelling() {
        XCTAssertEqual(TaskDuration.format(21_600), "6h")
        XCTAssertEqual(TaskDuration.format(5_400), "90m")
        XCTAssertEqual(TaskDuration.format(90), "90s")
        XCTAssertEqual(TaskDuration.format(86_400), "1d")
        XCTAssertEqual(TaskDuration.format(1_209_600), "2w")
    }

    func testCodableRoundTrip() throws {
        let zone = TimeZone(identifier: "Europe/London") ?? .current
        for schedule in [TaskSchedule.every(600), .cron(try CronExpression("*/5 * * * 1-5"), timeZone: zone)] {
            let data = try JSONEncoder().encode(schedule)
            XCTAssertEqual(try JSONDecoder().decode(TaskSchedule.self, from: data), schedule)
        }
    }
}
