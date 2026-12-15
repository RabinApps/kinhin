import Foundation

/// A five-field cron expression (`minute hour day-of-month month day-of-week`), parsed and matched without any clock:
/// callers pass the instant to search from, so the logic is deterministic and unit tested.
///
/// Supports `*`, lists (`1,15`), ranges (`1-5`), steps (`*/10`, `0-30/5`, `5/15`), month and weekday names
/// (`jan`, `mon-fri`), Sunday as 0 or 7, and the `@hourly`, `@daily`, `@midnight`, `@weekly`, `@monthly`, `@yearly`
/// and `@annually` macros. When both day-of-month and day-of-week are restricted either one matching is enough (the
/// Vixie cron rule); otherwise both must match.
///
/// Wall-clock fields are evaluated in a time zone, and `nextRun` is DST-safe: a time that does not exist (spring
/// forward) runs once at the first instant after the gap, and a time that happens twice (fall back) runs once, at its
/// first occurrence.
public struct CronExpression: Sendable, Equatable, Hashable {
    public let source: String
    let minutes: [Int]
    let hours: [Int]
    let daysOfMonth: Set<Int>
    let months: Set<Int>
    /// 0 = Sunday … 6 = Saturday.
    let daysOfWeek: Set<Int>
    private let domRestricted: Bool
    private let dowRestricted: Bool

    /// How far ahead `nextRun` looks before it decides an expression never fires (covers a 29 February schedule).
    private static let searchDays = 366 * 9

