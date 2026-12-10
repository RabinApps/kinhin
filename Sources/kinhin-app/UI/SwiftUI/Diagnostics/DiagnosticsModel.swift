import Foundation
import KinhinKit
import Observation

/// State behind the Diagnostics sheet: the doctor report flattened into
/// display rows. Kept separate from the view so tests can pin the report
/// layout without loading any UI.
@MainActor
@Observable
final class DiagnosticsModel {
    struct Row: Identifiable, Equatable {
        let title: String
        let detail: String
        let ok: Bool
        /// Advisory caveat rendered under the detail (the drift warning);
        /// the dot still reflects `ok`, which stays true for a usable
        /// but non-reproducible base image.
        var warning: String? = nil
        var id: String { title }
    }

    fileprivate(set) var rows: [Row] = []
    /// The fleet's current image-bake notice, when one is showing.
    @ObservationIgnored var fleetImageNotice: () -> String? = { nil }
    var status = String(
        localized: "Probing this Mac…", bundle: .l10n, comment: "Diagnostics sheet status while probing")

    /// The app's fleet: the healing section reads its polled status and acts
    /// through it. Nil (no section) until the window wires it.
    @ObservationIgnored weak var fleet: FleetController?
    /// Healing events with an approve or dismiss in flight: their buttons disable.
    private(set) var busyHealingIDs: Set<String> = []

    /// Runs the doctor probe set (the same builder `kinhin doctor --json`
    /// uses) and renders the result. Injectable so tests can render a
    /// fixture report instead of subprocess-probing the host.
    @ObservationIgnored var loadReport: () async -> DoctorReport = { await DoctorReportBuilder().build() }

    /// A probe is running: the Re-check button disables.
    private(set) var isChecking = false

    /// A Keychain repair is running: its button disables.
    private(set) var isRepairing = false
    /// The outcome of the last repair, shown under the button.
    private(set) var repairResult: String? = nil

    /// Repairs this build's Keychain access. Injectable so tests never touch
    /// the real Keychain or spawn a helper process.
    @ObservationIgnored var repairKeychainAccessImpl: @Sendable () async -> String = {
        await DiagnosticsModel.defaultRepairKeychainAccess()
    }

    func repairKeychainAccess() async {
        guard !isRepairing else { return }
        isRepairing = true
        repairResult = String(
            localized: "Restoring Keychain access…", bundle: .l10n,
            comment: "Diagnostics Keychain repair status while running")
        let impl = repairKeychainAccessImpl
        let result = await Task.detached { await impl() }.value
        repairResult = result
        isRepairing = false
    }

