import Foundation
import KinhinKit

/// The Fleet tab's Queued work card: the waiting jobs as rows, the subtitle, and Run next / Clear.
extension FleetModel {
    /// One waiting job in the first-in, first-out line.
    struct QueueRow: Identifiable, Equatable {
        let position: Int
        let title: String
        let detail: String
        /// The queued job's key for Run next / Clear; nil from a daemon predating pins (no buttons then).
        var entryID: String?
        var pinned = false
        /// The runtime the job routes to ("macOS (Tart)"); nil when the daemon does not say.
        var runtime: String?
        /// A pinned job's place among the pinned jobs, 1-based (▲1, ▲2): the order their runtimes get the next VM.
        var pinPlace: Int?
        /// "≈ 1m 18s left" from the ETA store; nil when no estimate is ready.
        var eta: String? = nil
        /// Unique per job: a pinned job and the job renumbered into its old place share a displayed position.
        var id: String { entryID ?? "#\(position)" }
    }

    /// How many waiting jobs the card lists; the rest are counted.
    static let queueRowsShown = 8

    /// The head of the queue, oldest created first: "#1 build — acme/api" with the forge and how long it has waited.
    var queueRows: [QueueRow] {
        let jobs = status?.queuedJobs ?? []
        // A pinned job leaves the first-in, first-out line, so the jobs behind it move up one place.
        let pinnedPlaces = jobs.filter { $0.pinned == true }.compactMap(\.position)
        let estimates = Dictionary(
            (controller.etaStatus?.queueClear?.jobEstimates ?? []).compactMap { estimate in
                estimate.id.map { ($0, estimate) }
            }, uniquingKeysWith: { first, _ in first })
        var pinCount = 0
        return jobs.prefix(Self.queueRowsShown).enumerated().map { index, job in
            let title = job.repo.map { "\(job.name) — \($0)" } ?? job.name
            let waited = job.enqueuedAt.map {
                Self.waitFormatter.localizedString(for: $0, relativeTo: Date())
            }
            let eta = job.id.flatMap { estimates[$0]?.estimatedFinishSeconds }.map(ETAFormat.remaining)
            let place = job.position ?? index + 1
            if job.pinned == true { pinCount += 1 }
            return QueueRow(
                position: job.pinned == true ? place : place - pinnedPlaces.filter { $0 < place }.count, title: title,
                detail: [job.forge, waited].compactMap { $0 }.joined(separator: " · "), entryID: job.id,
                pinned: job.pinned == true,
                runtime: job.pool.flatMap(RuntimeID.init(rawValue:)).map(RuntimesModel.cardTitle),
                pinPlace: job.pinned == true ? pinCount : nil, eta: eta)
        }
    }

    /// Waiting jobs beyond the rows shown. Counted from the per-forge totals: the status lists at most
    /// `FleetStatus.queuedJobsLimit` jobs, so the list alone undercounts a long queue.
    var queueOverflow: Int {
        let waiting = status?.queueByForge?.values.reduce(0, +) ?? status?.queuedJobs?.count ?? 0
        return max(0, waiting - Self.queueRowsShown)
    }

    /// "Oldest first · 1 pinned · 5 queued": the card's subtitle.
    var queueSubtitle: String {
        let total = status?.queueByForge?.values.reduce(0, +) ?? status?.queuedJobs?.count ?? 0
        guard total > 0 else {
            return String(localized: "Oldest first", bundle: .l10n, comment: "Queued work subtitle with no jobs")
        }
        let pinned = status?.queuedJobs?.filter { $0.pinned == true }.count ?? 0
        if pinned > 0 {
            return String(
                localized: "Oldest first · \(pinned) pinned · \(total) queued", bundle: .l10n,
                comment: "Queued work subtitle: jobs pinned to run next, then the total waiting")
        }
        return String(
            localized: "Oldest first · \(total) queued", bundle: .l10n,
            comment: "Queued work subtitle: the total waiting")
    }

    var hasPinnedJob: Bool { status?.queuedJobs?.contains { $0.pinned == true } ?? false }

    /// "Run next": the next VM starts for this job's runtime. The forge still picks which job a runner takes.
    func runNext(_ row: QueueRow) { setPin(row, pinned: true) }

    func clearPin(_ row: QueueRow) { setPin(row, pinned: false) }

    /// How many jobs are pinned (all of them, not only the rows shown).
    var pinCount: Int { status?.queuedJobs?.filter { $0.pinned == true }.count ?? 0 }

    /// Drag and drop: put the job `entryID` (pinned or not) at `row`'s place among the pinned jobs. Dropping an
    /// unpinned job there pins it; dropping a pinned one reorders. The pinned jobs' order is the order their
    /// runtimes get the next VM, so this sets priority, not the forge's queue order.
    func drop(entryID dragged: String, onto row: QueueRow) {
        guard let place = row.pinPlace, dragged != row.entryID,
            let job = status?.queuedJobs?.first(where: { $0.id == dragged })
        else { return }
        let title = job.repo.map { "\(job.name) — \($0)" } ?? job.name
        setPin(id: dragged, title: title, pinned: true, at: place - 1)
    }

    /// Keyboard and VoiceOver alternative to dragging: move a pinned job one place up (`-1`) or down (`+1`).
    func movePin(_ row: QueueRow, by delta: Int) {
        guard let entryID = row.entryID, let place = row.pinPlace else { return }
        let target = place - 1 + delta
        guard (0..<pinCount).contains(target) else { return }
        setPin(id: entryID, title: row.title, pinned: true, at: target)
    }

    private func setPin(_ row: QueueRow, pinned: Bool) {
        guard let entryID = row.entryID else { return }
        setPin(id: entryID, title: row.title, pinned: pinned, at: nil)
    }

    private func setPin(id entryID: String, title: String, pinned: Bool, at index: Int?) {
        queueNote = nil
        Task { @MainActor in
            do {
                try await controller.pinQueuedJob(id: entryID, pinned: pinned, at: index)
            } catch {
                if let engine = error as? EngineError, case .unknownQueuedJob = engine {
                    queueNote = String(
                        localized: "Couldn't pin \(title) — it is no longer queued.", bundle: .l10n,
                        comment: "Queued work: the job left the queue before it could be pinned")
                } else {
                    queueNote = error.localizedDescription
                }
            }
        }
    }

    static let waitFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()
}
