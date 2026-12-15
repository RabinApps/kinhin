import KinhinKit
import SwiftUI

/// The Fleet page's Kinhin Relay card (design: Fleet · relay waiting and jobs / paused / quiet): whether the relay is
/// connected, how many jobs wait for a slot here (with a shortcut to raise capacity) and how many went elsewhere.
struct RelayFleetCard: View {
    let status: RelayAccountStatus
    let server: String
    var onRaiseCapacity: () -> Void

    var body: some View {
        Card(title: Text("Kinhin Relay"), subtitle: Text(verbatim: server), layout: .fill) {
            if status.paused {
                Banner(verbatim: pausedText, kind: .warn)
                HintText("Jobs already running here finish first.")
            } else if let error = status.error {
                StatusText(verbatim: error, style: .error)
            } else if !status.connected {
                StatusText(text: "Connecting…")
            } else if status.waiting == 0, status.spilledLastHour == 0 {
                StatusText(text: "Connected. No jobs are waiting for this Mac.", style: .ok)
            } else {
                StatusText(text: "Connected.", style: .ok)
                if status.waiting > 0 { waitingRow }
                if status.spilledLastHour > 0 { spilledRow }
            }
        }
        .accessibilityIdentifier("fleet-relay-card")
    }

    private var pausedText: String {
        if let by = status.pausedBy, !by.isEmpty {
            return String(
                localized: "The relay paused jobs for this Mac: Paused by \(by).", bundle: .l10n,
                comment: "Fleet relay card when the relay paused this Mac; %@ is who paused it")
        }
        return String(
            localized: "The relay paused jobs for this Mac.", bundle: .l10n,
            comment: "Fleet relay card when the relay paused this Mac")
    }

    private var waitingRow: some View {
        row {
            Text(
                verbatim: String(
                    localized: "\(status.waiting) jobs are waiting for a free slot on this Mac", bundle: .l10n,
                    comment: "Fleet relay card row; plural by the number of waiting jobs")
            )
            .typeStyle(.body)
            if let since = status.oldestWaitingSince {
                HintText(
                    verbatim: String(
                        localized: "The oldest has waited \(Self.age(since)).", bundle: .l10n,
                        comment: "Fleet relay card; %@ is how long, like “4 minutes”"))
            }
        } trailing: {
            Button("Raise capacity…", action: onRaiseCapacity)
                .controlSize(.small)
                .accessibilityIdentifier("fleet-relay-raise-capacity")
        }
    }

    private var spilledRow: some View {
        row {
            Text(
                verbatim: String(
                    localized: "\(status.spilledLastHour) jobs went to another provider", bundle: .l10n,
                    comment: "Fleet relay card row; plural by the number of jobs that went elsewhere")
            )
            .typeStyle(.body)
            HintText("This Mac was full when they arrived.")
        } trailing: {
            EmptyView()
        }
    }

    private func row(@ViewBuilder _ left: () -> some View, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) { left() }
            Spacer(minLength: Spacing.md)
            trailing()
        }
        .padding(.horizontal, Spacing.md - 2)
        .padding(.vertical, Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
        .accessibilityElement(children: .contain)
    }

    static func age(_ since: Date, now: Date = Date()) -> String {
        let seconds = max(60, now.timeIntervalSince(since))
        return Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes], width: .wide, maximumUnitCount: 1))
    }
}

/// The Relay jobs card (design: Fleet · relay waiting and jobs, the empty and error variants): this week's jobs on
/// this Mac, running first, each with its result and a View job button when the relay gave a link.
struct RelayJobsCard: View {
    let model: RelayAccountModel

    var body: some View {
        Card(title: Text("Relay jobs"), subtitle: Text(verbatim: subtitle), layout: .fill) {
            if let error = model.jobsError {
                StatusText(verbatim: error, style: .warn)
            }
            if let jobs = model.jobs, !jobs.entries.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(jobs.entries.prefix(20)) { job in jobRow(job) }
                }
                StatusText(text: "The relay keeps a week of jobs. Older ones are on its dashboard.")
            } else if model.jobsError == nil {
                StatusText(text: "No relay jobs have run on this Mac this week.")
            }
        }
        .task(id: model.account?.name) {
            await model.refreshJobs()
            // Refresh while the card is on screen; the task ends when it leaves.
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                await model.refreshJobs()
            }
        }
        .accessibilityIdentifier("fleet-relay-jobs")
    }

    private var subtitle: String {
        guard let jobs = model.jobs, !jobs.entries.isEmpty else {
            return String(localized: "This week", bundle: .l10n, comment: "Relay jobs card subtitle")
        }
        return String(
            localized: "This week · \(jobs.runningCount) running · \(jobs.finishedCount) finished", bundle: .l10n,
            comment: "Relay jobs card subtitle; the counts of running and finished jobs")
    }

    private func jobRow(_ job: RelayJobList.Entry) -> some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: job.workflow.map { "\($0) › \(job.name)" } ?? job.name).typeStyle(.body)
                HintText(verbatim: job.repo)
            }
            Spacer(minLength: Spacing.md)
            stateChip(job.state)
            if let duration = timing(job) {
                Text(verbatim: duration).typeStyle(.caption).foregroundStyle(.secondary)
            }
            if let url = job.url {
                Button("View job") { model.openURL(url) }
                    .controlSize(.small)
                    .accessibilityLabel("View job \(job.name)")
            }
        }
        .padding(.horizontal, Spacing.md - 2)
        .padding(.vertical, Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func stateChip(_ state: RelayJobList.State) -> some View {
        switch state {
        case .waiting: Chip("Waiting", tone: .neutral)
        case .running: Chip("Running", tone: .accent)
        case .succeeded: Chip("Succeeded", tone: .ok)
        case .failed: Chip("Failed", tone: .error)
        case .cancelled: Chip("Cancelled", tone: .neutral)
        case .other(let word): Chip(verbatim: word, tone: .neutral)
        }
    }

    private func timing(_ job: RelayJobList.Entry) -> String? {
        guard let duration = job.duration() else { return nil }
        let text = Duration.seconds(duration).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))
        if job.state == .running {
            return String(
                localized: "started \(text) ago", bundle: .l10n, comment: "Relay jobs row; %@ is how long ago")
        }
        return text
    }
}
