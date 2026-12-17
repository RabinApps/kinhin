import SwiftUI

/// The Fleet tab's "Queue ETA" card (`design/kinhin-app.fig`: Fleet page, under the status block).
struct FleetETACard: View {
    let info: FleetETACardInfo

    var body: some View {
        Card(
            title: Text("Queue ETA"), subtitle: Text(verbatim: info.subtitle), layout: .fill,
            trailing: { FleetETAHelp() }
        ) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let headline = info.headline {
                    Text(verbatim: headline)
                        .typeStyle(.body)
                        .fontWeight(.medium)
                }
                if let hint = info.hint {
                    HintText(verbatim: hint)
                }
                if let confidence = info.confidence {
                    Text(verbatim: confidence)
                        .typeStyle(.caption)
                        .foregroundStyle(.secondary)
                }
                if let body = info.body {
                    Text(verbatim: body)
                        .typeStyle(.body)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier("fleet-eta-card")
    }
}
