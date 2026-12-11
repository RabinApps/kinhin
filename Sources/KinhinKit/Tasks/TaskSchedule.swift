import Foundation

/// When a task fires: a cron expression on a time zone's wall clock, or a fixed interval (`every: 6h`).
/// Pure value logic; the scheduler supplies the clock.
public enum TaskSchedule: Sendable, Equatable {
    case cron(CronExpression, timeZone: TimeZone)
    case every(TimeInterval)

    /// The shortest `every:` accepted.
    public static let minimumInterval: TimeInterval = 60

    /// The next slot strictly after `date`; nil only for a cron expression that never fires.
    public func nextRun(after date: Date) -> Date? {
        switch self {
        case .cron(let expression, let timeZone): return expression.nextRun(after: date, in: timeZone)
        case .every(let interval): return date.addingTimeInterval(interval)
        }
    }

    /// How many slots, starting with `first` itself, fall at or before `through`, counted up to `cap`. Used to say how
    /// many runs a sleeping Mac missed.
    public func slotCount(from first: Date, through: Date, cap: Int = 1_000) -> Int {
        guard first <= through else { return 0 }
        if case .every(let interval) = self {
            return min(Int(through.timeIntervalSince(first) / interval) + 1, cap)
        }
        var count = 1
        var cursor = first
        while count < cap, let next = nextRun(after: cursor), next <= through {
            count += 1
            cursor = next
        }
        return count
    }

    /// One line for lists: `0 3 * * * (Europe/London)` or `every 6h`.
    public var summary: String {
        switch self {
        case .cron(let expression, let timeZone): return "\(expression.source) (\(timeZone.identifier))"
        case .every(let interval): return "every \(TaskDuration.format(interval))"
        }
    }
}

/// `90s`, `30m`, `6h`, `1d`, `2w` (a bare number is seconds) as seconds, and back.
public enum TaskDuration {
    public static func parse(_ raw: String) throws -> TimeInterval {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
        let units: [Character: Double] = ["s": 1, "m": 60, "h": 3_600, "d": 86_400, "w": 604_800]
        var digits = text
        var factor = 1.0
        if let last = text.last, let unit = units[last] {
            factor = unit
            digits = String(text.dropLast())
        }
        guard !digits.isEmpty, digits.allSatisfy(\.isNumber), let value = Double(digits), value > 0 else {
            throw TaskError.invalidDuration(raw)
        }
        return value * factor
    }

    /// The shortest exact spelling: 21600 is `6h`, 5400 is `90m`, 90 is `90s`.
    public static func format(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds)
        for (unit, size) in [("w", 604_800), ("d", 86_400), ("h", 3_600), ("m", 60)]
        where whole % size == 0 && whole >= size {
            return "\(whole / size)\(unit)"
        }
        return "\(whole)s"
    }
}