    func load() async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        status = String(
            localized: "Probing this Mac…", bundle: .l10n, comment: "Diagnostics sheet status while probing")
        render(await loadReport())
        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        status = String(
            localized: "Checked \(stamp)", bundle: .l10n,
            comment: "Diagnostics sheet status; %@ is the localized time of day")
    }

    func render(_ report: DoctorReport) {
        var rows: [Row] = []

        rows.append(
            Row(
                title: String(localized: "Host", bundle: .l10n, comment: "Diagnostics row title"),
                detail: report.host.arm64
                    ? String(
                        localized:
                            "\(report.host.logicalCores) cores · \(report.host.memoryGB) GB RAM · \(report.host.freeDiskGB) GB free · Apple silicon",
                        bundle: .l10n,
                        comment: "Diagnostics Host row on Apple silicon; cores, then GB of RAM and free disk")
                    : String(
                        localized:
                            "\(report.host.logicalCores) cores · \(report.host.memoryGB) GB RAM · \(report.host.freeDiskGB) GB free · Intel",
                        bundle: .l10n, comment: "Diagnostics Host row on Intel; cores, then GB of RAM and free disk"),
                ok: true))

        let cltOK = report.clt.ok
        var cltDetail = report.clt.version ?? report.clt.state
        if !cltOK, let fix = report.clt.fixCommand { cltDetail += "\n\(fix)" }
        rows.append(
            Row(
                title: String(localized: "Command Line Tools", bundle: .l10n, comment: "Diagnostics row title"),
                detail: cltDetail, ok: cltOK))

        var tartDetail =
            report.tart.reason
            ?? (report.tart.ok
                ? String(localized: "healthy", bundle: .l10n, comment: "Diagnostics Tart row detail")
                : report.tart.state)
        if !report.tart.repairCommands.isEmpty {
            tartDetail +=
                "\n"
                + String(
                    localized: "Fix: \(report.tart.repairCommands[0])", bundle: .l10n,
                    comment: "Diagnostics Tart row; %@ is a shell command to run")
        }
        rows.append(
            Row(
                title: String(localized: "Tart (macOS VMs)", bundle: .l10n, comment: "Diagnostics row title"),
                detail: tartDetail, ok: report.tart.ok))

        // The configured `base_image:` — only worth a row when the same
        // warning the fleet-start log prints applies (a mutable tag bakes
        // differently every time). Pinned or absent → no row.
        if let base = report.tartBaseImage, let warning = base.warning {
            var detail = "\(base.reference) — \(base.fix ?? "")"
            if detail.hasSuffix(" — ") { detail = String(detail.dropLast(3)) }
            rows.append(
                Row(
                    title: String(localized: "Base image (macOS VMs)", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: detail, ok: base.ok, warning: warning))
        }

        // Containers (only when configured)
        if let container = report.container {
            var detail =
                container.fix
                ?? String(
                    localized: "ready — image \(container.image)", bundle: .l10n,
                    comment: "Diagnostics Apple container row; %@ is an image name")
            if !container.imageFound {
                detail +=
                    "\n"
                    + String(
                        localized: "image \(container.image) not built yet (kinhin image prepare --container)",
                        bundle: .l10n,
                        comment: "Diagnostics Apple container row; %@ is an image name; the command stays verbatim")
            }
            rows.append(
                Row(
                    title: String(
                        localized: "Apple container (Linux)", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: detail, ok: container.ok, warning: container.install?.warning))
        }
        if let docker = report.docker {
            var detail =
                docker.fix
                ?? String(
                    localized: "ready — image \(docker.image)", bundle: .l10n,
                    comment: "Diagnostics Docker row; %@ is an image name")
            if !docker.imageFound {
                detail +=
                    "\n"
                    + String(
                        localized: "image \(docker.image) not built yet (kinhin image prepare --docker)", bundle: .l10n,
                        comment: "Diagnostics Docker row; %@ is an image name; the command stays verbatim")
            }
            if let note = docker.note { detail += "\n\(note)" }
            rows.append(
                Row(
                    title: String(localized: "Docker (Linux)", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: detail, ok: docker.ok))
        } else if let availability = report.dockerAvailability {
            // Not enabled in the config: still say whether it could be.
            let detail: String
            if let reason = availability.reason {
                detail = String(
                    localized: "not supported on this Mac — \(reason)", bundle: .l10n,
                    comment: "Diagnostics Docker row; %@ is the reason")
            } else if availability.installed {
                detail = String(
                    localized: "installed — not enabled for Linux jobs (turn it on in Runtimes)", bundle: .l10n,
                    comment: "Diagnostics Docker row")
            } else {
                detail = String(
                    localized: "not installed — optional, runs Linux jobs (install it from Runtimes)", bundle: .l10n,
                    comment: "Diagnostics Docker row")
            }
            rows.append(
                Row(
                    title: String(localized: "Docker (Linux)", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: detail, ok: availability.supported))
        }

        // Per-runtime image disk usage — the same line the human doctor
        // prints (`images:` row), so both surfaces say exactly this much.
        // Informational: a big number is bloat to prune, not a fault.
        if let usage = report.imageTotalLine {
            rows.append(
                Row(
                    title: String(localized: "Image disk usage", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: usage, ok: true))
        }

        // …and the sweep that would give some of that space back, straight
        // from the report's prune plan — the same line the doctor's `prune:`
        // row prints, present only when something is actually wasting disk.
        if let prune = report.imagePruneLine {
            rows.append(
                Row(
                    title: String(localized: "Unused images", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: prune, ok: true))
        }

        // Capacity (nil when the config can't parse — nothing to plan against)
        if let capacity = report.capacity {
            rows.append(
                Row(
                    title: String(localized: "Capacity", bundle: .l10n, comment: "Diagnostics row title"),
                    detail:
                        String(
                            localized:
                                "\(capacity.maxConcurrent) VMs · \(capacity.jobSlots) job slots — \(capacity.bindingConstraint)",
                            bundle: .l10n,
                            comment: "Diagnostics Capacity row; VM count, then job slots, then the limiting factor"),
                    ok: capacity.fits))
        }

        // The engine's disk guard, before the fleet hits it — not ok: the
        // next spawn is held until disk frees. Same shared line as the
        // doctor's WARNING, image totals and prune lever included.
        if let pressure = report.diskPressureLine {
            rows.append(
                Row(
                    title: String(localized: "Disk pressure", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: pressure, ok: false))
        }

        if let security = report.security {
            let detail: String
            if security.softnetEnabled {
                detail =
                    security.softnetInstalled
                    ? String(
                        localized: "Softnet on — runner VMs are isolated from each other and the LAN", bundle: .l10n,
                        comment: "Diagnostics security row")
                    : String(
                        localized:
                            "Softnet is on but not installed — \(security.fix ?? "install softnet"). The fleet will not start.",
                        bundle: .l10n, comment: "Diagnostics security row; %@ is the fix command")

            } else {
                detail = String(
                    localized: "Softnet off — runner VMs share one network", bundle: .l10n,
                    comment: "Diagnostics security row")
            }
            rows.append(
                Row(
                    title: String(localized: "Isolation & transport", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: detail, ok: security.ok,
                    warning: security.warnings.isEmpty ? nil : security.warnings.joined(separator: "\n")))
        }

        let cache = report.toolchainCache
        let cacheSize = ByteCountFormatter.string(fromByteCount: cache.totalBytes, countStyle: .file)
        let cacheDetail =
            cache.warning
            ? String(
                localized: "\(cacheSize) cached — shared with runners but empty (run image prepare)", bundle: .l10n,
                comment: "Diagnostics toolchain-cache row; %@ is a formatted byte count")
            : String(
                localized: "\(cacheSize) cached", bundle: .l10n,
                comment: "Diagnostics toolchain-cache row; %@ is a formatted byte count")
        rows.append(
            Row(
                title: String(localized: "Toolchain cache", bundle: .l10n, comment: "Diagnostics row title"),
                detail: cacheDetail, ok: cache.usable))

        if let storage = report.storage { rows += Self.storageRows(storage) }
        if let registryCache = report.container?.registryCache { rows.append(Self.registryCacheRow(registryCache)) }

        if let notice = fleetImageNotice(), !notice.isEmpty {
            rows.append(
                Row(
                    title: String(localized: "Project images", bundle: .l10n, comment: "Diagnostics row title"),
                    detail: notice, ok: true))
        }

        self.rows = rows
    }

    // MARK: - Healing

    /// The healing section, from the latest poll (so it follows the fleet
    /// while the sheet is open). Nil when nothing reports healing: no fleet,
    /// or a daemon that predates it.
    var healing: HealingPresentation? {
        fleet?.status?.healing.map(HealingPresentation.init)
    }

    func approveHealing(id: String) {
        guard let fleet else { return }
        track(id) { fleet.userApproveHealing(id: id) }
    }

    func dismissHealing(id: String) {
        guard let fleet else { return }
        track(id) { fleet.userDismissHealing(id: id) }
    }

    /// Marks `id` busy until the action's task (answer, alert, refresh) ends.
    /// A second click while it is busy does nothing.
    private func track(_ id: String, _ start: () -> Task<Void, Never>) {
        guard busyHealingIDs.insert(id).inserted else { return }
        let task = start()
        Task {
            await task.value
            busyHealingIDs.remove(id)
        }
    }
}

extension DiagnosticsModel {
    /// Default implementation of the Keychain repair: enumerate every item,
    /// read each with the prompt allowed, then verify in a fresh process.
    nonisolated static func defaultRepairKeychainAccess() async -> String {
        if ProcessInfo.processInfo.environment["KINHIN_TOKEN_STORE"] == "env" {
            return String(
                localized: "Environment mode: no Keychain access to repair.", bundle: .l10n,
                comment: "Diagnostics Keychain repair status")
        }
        let targets: [KeychainVerifyRow]
        do {
            targets = try KeychainTokenStore.repairAccounts()
        } catch {
            return String(
                localized: "Could not list Keychain items: \(error.localizedDescription)", bundle: .l10n,
                comment: "Diagnostics Keychain repair status; %@ is the error")
        }
        if targets.isEmpty {
            return String(
                localized: "No Keychain items found.", bundle: .l10n, comment: "Diagnostics Keychain repair status")
        }
        let accounts = targets.map(\.displayAccount)
        var restored = 0
        var blocked: [String] = []
        for target in targets {
            do {
                _ = try KeychainTokenStore.loadAllowingPrompt(account: target.account, legacy: target.legacy)
                restored += 1
            } catch {
                blocked.append(target.displayAccount)
            }
        }
        // macOS remembers a prompt answer for the process that asked, so
        // only a new process shows whether Always Allow (not a one-time
        // Allow) was clicked. The count must come from its rows, not the
        // prompt reads: a prompt read can say "restored" here and still be
        // blocked in a new process.
        let rows: [KeychainVerifyRow]?
        if let executable = Bundle.main.executablePath {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = ["--keychain-verify"]
            let out = Pipe()
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                let data = out.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                // Bad or empty output means "could not verify"; the line below
                // falls back to the unverified message instead of guessing.
                rows = try? JSONDecoder().decode([KeychainVerifyRow].self, from: data)
            } catch {
                rows = nil
                return String(
                    localized:
                        "Restored \(restored) of \(accounts.count) item(s). Could not verify in a new process: \(error.localizedDescription)",
                    bundle: .l10n,
                    comment: "Diagnostics Keychain repair status; counts and verification error")
            }
        } else {
            rows = nil
        }
        return keychainRepairLine(
            accounts: accounts, promptRestored: restored, promptBlocked: blocked, verifyRows: rows)
    }

    /// The status line after a repair. When the fresh-process rows parse,
    /// they supply both counts and the blocked list, so the line can never
    /// say "restored" and "still blocked" about the same item. Unparseable
    /// or empty output proves nothing: fall back to the prompt-read counts
    /// without the verified claim.
    nonisolated static func keychainRepairLine(
        accounts: [String], promptRestored: Int, promptBlocked: [String], verifyRows: [KeychainVerifyRow]?
    ) -> String {
        guard let verifyRows, !verifyRows.isEmpty else {
            if promptBlocked.isEmpty {
                return String(
                    localized:
                        "Restored access to \(promptRestored) of \(accounts.count) item(s). Could not verify in a new process.",
                    bundle: .l10n,
                    comment: "Diagnostics Keychain repair status; counts and verification result")
            }
            return String(
                localized:
                    "Restored \(promptRestored) of \(accounts.count); still blocked: \(promptBlocked.joined(separator: ", ")). Click Always Allow on each prompt.",
                bundle: .l10n, comment: "Diagnostics Keychain repair status; counts and blocked accounts")
        }
        let restored = verifyRows.filter(\.ok).count
        let stillBlocked = verifyRows.filter { !$0.ok }.map(\.displayAccount)
        if stillBlocked.isEmpty {
            return String(
                localized: "Restored access to \(restored) of \(accounts.count) item(s). Verified in a new process.",
                bundle: .l10n,
                comment: "Diagnostics Keychain repair status; verified counts")
        }
        return String(
            localized:
                "Restored \(restored) of \(accounts.count); still blocked: \(stillBlocked.joined(separator: ", ")). Click Always Allow on each prompt and run again.",
            bundle: .l10n, comment: "Diagnostics Keychain repair status; verified counts and blocked accounts")
    }

    /// A model holding fixed rows, for a `#Preview`; no probe runs.
    static func previewModel() -> DiagnosticsModel {
        let model = DiagnosticsModel()
        let healthy = String(localized: "healthy", bundle: .l10n, comment: "Diagnostics Tart row detail")
        let host = String(localized: "Host", bundle: .l10n, comment: "Diagnostics row title")
        let disk = String(localized: "Disk pressure", bundle: .l10n, comment: "Diagnostics row title")
        model.rows = [
            Row(title: host, detail: healthy, ok: true),
            Row(title: host, detail: healthy, ok: true, warning: healthy),
            Row(title: disk, detail: healthy, ok: false),
        ]
        return model
    }
}
