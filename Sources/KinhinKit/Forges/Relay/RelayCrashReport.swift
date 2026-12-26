import Foundation

/// The app's crash report for Kinhin Relay (design: Relay · crash report offer). The app marks every launch and
/// removes the mark when it quits normally; a mark found at the next launch means the last session ended unexpectedly.
/// With a Relay account, the app then offers to send a report to the relay's feedback endpoint: the error kinhin
/// recorded (an uncaught exception's reason), and the end of kinhin's log, redacted.
public struct RelayCrashReport: Sendable {
    public let directory: URL

    public init(directory: URL = Paths.stateDirectory) {
        self.directory = directory
    }

    var marker: URL { directory.appendingPathComponent("app-running") }
    var reasonFile: URL { directory.appendingPathComponent("last-crash.txt") }

    /// The most a report carries.
    static let maxBytes = 16_000
    static let logLines = 120

    /// At launch: whether the previous session ended unexpectedly, and its recorded reason. Marks this session.
    public func launch() -> (crashed: Bool, reason: String?) {
        let crashed = FileManager.default.fileExists(atPath: marker.path)
        let reason = crashed ? (try? String(contentsOf: reasonFile, encoding: .utf8)) : nil  // none recorded is fine
        try? FileManager.default.removeItem(at: reasonFile)  // read once
        bestEffort("app", "marking this launch") {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(ISO8601DateFormatter().string(from: Date()).utf8).write(to: marker, options: .atomic)
        }
        return (crashed, reason?.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// A normal quit: the next launch is not a crash.
    public func quitNormally() {
        try? FileManager.default.removeItem(at: marker)  // already gone is fine
    }

    /// An uncaught exception: its reason goes with the next launch's report.
    public func record(reason: String) {
        try? Data(reason.utf8).write(to: reasonFile, options: .atomic)  // best effort while crashing
    }

    /// The report's text: what happened, the version, and the end of the log, redacted, at most `maxBytes`.
    public static func message(reason: String?, logTail: String, version: String = kinhinVersion.current) -> String {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var text = "kinhin \(version) quit unexpectedly (macOS \(os)).\n\n"
        text +=
            "Error: \(reason.map(Log.redact) ?? "none recorded (the app stopped without an uncaught exception)")\n\n"
        text += "The end of kinhin's log:\n"
        let budget = max(0, maxBytes - text.utf8.count)
        let tail = Log.redact(logTail)
        return text + String(decoding: Data(tail.utf8).suffix(budget), as: UTF8.self)
    }

    /// The last lines of kinhin's log.
    public static func logTail(logs: URL = Paths.logsDirectory) -> String {
        let file = logs.appendingPathComponent("kinhin.log")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return "(no log)" }  // no log yet
        return text.split(separator: "\n", omittingEmptySubsequences: false).suffix(logLines).joined(separator: "\n")
    }
}
