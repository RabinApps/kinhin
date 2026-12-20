import Foundation

extension Daemon {
    enum DaemonError: LocalizedError, Equatable {
        case missingToken
        case executablePathUnavailable
        case alreadyRunning
        case lockFailed(String)
        /// `launchctl bootout` failed while the agent is still loaded, so
        /// loading the new one would keep the old daemon running.
        case bootoutFailed(String)
        /// `launchctl kickstart` failed, so a daemon from an older build keeps running after an upgrade.
        case restartFailed(String)
        /// The drain ended with tasks a restart would lose.
        case tasksStillRunning(Int)
        /// `launchctl bootstrap` returned success but the daemon exited or is not running.
        case agentStartFailed(String)
        /// The binary's path holds characters a systemd unit cannot carry.
        case unusableServicePath(String)
        /// The restart was issued but no daemon answered afterwards; carries the newest error in the daemon log.
        case notAnswering(lastError: String?)

        public var errorDescription: String? {
            switch self {
            case .missingToken: return "no GitHub token stored — run `kinhin auth`"
            case .executablePathUnavailable:
                return "could not determine the kinhin executable path; reinstall using an absolute binary path"
            case .alreadyRunning: return "a daemon is already running"
            case .lockFailed(let why): return "could not take the daemon lock: \(why)"
            case .restartFailed(let why):
                return "could not restart the daemon for this build (launchctl kickstart failed: \(why))"
            case .tasksStillRunning(let count):
                return "\(count) task run(s) are still going, so the daemon was not restarted — try again when "
                    + "they end, or `kinhin daemon restart --force` to cancel them"
            case .agentStartFailed(let why):
                return "launchctl bootstrapped the daemon but it is not healthy: \(why)"
            case .unusableServicePath(let path):
                return "systemd cannot run a program whose path has quotes, backslashes or control characters "
                    + "(\(path.debugDescription)); install kinhin in another folder"
            case .notAnswering(let lastError):
                let cause = lastError.map { " The last daemon error: \($0)." } ?? ""
                return "the daemon was restarted but did not answer afterwards, so it is not running.\(cause) "
                    + "If it cannot read its tokens, run `kinhin auth repair`; `kinhin logs` shows more"
            case .bootoutFailed(let why):
                return "could not stop the running daemon (launchctl bootout failed: \(why)) — run"
                    + " `launchctl bootout gui/$(id -u)/\(Daemon.label)` and retry"
            }
        }
    }
}