    public init(_ text: String) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        source = trimmed
        let expanded = Self.macros[trimmed.lowercased()] ?? trimmed
        let fields = expanded.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard fields.count == 5 else {
            throw TaskError.invalidCron(.fieldCount(expression: trimmed))
        }
        minutes = try Self.parseField(fields[0], name: .minute, range: 0...59).sorted()
        hours = try Self.parseField(fields[1], name: .hour, range: 0...23).sorted()
        daysOfMonth = try Self.parseField(fields[2], name: .dayOfMonth, range: 1...31)
        months = try Self.parseField(fields[3], name: .month, range: 1...12, names: Self.monthNames)
        let weekdays = try Self.parseField(fields[4], name: .dayOfWeek, range: 0...7, names: Self.weekdayNames)
        daysOfWeek = Set(weekdays.map { $0 == 7 ? 0 : $0 })
        domRestricted = !fields[2].hasPrefix("*") && !fields[2].hasPrefix("?")
        dowRestricted = !fields[4].hasPrefix("*") && !fields[4].hasPrefix("?")
        // A day that never occurs in the allowed months (`0 0 31 2 *`) would otherwise sit forever with no next run.
        if domRestricted, !dowRestricted {
            let longest = months.map { Self.longestMonth[$0] ?? 31 }.max() ?? 31
            guard daysOfMonth.contains(where: { $0 <= longest }) else {
                throw TaskError.invalidCron(.neverMatches(expression: trimmed))
            }
        }
    }

    // MARK: - Matching

    /// Whether the calendar day (month, day-of-month, weekday) is one the expression allows.
    func matches(month: Int, day: Int, weekday: Int) -> Bool {
        guard months.contains(month) else { return false }
        let domMatch = daysOfMonth.contains(day)
        let dowMatch = daysOfWeek.contains(weekday)
        if domRestricted, dowRestricted { return domMatch || dowMatch }
        return domMatch && dowMatch
    }

    /// The first run strictly after `date`, evaluated on `timeZone`'s wall clock; nil when the expression never fires.
    public func nextRun(after date: Date, in timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var dayStart = calendar.startOfDay(for: date)
        for _ in 0..<Self.searchDays {
            guard let nextDayStart = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
            let parts = calendar.dateComponents([.month, .day, .weekday], from: dayStart)
            if let month = parts.month, let day = parts.day, let weekday = parts.weekday,
                matches(month: month, day: day, weekday: weekday - 1),
                let found = firstRun(
                    after: date, dayStart: dayStart, nextDayStart: nextDayStart, calendar: calendar)
            {
                return found
            }
            dayStart = nextDayStart
        }
        return nil
    }

    /// The first run inside one allowed day that is later than `date`.
    private func firstRun(after date: Date, dayStart: Date, nextDayStart: Date, calendar: Calendar) -> Date? {
        let regularDay = nextDayStart.timeIntervalSince(dayStart) == 86_400
        if regularDay {
            // No clock change today: hour and minute are plain offsets from midnight, in ascending order.
            for hour in hours {
                for minute in minutes {
                    let candidate = dayStart.addingTimeInterval(TimeInterval(hour * 3_600 + minute * 60))
                    if candidate > date { return candidate }
                }
            }
            return nil
        }
        // A day with a clock change: let the calendar resolve each wall time (gap -> first instant after the gap,
        // repeated -> first occurrence), then dedupe because two wall times can resolve to the same instant.
        var candidates: Set<Date> = []
        let anchor = dayStart.addingTimeInterval(-1)
        for hour in hours {
            for minute in minutes {
                let wanted = DateComponents(hour: hour, minute: minute, second: 0)
                guard
                    let resolved = calendar.nextDate(
                        after: anchor, matching: wanted, matchingPolicy: .nextTime, repeatedTimePolicy: .first,
                        direction: .forward),
                    resolved >= dayStart, resolved < nextDayStart
                else { continue }
                candidates.insert(resolved)
            }
        }
        return candidates.filter { $0 > date }.min()
    }

    // MARK: - Parsing

    private static let macros = [
        "@yearly": "0 0 1 1 *", "@annually": "0 0 1 1 *", "@monthly": "0 0 1 * *", "@weekly": "0 0 * * 0",
        "@daily": "0 0 * * *", "@midnight": "0 0 * * *", "@hourly": "0 * * * *",
    ]
    private static let monthNames = [
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11,
        "dec": 12,
    ]
    private static let weekdayNames = ["sun": 0, "mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6]
    private static let longestMonth = [
        1: 31, 2: 29, 3: 31, 4: 30, 5: 31, 6: 30, 7: 31, 8: 31, 9: 30, 10: 31, 11: 30, 12: 31,
    ]

    private static func parseField(
        _ field: String, name: TaskCronError.Field, range: ClosedRange<Int>, names: [String: Int] = [:]
    ) throws -> Set<Int> {
        var values: Set<Int> = []
        for part in field.split(separator: ",", omittingEmptySubsequences: false) {
            values.formUnion(try parsePart(String(part), field: field, name: name, range: range, names: names))
        }
        return values
    }

    private static func parsePart(
        _ part: String, field: String, name: TaskCronError.Field, range: ClosedRange<Int>, names: [String: Int]
    ) throws -> Set<Int> {
        func bad(_ problem: TaskCronError.FieldProblem) -> TaskError {
            .invalidCron(.field(name, field: field, problem: problem))
        }
        func number(_ raw: String) throws -> Int {
            if let named = names[raw.lowercased()] { return named }
            guard let value = Int(raw), raw.allSatisfy(\.isNumber) else { throw bad(.notANumber(raw: raw)) }
            guard range.contains(value) else {
                throw bad(.outOfRange(value: value, lower: range.lowerBound, upper: range.upperBound))
            }
            return value
        }
        let stepParts = part.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard stepParts.count <= 2, let base = stepParts.first, !base.isEmpty else { throw bad(.emptyOrMalformed) }
        var step = 1
        if stepParts.count == 2 {
            guard let value = Int(stepParts[1]), stepParts[1].allSatisfy(\.isNumber), value >= 1 else {
                throw bad(.stepNotPositive(raw: stepParts[1]))
            }
            step = value
        }
        let low: Int
        var high: Int
        if base == "*" || base == "?" {
            low = range.lowerBound
            // `7` is only an alias for Sunday: `*` and its steps stop at 6.
            high = name == .dayOfWeek ? 6 : range.upperBound
        } else if base.contains("-") {
            let ends = base.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
            guard ends.count == 2 else { throw bad(.malformedRange(base: base)) }
            low = try number(ends[0])
            high = try number(ends[1])
            guard low <= high else { throw bad(.rangeRunsBackwards(base: base)) }
        } else {
            low = try number(base)
            // `5/15` means from 5 to the end of the range.
            high = stepParts.count == 2 ? range.upperBound : low
        }
        return Set(stride(from: low, through: high, by: step))
    }
}
