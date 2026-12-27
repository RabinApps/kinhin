import KinhinKit
import SwiftUI

/// The Fleet page (`design/exports/fleet.png`): the header (state chip, engine mode, Start / Stop / Pause / Resume),
/// the banners, the status block, one card per runtime with its instances, the current jobs and the queued-work
/// controls. The header stays put; everything under it scrolls. State lives in `FleetModel`.
struct FleetView: View {
    let model: FleetModel
    let relay: RelayAccountModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    ForEach(model.bannerRows) { row in banner(row) }
                    if model.showsOnlyNote {
                        pageNoteCard
                    } else {
                        if let note = model.pausedAutoResumeNote { HintText(verbatim: note) }
                        if model.showsStatusBlock { statusBlock }
                        if let eta = model.etaCard { FleetETACard(info: eta) }
                        if let notice = model.imageNotice {
                            HintText(verbatim: notice)
                                .accessibilityIdentifier("image-notice")
                        }
                        if let stopped = model.stoppedNote { noteCard(stopped) }
                        FleetDiagramView(
                            model: model.diagram,
                            placeholder: model.diagramPlaceholder,
                            onOpenPipeline: { model.pipelineClicked($0) },
                            onDelete: { model.deleteClicked($0) }
                        )
                        if model.status?.running == true {
                            currentJobs
                            queuedWork
                        }
                        relayCards
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Spacing.md)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Header

