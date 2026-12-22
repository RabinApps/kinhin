import Foundation

/// What a Bitbucket runner's own log says about its steps. Bitbucket's API names no runner on a step, and a short step
/// fits between two polls.
extension BitbucketForge: ForgeWithGuestJobs {
    private static let logHeader = "KINHIN-RUNNER-LOG"

    /// Prints the guest's UTC offset (the log's times are local), then each runner log's step lines under a header.
    /// The paths are the ones the registration scripts use: one runner per guest, several, sandboxed, or on the host.
    func guestJobsScript(runners: [String]) -> String {
        var logs: [String] = []
        for (index, runner) in runners.enumerated() {
            let name = RunnerBootstrap.shellQuote(runner)
            logs += [
                "\"$HOME\"/bitbucket-runners/\(name)/runner.log", "/opt/bitbucket-runners/\(name)/runner.log",
                "/opt/bitbucket-runners/run-\(index + 1)/runner.log",
                "\(RunnerBootstrap.sandboxedRunnersBase)/\(name)/runner.log",
                // On the host, under the instance's own folder (`HostRuntime.workDirectory`).
                "\"${KINHIN_SUPPORT_DIR:-$HOME/Library/Application Support/Kinhin}/host-instances\"/*/\(name)/runner.log",
            ]
        }
        return """
            as_root=""
            if [ "$(id -u)" != 0 ] && sudo -n true 2>/dev/null; then as_root="sudo -n"; fi
            date +%z
            for log in \(logs.joined(separator: " ")); do
              $as_root test -f "$log" || continue
              echo "\(Self.logHeader)"
              $as_root grep -E '^\\[[^]]*\\] (Executing step\\.|Completing step with result |Finished executing step\\.)' "$log" | tail -n 60 | cut -c 1-200
            done
            exit 0
            """
    }

    private static let stepMessages = ["Executing step.", "Completing step with result ", "Finished executing step."]

    /// Picks the lines `guestJobsScript` greps for. The log is searched as bytes: it can be long, and a step may have
    /// written anything into it.
    func guestJobs(fromLog log: Data, timeZone: TimeZone) -> GuestJobs? {
        let lines = log.split(separator: UInt8(ascii: "\n")).filter { line in
            guard line.first == UInt8(ascii: "["), let close = line.firstIndex(of: UInt8(ascii: "]")) else {
                return false
            }
            let message = line[close...].dropFirst(2)
            return Self.stepMessages.contains { message.starts(with: $0.utf8) }
        }
        let offset = DateFormatter()
        offset.locale = Locale(identifier: "en_US_POSIX")
        offset.timeZone = timeZone
        offset.dateFormat = "Z"
        let picked = lines.suffix(60).map { String(decoding: $0.prefix(200), as: UTF8.self) }
        return guestJobs(
            from: ([offset.string(from: Date()), Self.logHeader] + picked).joined(separator: "\n"))
    }

    func guestJobs(from output: String) -> GuestJobs? {
        let lines = output.split(whereSeparator: \.isNewline).map(String.init)
        guard let offset = lines.first, lines.contains(Self.logHeader) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss,SSSZ"

        var jobs = GuestJobs(ranJob: false)
        var current: JobOutcome?
        for line in lines.dropFirst() {
            if line == Self.logHeader {
                current = nil
                continue
            }
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { continue }
            let time = formatter.date(from: line[line.index(after: line.startIndex)..<close] + offset)
            let message = line[line.index(after: close)...].drop { $0 == " " }
            if message.hasPrefix("Executing step.") {
                jobs.ranJob = true
                current = JobOutcome(startedAt: time)
            } else if message.hasPrefix("Completing step") {
                jobs.ranJob = true
                current?.result = Self.result(ofStepLine: message)
            } else if message.hasPrefix("Finished executing step."), var finished = current {
                finished.completedAt = time
                if (jobs.lastOutcome?.completedAt ?? .distantPast) <= (time ?? .distantPast) {
                    jobs.lastOutcome = finished
                }
                current = nil
            }
        }
        return jobs
    }

    /// `Completing step with result Result{status=PASSED, error=None}.`; a status not seen before stays unknown.
    private static func result(ofStepLine line: Substring) -> JobOutcome.Result? {
        guard let status = line.range(of: "status=") else { return nil }
        switch line[status.upperBound...].prefix(while: { $0.isLetter || $0 == "_" }) {
        case "PASSED": return .success
        case "FAILED", "ERROR": return .failure
        case "STOPPED": return .cancellation
        default: return nil
        }
    }
}
