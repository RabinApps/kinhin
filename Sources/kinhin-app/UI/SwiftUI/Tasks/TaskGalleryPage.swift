import KinhinKit
import SwiftUI

/// The task gallery page (`design/exports/task-gallery.png`), opened from the Tasks page. Customize one to open the
/// New Task sheet with its inputs filled in; nothing is added until that sheet's Add Task.
struct TaskGalleryPage: View {
    @Environment(\.isCompactWindow) private var isCompact
    let customize: (TaskTemplate) -> Void
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button(action: back) { Label("Tasks", systemImage: "chevron.left") }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("task-gallery-back")
                Text("Task gallery").typeStyle(.display).accessibilityAddTraits(.isHeader)
                HintText(
                    "Ready-made tasks. Customize one, then add it to your setup. Add the same one again with a new name."
                )
            }
            ScrollView {
                columns
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.bottom, Spacing.md)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Regular width fills two columns top to bottom, as the design does; compact width is one column.
    @ViewBuilder
    private var columns: some View {
        let indexed = Array(TaskTemplateCatalog.all.enumerated())
        if isCompact {
            VStack(alignment: .leading, spacing: Spacing.md) { ForEach(indexed, id: \.offset) { card($0.element) } }
        } else {
            HStack(alignment: .top, spacing: Spacing.md) {
                VStack(spacing: Spacing.md) {
                    ForEach(indexed.filter { $0.offset.isMultiple(of: 2) }, id: \.offset) { card($0.element) }
                }
                VStack(spacing: Spacing.md) {
                    ForEach(indexed.filter { !$0.offset.isMultiple(of: 2) }, id: \.offset) { card($0.element) }
                }
            }
        }
    }

    private func card(_ template: TaskTemplate) -> some View {
        TaskGalleryCard(template: template, customize: { customize(template) })
    }
}

/// One template: its name, what it does, how it runs, and when by default.
private struct TaskGalleryCard: View {
    let template: TaskTemplate
    let customize: () -> Void

    var body: some View {
        let draft = template.draft()
        let sandboxed = draft.runtime == TaskRuntimeKind.sandboxed.rawValue
        Card(title: Text(verbatim: template.name), layout: .fill) {
            Text(verbatim: template.purpose)
                .typeStyle(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.xs) {
                chip(sandboxed ? "Sandboxed" : "VM")
                chip(template.schedule)
                Spacer(minLength: 0)
                Button("Customize…", action: customize)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("task-gallery-customize-\(template.id)")
            }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(verbatim: text)
            .typeStyle(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, 2)
            .background(Color.secondary.opacity(0.15), in: Capsule())
    }
}