    private var header: some View {
        Reflow { stacked in
            if stacked {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    title
                    HStack(spacing: Spacing.sm) {
                        chips
                        Spacer(minLength: Spacing.md)
                        controls
                    }
                }
            } else {
                HStack(spacing: Spacing.sm) {
                    title
                    chips
                    Spacer(minLength: Spacing.md)
                    controls
                }
            }
        }
    }

    private var title: some View {
        Text("Fleet")
            .typeStyle(.display)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var chips: some View {
        let chip = model.stateChip
        Chip(verbatim: chip.text, tone: chip.tone)
            .accessibilityIdentifier("fleet-state-chip")
        Chip(verbatim: model.fleetModeBadge ?? "—", tone: .neutral)
            .accessibilityIdentifier("fleet-mode-badge")
    }

    /// Only the actions that apply (`FleetControls`): Start when stopped; Stop and Pause/Resume when running. While a
    /// start/stop is in flight its button shows progress and every fleet control disables.
    private var controls: some View {
        let controls = model.controls
        return HStack(spacing: Spacing.sm) {
            if controls.isVisible(.pauseResume) {
                controlButton(.pauseResume, controls, prominent: controls.isResume) { model.togglePause() }
            }
            if controls.isVisible(.stop) { controlButton(.stop, controls) { model.stopClicked() } }
            if controls.isVisible(.start) { controlButton(.start, controls, prominent: true) { model.startClicked() } }
        }
        .fixedSize()
    }

    private func controlButton(
        _ control: FleetControls.Control, _ controls: FleetControls, prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let title =
            control == .start && model.presenter.state == .needsSetup
            ? String(localized: "Set up…", bundle: .l10n, comment: "Fleet button that opens first-run setup")
            : controls.title(control)
        let button = Button(action: action) {
            HStack(spacing: Spacing.xs) {
                if controls.showsProgress(control) {
                    ProgressView().controlSize(.small).accessibilityLabel("Working")
                }
                Text(verbatim: title)
            }
        }
        .disabled(!controls.isEnabled(control))
        .accessibilityLabel(controls.accessibilityLabel(control))
        return Group {
            if prominent { button.buttonStyle(.borderedProminent) } else { button }
        }
    }

    // MARK: - Banners and status

    private func banner(_ row: FleetModel.BannerRow) -> some View {
        Group {
            if row.kind == .diskPressure {
                Banner(verbatim: row.text, kind: row.banner)
                    .action("Dismiss", label: "Dismiss the disk pressure warning") { model.dismissDiskPressureNotice() }
                    .accessibilityIdentifier("disk-pressure-banner")
            } else {
                Banner(verbatim: row.text, kind: row.banner)
            }
        }
    }

    private var statusBlock: some View {
        let lines = model.statusLines
        return Card(layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let headline = lines.first {
                    Text(verbatim: headline).typeStyle(.emphasis)
                }
                ForEach(Array(lines.dropFirst().enumerated()), id: \.offset) { _, line in
                    HintText(verbatim: line)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier("fleet-status-card")
    }

    private var pageNoteCard: some View {
        Group {
            if let note = model.pageNote { noteCard(note) }
        }
    }

    private func noteCard(_ text: String) -> some View {
        Card(layout: .fill) { StatusText(verbatim: text) }
            .accessibilityIdentifier("fleet-note-card")
    }

    // MARK: - Kinhin Relay

    /// The Relay card per account while the fleet reports one, and the Jobs card whenever an account exists.
    @ViewBuilder private var relayCards: some View {
        ForEach(model.status?.relay ?? [], id: \.account) { status in
            RelayFleetCard(status: status, server: relay.serverLabel, onRaiseCapacity: model.onRaiseCapacity)
        }
        if relay.isSignedIn { RelayJobsCard(model: relay) }
    }

    // MARK: - Current jobs

    private var currentJobs: some View {
        Card(title: "Current jobs", layout: .fill) {
            if model.working.isEmpty {
                StatusText(text: "No jobs running.")
            } else {
                Reflow { stacked in
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        ForEach(model.working, id: \.id) { jobRow($0, stacked: stacked) }
                    }
                }
            }
        }
        .accessibilityIdentifier("fleet-current-jobs")
    }

    private func jobRow(_ row: FleetModel.JobRow, stacked: Bool) -> some View {
        let location = Text(verbatim: model.jobLocation(for: row))
            .typeStyle(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        // Every row is a busy VM, and a busy VM always opens its pipeline.
        let view = Button("View job") { model.pipelineClicked(row.vmID) }
            .controlSize(.small)
            .accessibilityLabel("View job \(model.jobTitle(for: row))")
        return Group {
            if stacked {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    jobTitleLine(row)
                    HStack(spacing: Spacing.sm) {
                        location
                        Spacer(minLength: Spacing.md)
                        view
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: Spacing.sm) {
                    jobTitleLine(row)
                    Spacer(minLength: Spacing.md)
                    location
                    view
                }
            }
        }
        .padding(.horizontal, Spacing.md - 2)
        .padding(.vertical, Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
        .accessibilityElement(children: .contain)
    }

    /// The job title with its ETA on the same line, when an estimate is ready.
    private func jobTitleLine(_ row: FleetModel.JobRow) -> some View {
        HStack(spacing: Spacing.sm) {
            Text(verbatim: model.jobTitle(for: row))
                .typeStyle(.body)
                .lineLimit(1)
                .truncationMode(.middle)
            if let eta = row.eta {
                Text(verbatim: eta)
                    .typeStyle(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
    }

    // MARK: - Queued work

    private var queuedWork: some View {
        Card(title: Text("Queued work"), subtitle: Text(verbatim: model.queueSubtitle), layout: .fill) {
            if model.isDaemonMode {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    queueSummaryLine
                    queueList
                    StatusText(
                        text:
                            "Requeue and Skip need forge access, which the daemon does not give the app. Use kinhin requeue or kinhin skip, or switch to the in-process engine.",
                        style: .warn)
                }
            } else if model.forgeRows.isEmpty {
                if model.queueRows.isEmpty {
                    StatusText(text: "No forges attached — queue will always be empty.")
                } else {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        queueSummaryLine
                        queueList
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    queueSummaryLine
                    queueList
                    ForEach(model.forgeRows) { forgeRow($0) }
                }
            }
        }
        .accessibilityIdentifier("fleet-queued-work")
    }

    /// The count line, only when there is no list (a daemon that predates the job list); the subtitle carries it
    /// otherwise.
    @ViewBuilder private var queueSummaryLine: some View {
        if model.queueRows.isEmpty { Text(verbatim: model.queueSummary).typeStyle(.emphasis) }
    }

    /// The waiting jobs, oldest first (first in, first out).
    @ViewBuilder
    private var queueList: some View {
        Reflow { stacked in
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(model.queueRows) { FleetQueueRow(model: model, row: $0, stacked: stacked) }
            }
        }
        if model.queueOverflow > 0 {
            Text("… and \(model.queueOverflow) more").typeStyle(.caption).foregroundStyle(.secondary)
        }
        if let note = model.queueNote { StatusText(verbatim: note, style: .warn) }
        if model.pinCount > 1 {
            StatusText(
                text:
                    "Drag pinned jobs to set which runtime gets priority for the next free VM. The forge still picks which job a runner takes."
            )
        } else if model.hasPinnedJob {
            StatusText(
                text:
                    "Pinned jobs get priority for the next free VM slot when their runtime can take one. The forge still picks which job a runner takes."
            )
        }
    }

    private func forgeRow(_ row: FleetModel.ForgeRow) -> some View {
        HStack(spacing: Spacing.sm) {
            Text(verbatim: row.label).typeStyle(.body)
            Spacer(minLength: Spacing.md)
            Button("Requeue") { model.requeue(row) }
                .disabled(model.isBusy)
                .accessibilityLabel("Requeue queued jobs on \(row.label)")
            Button("Skip") { model.skip(row) }
                .disabled(model.isBusy)
                .accessibilityLabel("Skip queued jobs on \(row.label)")
        }
        .controlSize(.small)
        .padding(.horizontal, Spacing.md - 2)
        .padding(.vertical, Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
    }
}
