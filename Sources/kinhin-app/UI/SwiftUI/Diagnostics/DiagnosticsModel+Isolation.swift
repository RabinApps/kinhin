import KinhinKit

/// The rows of Diagnostics → Isolation, from the same doctor report as Health.
extension DiagnosticsModel {
    static func isolationRows(_ report: DoctorReport, unisolatedTasks: [String]) -> [Row] {
        var rows: [Row] = []
        if let security = report.security {
            rows.append(
                Row(
                    title: "Softnet", detail: softnetDetail(security),
                    ok: security.softnetEnabled && security.softnetInstalled, warning: security.fix))
        }
        rows.append(engineRow(report.sandbox))
        if let posture = report.security?.isolation {
            let shared = posture.sharedGuestsWithoutRunnerUsers
            rows.append(
                Row(
                    title: String(localized: "Shared guests", bundle: .l10n, comment: "Diagnostics isolation row"),
                    detail: shared.isEmpty
                        ? none
                        : String(
                            localized:
                                "runners can read each other's credentials: \(shared.formatted(.list(type: .and)))",
                            bundle: .l10n, comment: "Diagnostics isolation row; %@ lists account names"),
                    ok: shared.isEmpty))
            let unisolated = posture.unisolated + unisolatedTasks
            rows.append(
                Row(
                    title: String(
                        localized: "Unisolated routes and tasks", bundle: .l10n, comment: "Diagnostics isolation row"),
                    detail: unisolated.isEmpty ? none : unisolated.formatted(.list(type: .and)),
                    ok: unisolated.isEmpty))
        }
        if let security = report.security {
            rows.append(
                Row(
                    title: String(
                        localized: "Shared toolchain cache", bundle: .l10n, comment: "Diagnostics isolation row"),
                    detail: security.sharedCacheWritable
                        ? String(
                            localized: "writable by jobs with isolation: none", bundle: .l10n,
                            comment: "Diagnostics isolation row detail; the setting stays verbatim")
                        : String(
                            localized: "no job writes the shared cache directly", bundle: .l10n,
                            comment: "Diagnostics isolation row detail"),
                    ok: !security.sharedCacheWritable))
        }
        if let posture = report.security?.isolation { rows.append(runnerSandboxRow(posture.runnerSandbox == true)) }
        rows.append(
            Row(
                title: String(localized: "Hostile-job test suite", bundle: .l10n, comment: "Diagnostics isolation row"),
                detail: String(
                    localized:
                        "run — a task sandboxed as you can read the variables of your other programs (docs/isolation.md)",
                    bundle: .l10n,
                    comment: "Diagnostics isolation row detail"),
                ok: false))
        return rows
    }

    /// The Softnet half of Health's "Isolation & transport" row.
    static func softnetSummary(_ security: DoctorReport.SecuritySection) -> String {
        let required = security.softnetRequired ?? security.softnetEnabled
        if required, !security.softnetInstalled {
            return String(
                localized:
                    "Softnet is required but not installed — \(security.fix ?? "install softnet"). Runner VMs will not boot.",
                bundle: .l10n, comment: "Diagnostics security row; %@ is the fix command")
        }
        if security.softnetEnabled {
            return String(
                localized: "Softnet on — runner VMs are isolated from each other and the LAN", bundle: .l10n,
                comment: "Diagnostics security row")
        }
        if required {
            return String(
                localized: "Softnet on for strict VMs only — other runner VMs share one network", bundle: .l10n,
                comment: "Diagnostics security row")
        }
        return String(
            localized: "Softnet off — runner VMs share one network", bundle: .l10n,
            comment: "Diagnostics security row")
    }

    private static func softnetDetail(_ security: DoctorReport.SecuritySection) -> String {
        let required = security.softnetRequired ?? security.softnetEnabled
        if required, !security.softnetInstalled {
            return String(
                localized: "required but not installed — VMs will not start", bundle: .l10n,
                comment: "Diagnostics isolation row detail")
        }
        if security.softnetEnabled {
            return String(
                localized: "on — runner VMs cannot reach each other or your LAN", bundle: .l10n,
                comment: "Diagnostics isolation row detail")
        }
        if required {
            return String(
                localized: "on for strict VMs only — other runner VMs share one network", bundle: .l10n,
                comment: "Diagnostics isolation row detail")
        }
        return String(
            localized: "off — runner VMs can reach each other and your LAN", bundle: .l10n,
            comment: "Diagnostics isolation row detail")
    }

    private static func runnerSandboxRow(_ on: Bool) -> Row {
        Row(
            title: String(localized: "Runner sandbox", bundle: .l10n, comment: "Diagnostics isolation row"),
            detail: on
                ? String(
                    localized: "on — each runner of a non-strict Linux guest is sandboxed", bundle: .l10n,
                    comment: "Diagnostics isolation row detail")
                : String(localized: "off", bundle: .l10n, comment: "Diagnostics isolation row detail"),
            ok: true)
    }

    private static var none: String {
        String(localized: "none", bundle: .l10n, comment: "Diagnostics isolation row: nothing to list")
    }

    private static func engineRow(_ sandbox: DoctorReport.SandboxSection?) -> Row {
        let title = String(localized: "Sandbox engine", bundle: .l10n, comment: "Diagnostics isolation row")
        guard let sandbox else {
            return Row(
                title: title,
                detail: String(
                    localized: "not checked — nothing in the config uses the sandbox", bundle: .l10n,
                    comment: "Diagnostics isolation row detail"),
                ok: true)
        }
        return Row(
            title: title, detail: sandbox.checks.map { "\($0.name): \($0.detail)" }.joined(separator: " · "),
            ok: sandbox.ok, warning: sandbox.fix)
    }
}
