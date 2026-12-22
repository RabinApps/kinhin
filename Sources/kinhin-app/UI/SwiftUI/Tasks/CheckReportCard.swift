import KinhinKit
import SwiftUI

/// What a check found, shared by the New task sheet and the task's page: one row per tool, the run's result, and the
/// tail of the log when the run failed.
struct CheckReportCard: View {
    let report: TaskCheckReport
    /// The note beside the summary: the run's result in the sheet, when it was checked on the task's page.
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                Chip(verbatim: TaskCheckText.summary(for: report), tone: report.succeeded ? .ok : .error, wraps: true)
                Spacer(minLength: 0)
                // The note is one short word or a date: it keeps one line, so the chip gets the rest of the width.
                HintText(verbatim: note).fixedSize(horizontal: true, vertical: false)
            }
            ForEach(report.tools) { tool in
                InsetRow(
                    content: { RowLabel(verbatim: tool.command) },
                    trailing: {
                        HStack(spacing: Spacing.sm) {
                            if let version = tool.version {
                                Text(verbatim: version).typeStyle(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Chip(verbatim: TaskCheckText.toolState(tool.state), tone: Self.tone(tool.state))
                        }
                    })
            }
            if !report.succeeded, !report.logTail.isEmpty { logTail }
        }
    }

    /// The end of the run's log, in a monospaced box, always left to right.
    private var logTail: some View {
        Text(verbatim: report.logTail)
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.sm)
            .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
    }

    private static func tone(_ state: TaskCheckReport.ToolState) -> Chip.Tone {
        switch state {
        case .found: return .ok
        case .missing: return .error
        case .unknown: return .warn
        }
    }
}
