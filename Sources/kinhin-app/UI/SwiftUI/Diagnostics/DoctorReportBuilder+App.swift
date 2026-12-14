import KinhinKit

extension DoctorReportBuilder {
    /// The report as the app builds it: without `sudo`, which the app never runs.
    static func forApp() -> DoctorReportBuilder {
        var builder = DoctorReportBuilder()
        builder.checksSandboxSudo = false
        return builder
    }
}
