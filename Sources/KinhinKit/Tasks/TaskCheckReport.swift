import Foundation

/// What `kinhin task check` found: one row per tool the task needs, and the result of running the task once on its
/// runner. A check is a real run, so it proves the image (or the Mac) has what the task needs; it is not a guess from
/// the config.
public struct TaskCheckReport: Codable, Sendable, Equatable {
    /// What the probe found for one command.
    public enum ToolState: String, Codable, Sendable {
        case found
        case missing
        /// The run ended before the probe reported this tool (an early `exit`, or the instance never started).
        case unknown
    }

    public struct Tool: Codable, Sendable, Equatable, Identifiable {
        public var command: String
        public var state: ToolState
        /// The first line of the tool's `--version`, when it printed one.
        public var version: String?

        public var id: String { command }

        public init(command: String, state: ToolState, version: String? = nil) {
            self.command = command
            self.state = state
            self.version = version
        }
    }

    public var task: String
    public var runID: String
    public var checkedAt: Date
    public var tools: [Tool]
    public var runStatus: TaskRunStatus
    public var runExitCode: Int32?
    /// The last of the run's log, for a report that travels (JSON, the app's sheet).
    public var logTail: String

    public init(
        task: String, runID: String, checkedAt: Date, tools: [Tool], runStatus: TaskRunStatus,
        runExitCode: Int32?, logTail: String
    ) {
        self.task = task
        self.runID = runID
        self.checkedAt = checkedAt
        self.tools = tools
        self.runStatus = runStatus
        self.runExitCode = runExitCode
        self.logTail = logTail
    }

    /// The commands the probe did not find.
    public var missing: [String] { tools.filter { $0.state == .missing }.map(\.command) }

    /// The commands the probe never reached: the run failed before it, as a VM that cannot start does.
    public var notProbed: [String] { tools.filter { $0.state == .unknown }.map(\.command) }

    /// Whether the check passed: every tool was found and the run succeeded.
    public var succeeded: Bool {
        guard runStatus == .succeeded else { return false }
        return tools.allSatisfy { $0.state == .found }
    }

    /// `0` when the check passed, `1` otherwise.
    public var exitCode: Int32 { succeeded ? 0 : 1 }

    /// One line for a terminal or a status row.
    public var summary: String {
        let count = tools.count
        let toolsPart: String
        var parts: [String] = []
        if !missing.isEmpty { parts.append("missing " + missing.joined(separator: ", ")) }
        if !notProbed.isEmpty {
            parts.append(notProbed.count == 1 ? "1 tool not probed" : "\(notProbed.count) tools not probed")
        }
        if !parts.isEmpty {
            toolsPart = parts.joined(separator: ", ")
        } else if count == 0 {
            toolsPart = "no tools named"
        } else {
            toolsPart = count == 1 ? "1 tool found" : "all \(count) tools found"
        }
        let runPart: String
        switch runStatus {
        case .succeeded: runPart = "the run succeeded"
        case .failed: runPart = "the run failed (exit \(runExitCode.map(String.init) ?? "?"))"
        case .timedOut: runPart = "the run timed out"
        case .cancelled: runPart = "the run was cancelled"
        case .skipped: runPart = "the run was skipped"
        case .running: runPart = "the run is still going"
        case .missed: runPart = "the run was missed"
        }
        return "\(toolsPart) · \(runPart)"
    }

    /// The report with the log cut to its tail, for a sheet or a JSON document.
    func tailed(_ log: String, lines: Int = 60) -> TaskCheckReport {
        var copy = self
        let all = log.split(separator: "\n", omittingEmptySubsequences: false)
        copy.logTail = all.suffix(lines).joined(separator: "\n").trimmingCharacters(in: .newlines)
        if all.count > lines { copy.logTail = "…\n" + copy.logTail }
        return copy
    }
}
