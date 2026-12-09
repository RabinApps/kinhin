import KinhinKit

/// The rows of Diagnostics → Isolation, from the same doctor report as Health.
extension DiagnosticsModel {
    static func isolationRows(_ report: DoctorReport, unisolatedTasks: [String]) -> [Row] {
        var rows: [Row] = []
        if let security = report.security {
            let softnet =
                !security.softnetEnabled
                ? String(
                    localized: "off — runner VMs can reach each other and your LAN", bundle: .l10n,
                    comment: "Diagnostics isolation row detail")
                : security.softnetInstalled
                    ? String(
                        localized: "on — runner VMs cannot reach each other or your LAN", bundle: .l10n,
                        comment: "Diagnostics isolation row detail")
                    : String(
                        localized: "on but not installed — VMs will not start", bundle: .l10n,
                        comment: "Diagnostics isolation row detail")
            rows.append(
                Row(
                    title: "Softnet", detail: softnet,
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
                            localized: "runners share one user per VM: \(shared.formatted(.list(type: .and)))",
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
        rows.append(
            Row(
                title: String(localized: "Hostile-job test suite", bundle: .l10n, comment: "Diagnostics isolation row"),
                detail: String(
                    localized: "not run — isolation is not verified against a hostile job", bundle: .l10n,
                    comment: "Diagnostics isolation row detail"),
                ok: false))
        return rows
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
