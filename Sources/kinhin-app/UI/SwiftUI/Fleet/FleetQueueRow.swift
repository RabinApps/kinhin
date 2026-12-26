import KinhinKit
import SwiftUI

/// One waiting job in the Queued work card. A pinned job shows a drag handle and its place (▲1, ▲2): drag it onto
/// another pinned row to reorder, or drop an unpinned job there to pin it at that place. Move up and Move down
/// (the context menu and the VoiceOver actions) do the same without a pointer. The order sets which runtime gets
/// the next VM first; the forge still picks which job a runner takes.
struct FleetQueueRow: View {
    let model: FleetModel
    let row: FleetModel.QueueRow
    /// Two lines, for a list too narrow to hold a row on one.
    var stacked = false
    @State private var isDropTarget = false

    var body: some View {
        VStack(spacing: Spacing.xs) {
            if isDropTarget {
                RoundedRectangle(cornerRadius: Radius.xs).fill(Palette.accent).frame(height: 3)
                    .accessibilityHidden(true)
            }
            content
        }
        .modifier(PinDrag(model: model, row: row, isDropTarget: $isDropTarget))
    }

    private var content: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: Spacing.xs + 2) {
                    HStack(spacing: Spacing.sm) {
                        lead
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: Spacing.sm) {
                        chips
                        detail
                        Spacer(minLength: Spacing.md)
                        action
                    }
                }
            } else {
                HStack(spacing: Spacing.sm) {
                    lead
                    Spacer(minLength: Spacing.md)
                    chips
                    detail
                    action
                }
            }
        }
        .controlSize(.small)
        .padding(.horizontal, Spacing.md - 2)
        .padding(.vertical, Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Radius.md).fill(row.pinned ? Palette.accent.opacity(0.1) : Palette.grouped)
        )
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var lead: some View {
        // The same width on every row, so titles line up whether or not a row has the drag handle.
        Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).opacity(row.pinned ? 1 : 0)
            .frame(width: Spacing.lg - 2).accessibilityHidden(true)
        Text(verbatim: place).typeStyle(.caption)
            .foregroundStyle(row.pinned ? Palette.accentText : Palette.secondaryText)
            .frame(minWidth: 28, alignment: .leading)
        Text(verbatim: row.title).typeStyle(.body).lineLimit(1).truncationMode(.middle)
        if let eta = row.eta {
            Text(verbatim: eta).typeStyle(.caption).foregroundStyle(.secondary).fixedSize()
        }
    }

    @ViewBuilder private var chips: some View {
        if row.pinned { Chip("Next", tone: .accent, solid: true) }
        if let runtime = row.runtime { Chip(verbatim: runtime, tone: .accent) }
    }

    private var detail: some View {
        Text(verbatim: row.detail).typeStyle(.caption).foregroundStyle(.secondary).lineLimit(1)
    }

    @ViewBuilder private var action: some View {
        if row.entryID != nil {
            if row.pinned {
                Button("Clear") { model.clearPin(row) }
                    .fixedSize()
                    .accessibilityLabel("Clear run next on \(row.title)")
            } else {
                Button("Run next") { model.runNext(row) }
                    .fixedSize()
                    .accessibilityLabel("Run \(row.title) next")
            }
        }
    }

    /// "▲" for a lone pin, "▲1", "▲2" when several are ordered, "#3" for the others.
    private var place: String {
        guard row.pinned else { return "#\(row.position)" }
        return model.pinCount > 1 ? "▲\(row.pinPlace ?? 1)" : "▲"
    }
}

/// Drag source and drop target for the pinned rows, and the keyboard alternative.
private struct PinDrag: ViewModifier {
    let model: FleetModel
    let row: FleetModel.QueueRow
    @Binding var isDropTarget: Bool

    func body(content: Content) -> some View {
        if row.pinned, let entryID = row.entryID {
            content
                .draggable(entryID)
                .dropDestination(for: String.self) { items, _ in
                    guard let dragged = items.first else { return false }
                    model.drop(entryID: dragged, onto: row)
                    return true
                } isTargeted: {
                    isDropTarget = $0
                }
                .contextMenu { moves }
                .accessibilityAction(named: Text("Move up")) { model.movePin(row, by: -1) }
                .accessibilityAction(named: Text("Move down")) { model.movePin(row, by: 1) }
        } else {
            content
        }
    }

    @ViewBuilder private var moves: some View {
        Button("Move up") { model.movePin(row, by: -1) }
            .disabled((row.pinPlace ?? 1) <= 1)
        Button("Move down") { model.movePin(row, by: 1) }
            .disabled((row.pinPlace ?? 1) >= model.pinCount)
    }
}
