import Foundation

/// Why a cron expression is invalid. The English description is for the CLI; the app localizes each case.
public enum TaskCronError: Codable, Equatable, Sendable {
    /// One field of the expression.
    public enum Field: String, Codable, Equatable, Sendable, CaseIterable {
        case minute
        case hour
        case dayOfMonth = "day-of-month"
        case month
        case dayOfWeek = "day-of-week"

        public var englishName: String { rawValue }
    }

    /// What is wrong with one field.
    public enum FieldProblem: Codable, Equatable, Sendable {
        case notANumber(raw: String)
        case outOfRange(value: Int, lower: Int, upper: Int)
        case emptyOrMalformed
        case stepNotPositive(raw: String)
        case malformedRange(base: String)
        case rangeRunsBackwards(base: String)

        public var englishDescription: String {
            switch self {
            case .notANumber(let raw): return "'\(raw)' is not a number"
            case .outOfRange(let value, let lower, let upper): return "\(value) is outside \(lower)-\(upper)"
            case .emptyOrMalformed: return "empty or malformed"
            case .stepNotPositive(let raw): return "step '\(raw)' must be a positive number"
            case .malformedRange(let base): return "malformed range '\(base)'"
            case .rangeRunsBackwards(let base): return "range \(base) runs backwards"
            }
        }
    }

    case fieldCount(expression: String)
    case neverMatches(expression: String)
    case field(Field, field: String, problem: FieldProblem)

    public var englishDescription: String {
        switch self {
        case .fieldCount(let expression):
            return "'\(expression)' needs 5 fields (minute hour day-of-month month day-of-week)"
        case .neverMatches(let expression):
            return "'\(expression)' never matches a real date"
        case .field(let name, let field, let problem):
            return "\(name.englishName) field '\(field)': \(problem.englishDescription)"
        }
    }
}
