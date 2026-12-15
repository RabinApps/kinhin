import Foundation
import KinhinKit

/// Localized text for `TaskCheckReport`: the one-line summary and each tool's probe state.
enum TaskCheckText {
    static func summary(for report: TaskCheckReport) -> String {
        var parts: [String] = []
        if !report.missing.isEmpty {
            parts.append(
                String(
                    localized: "missing \(report.missing.joined(separator: ", "))", bundle: .l10n,
                    comment: "Task check summary: %@ is a list of missing tool commands"))
        }
        if !report.notProbed.isEmpty {
            let count = report.notProbed.count
            parts.append(
                String(
                    localized: "\(count) tools not probed", bundle: .l10n,
                    comment:
                        "Task check summary; plural by number of tools; %lld is how many tools were not probed before the run ended"
                ))
        }
        let toolsPart: String
        if !parts.isEmpty {
            toolsPart = parts.joined(separator: ", ")
        } else if report.tools.isEmpty {
            toolsPart = String(
                localized: "no tools named", bundle: .l10n,
                comment: "Task check summary: the task names no tools to probe")
        } else if report.tools.count == 1 {
            toolsPart = String(
                localized: "1 tool found", bundle: .l10n,
                comment: "Task check summary: the one tool the task names was found")
        } else {
            let count = report.tools.count
            toolsPart = String(
                localized: "all \(count) tools found", bundle: .l10n,
                comment: "Task check summary; plural by number of tools; %lld is how many tools were found")
        }
        let runPart: String
        switch report.runStatus {
        case .succeeded:
            runPart = String(
                localized: "the run succeeded", bundle: .l10n,
                comment: "Task check summary: the check's test run succeeded")
        case .failed:
            let exitText = report.runExitCode.map(String.init) ?? "?"
            runPart = String(
                localized: "the run failed (exit \(exitText))", bundle: .l10n,
                comment: "Task check summary: %@ is the exit code, or ? when unknown")
        case .timedOut:
            runPart = String(
                localized: "the run timed out", bundle: .l10n,
                comment: "Task check summary: the check's test run timed out")
        case .cancelled:
            runPart = String(
                localized: "the run was cancelled", bundle: .l10n,
                comment: "Task check summary: the check's test run was cancelled")
        case .skipped:
            runPart = String(
                localized: "the run was skipped", bundle: .l10n,
                comment: "Task check summary: the check's test run was skipped")
        case .running:
            runPart = String(
                localized: "the run is still going", bundle: .l10n,
                comment: "Task check summary: the check's test run is still going")
        case .missed:
            runPart = String(
                localized: "the run was missed", bundle: .l10n,
                comment: "Task check summary: the check's test run was missed")
        }
        return String(
            localized: "\(toolsPart) · \(runPart)", bundle: .l10n,
            comment: "Task check summary: %@ is the tools result; the last %@ is the run result")
    }

    static func toolState(_ state: TaskCheckReport.ToolState) -> String {
        switch state {
        case .found:
            return String(
                localized: "found", bundle: .l10n,
                comment: "Task check tool state: the probe found the command")
        case .missing:
            return String(
                localized: "missing", bundle: .l10n,
                comment: "Task check tool state: the probe did not find the command")
        case .unknown:
            return String(
                localized: "unknown", bundle: .l10n,
                comment: "Task check tool state: the run ended before the probe reported this tool")
        }
    }
}
