import SwiftUI

/// Diagnostics → Isolation: the isolation posture, one row per check.
struct IsolationPaneView: View {
    let model: DiagnosticsModel

    var body: some View {
        ScrollView {
            Card(
                title: Text("Isolation posture"), subtitle: Text(verbatim: model.status), layout: .fill,
                trailing: {
                    Button("Re-check") { Task { await model.load() } }
                        .controlSize(.small)
                        .disabled(model.isChecking)
                },
                content: {
                    VStack(spacing: Spacing.sm) {
                        ForEach(model.isolationRows) { DiagnosticsRow(row: $0) }
                    }
                }
            )
            .padding(.bottom, Spacing.md)
        }
    }
}
