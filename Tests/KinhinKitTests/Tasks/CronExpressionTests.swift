import XCTest

@testable import KinhinKit

final class CronExpressionTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC") ?? .current
    private let newYork = TimeZone(identifier: "America/New_York") ?? .current
    private let london = TimeZone(identifier: "Europe/London") ?? .current

    private func next(_ cron: String, after: String, in zone: TimeZone? = nil) throws -> Date? {
        try CronExpression(cron).nextRun(after: TaskTestDates.utc(after), in: zone ?? utc)
    }

    // MARK: - Parsing

    func testParsesLiteralListRangeAndStepFields() throws {
        let expression = try CronExpression("0,30 9-17/4 1-5 jan,mar mon-fri")
        XCTAssertEqual(expression.minutes, [0, 30])
        XCTAssertEqual(expression.hours, [9, 13, 17])
        XCTAssertEqual(expression.daysOfMonth, [1, 2, 3, 4, 5])
        XCTAssertEqual(expression.months, [1, 3])
        XCTAssertEqual(expression.daysOfWeek, [1, 2, 3, 4, 5])
    }

    func testStarWithStepAndStartWithStep() throws {
        XCTAssertEqual(try CronExpression("*/15 * * * *").minutes, [0, 15, 30, 45])
        XCTAssertEqual(try CronExpression("5/20 * * * *").minutes, [5, 25, 45])
    }

    func testSundayIsZeroOrSevenAndStarStopsAtSix() throws {
        XCTAssertEqual(try CronExpression("0 0 * * 7").daysOfWeek, [0])
        XCTAssertEqual(try CronExpression("0 0 * * 0,7").daysOfWeek, [0])
        XCTAssertEqual(try CronExpression("0 0 * * *").daysOfWeek, [0, 1, 2, 3, 4, 5, 6])
    }

    func testMacros() throws {
        XCTAssertEqual(try CronExpression("@hourly").minutes, [0])
        XCTAssertEqual(try CronExpression("@daily").hours, [0])
        XCTAssertEqual(try CronExpression("@weekly").daysOfWeek, [0])
        XCTAssertEqual(try CronExpression("@monthly").daysOfMonth, [1])
        XCTAssertEqual(try CronExpression("@yearly").months, [1])
        XCTAssertEqual(try CronExpression("@midnight").hours, [0])
    }

    func testRejectsMalformedExpressions() {
        for bad in [
            "", "* * * *", "* * * * * *", "60 * * * *", "* 24 * * *", "* * 0 * *", "* * 32 * *", "* * * 13 *",
            "* * * * 8", "5-1 * * * *", "*/0 * * * *", "a * * * *", "1,,2 * * * *", "1-2-3 * * * *", "*/x * * * *",
            "@sometimes", "0 0 31 2 *", "0 0 31 4,6 *", "L * * * *",
        ] {
            XCTAssertThrowsError(try CronExpression(bad), "'\(bad)' should be rejected") { error in
                guard case TaskError.invalidCron = error else { return XCTFail("wrong error for '\(bad)': \(error)") }
            }
        }
    }

    // MARK: - Next run

    func testNextRunIsStrictlyAfter() throws {
        XCTAssertEqual(try next("0 3 * * *", after: "2026-06-10T03:00:00Z"), TaskTestDates.utc("2026-06-11T03:00:00Z"))
        XCTAssertEqual(try next("0 3 * * *", after: "2026-06-10T02:59:59Z"), TaskTestDates.utc("2026-06-10T03:00:00Z"))
    }

    func testEveryMinuteAndRollOverMidnightMonthAndYear() throws {
        XCTAssertEqual(try next("* * * * *", after: "2026-06-10T12:00:30Z"), TaskTestDates.utc("2026-06-10T12:01:00Z"))
        XCTAssertEqual(try next("0 0 * * *", after: "2026-06-30T12:00:00Z"), TaskTestDates.utc("2026-07-01T00:00:00Z"))
        XCTAssertEqual(try next("0 0 1 1 *", after: "2026-06-30T12:00:00Z"), TaskTestDates.utc("2027-01-01T00:00:00Z"))
    }

    func testWeekdayAndMonthFilters() throws {
        // 2026-06-10 is a Wednesday.
        XCTAssertEqual(
            try next("0 9 * * mon", after: "2026-06-10T00:00:00Z"), TaskTestDates.utc("2026-06-15T09:00:00Z"))
        XCTAssertEqual(
            try next("0 9 * mar *", after: "2026-06-10T00:00:00Z"), TaskTestDates.utc("2027-03-01T09:00:00Z"))
    }

    func testDayOfMonthAndDayOfWeekBothRestrictedMatchEither() throws {
        // The 15th, or any Friday: after Wednesday 10 June the next is Friday the 12th, then Monday... the 15th.
        XCTAssertEqual(
            try next("0 0 15 * fri", after: "2026-06-10T00:00:00Z"), TaskTestDates.utc("2026-06-12T00:00:00Z"))
        XCTAssertEqual(
            try next("0 0 15 * fri", after: "2026-06-12T00:00:00Z"), TaskTestDates.utc("2026-06-15T00:00:00Z"))
    }

    func testLeapDay() throws {
        XCTAssertEqual(try next("0 0 29 2 *", after: "2026-03-01T00:00:00Z"), TaskTestDates.utc("2028-02-29T00:00:00Z"))
    }

    func testTimeZoneShiftsTheWallClock() throws {
        // 03:00 in New York in June (EDT, UTC-4) is 07:00 UTC.
        XCTAssertEqual(
            try next("0 3 * * *", after: "2026-06-10T00:00:00Z", in: newYork), TaskTestDates.utc("2026-06-10T07:00:00Z")
        )
        // 03:00 in London in June (BST, UTC+1) is 02:00 UTC.
        XCTAssertEqual(
            try next("0 3 * * *", after: "2026-06-10T00:00:00Z", in: london), TaskTestDates.utc("2026-06-10T02:00:00Z"))
    }

    // MARK: - Daylight saving

    func testSpringForwardRunsASkippedTimeOnceAtTheEndOfTheGap() throws {
        // New York, 2026-03-08: 02:00 EST jumps to 03:00 EDT, so 02:30 does not exist.
        let gapEnd = TaskTestDates.utc("2026-03-08T07:00:00Z")  // 03:00 EDT
        XCTAssertEqual(try next("30 2 * * *", after: "2026-03-07T12:00:00Z", in: newYork), gapEnd)
        // The next day is ordinary again: 02:30 EDT is 06:30 UTC.
        XCTAssertEqual(
            try next("30 2 * * *", after: "2026-03-08T07:00:00Z", in: newYork),
            TaskTestDates.utc("2026-03-09T06:30:00Z"))
    }

    func testSpringForwardDoesNotRunTwiceWhenTheGapAndARealTimeCoincide() throws {
        // `0 2,3 * * *` on the gap day resolves both wall times to 03:00 EDT: one run, not two.
        let expression = try CronExpression("0 2,3 * * *")
        let first = try XCTUnwrap(expression.nextRun(after: TaskTestDates.utc("2026-03-08T05:00:00Z"), in: newYork))
        XCTAssertEqual(first, TaskTestDates.utc("2026-03-08T07:00:00Z"))
        let second = try XCTUnwrap(expression.nextRun(after: first, in: newYork))
        XCTAssertEqual(second, TaskTestDates.utc("2026-03-09T06:00:00Z"))
    }

    func testFallBackRunsARepeatedTimeOnce() throws {
        // New York, 2026-11-01: 02:00 EDT falls back to 01:00 EST, so 01:30 happens twice.
        let expression = try CronExpression("30 1 * * *")
        let first = try XCTUnwrap(expression.nextRun(after: TaskTestDates.utc("2026-11-01T00:00:00Z"), in: newYork))
        XCTAssertEqual(first, TaskTestDates.utc("2026-11-01T05:30:00Z"))  // 01:30 EDT, the first one
        let second = try XCTUnwrap(expression.nextRun(after: first, in: newYork))
        XCTAssertEqual(second, TaskTestDates.utc("2026-11-02T06:30:00Z"))  // next day, 01:30 EST
    }

    func testHourlyAcrossTheFallBackRunsTheRepeatedHourOnce() throws {
        let expression = try CronExpression("0 * * * *")
        var cursor = TaskTestDates.utc("2026-11-01T04:30:00Z")  // 00:30 EDT
        var runs: [Date] = []
        for _ in 0..<4 {
            cursor = try XCTUnwrap(expression.nextRun(after: cursor, in: newYork))
            runs.append(cursor)
        }
        // 01:00 EDT, then 02:00 EST, 03:00 EST, 04:00 EST: the wall hour that happens twice (01:00) runs once, the
        // first time; 01:00 EST an hour later does not run it again.
        XCTAssertEqual(
            runs.map { $0.timeIntervalSince(TaskTestDates.utc("2026-11-01T05:00:00Z")) }, [0, 7_200, 10_800, 14_400])
    }

    func testLondonSpringForward() throws {
        // 2026-03-29: 01:00 GMT jumps to 02:00 BST; 01:30 does not exist and runs at 02:00 BST (01:00 UTC).
        XCTAssertEqual(
            try next("30 1 * * *", after: "2026-03-29T00:00:00Z", in: london), TaskTestDates.utc("2026-03-29T01:00:00Z")
        )
    }

    func testNextRunNeverReturnsAnInstantNotAfterTheInput() throws {
        let expression = try CronExpression("*/7 * * * *")
        var cursor = TaskTestDates.utc("2026-03-08T04:00:00Z")
        for _ in 0..<200 {
            let following = try XCTUnwrap(expression.nextRun(after: cursor, in: newYork))
            XCTAssertGreaterThan(following, cursor)
            cursor = following
        }
    }
}
