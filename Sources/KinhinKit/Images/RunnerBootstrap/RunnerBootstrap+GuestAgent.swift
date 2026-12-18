import Foundation

// MARK: - The guest agent of a guest that several runners share

extension RunnerBootstrap {
    /// Stops Tart's guest agent in a macOS guest, for good, and fails (so the instance is deleted) unless it is gone.
    /// Runs as the SSH user, before the runner scripts, over SSH: it ends every `tart exec`.
    ///
    /// The agent runs what it is asked to as the SSH user, who has passwordless `sudo`, and asks for no password. It is
    /// there for the host, which connects over vsock, but macOS also lets any user of the guest connect to the guest's
    /// own vsock address, so a runner user could become root through it whatever the admin's password is. `pf` does not
    /// see vsock and the agent cannot tell its callers apart, so it goes. By then kinhin has pinned the host key and
    /// does the rest over SSH, the guest's memory reading and `kinhin toolchains add` included (`VMRecord.sharesGuest`).
    ///
    /// `disable` first: the job is `KeepAlive`, and a runner user may `kickstart` a job that is loaded. Linux refuses
    /// the connection (attacked live, `RunnerUsersLinuxHostileLiveTests`), so its agent stays.
    static func stopGuestAgentScript() -> String {
        // The bracket keeps the pattern from matching a shell that has this script among its arguments.
        let pattern = "tart-guest-agen[t].*--run-(agent|rpc)"
        return """
            # Several runners in one guest: no runner user may ask Tart's guest agent to run something as this user.
            if [ "$(uname -s)" != Linux ]; then
              for kinhin_domain in "gui/$(id -u)" "user/$(id -u)"; do
                sudo -n launchctl disable "$kinhin_domain/org.cirruslabs.tart-guest-agent" >/dev/null 2>&1 || true
                sudo -n launchctl bootout "$kinhin_domain/org.cirruslabs.tart-guest-agent" >/dev/null 2>&1 || true
              done
              kinhin_try=0
              while pgrep -f '\(pattern)' >/dev/null 2>&1 \\
                || netstat -an 2>/dev/null | grep -qE '^vsock .*[*]:8080 .*LISTEN'; do
                if [ "$kinhin_try" -ge 10 ]; then
                  echo "kinhin: could not stop Tart's guest agent; refusing to share this guest between runners" >&2
                  exit 1
                fi
                sudo -n pkill -9 -f '\(pattern)' >/dev/null 2>&1 || true
                kinhin_try=$((kinhin_try + 1))
                sleep 1
              done
            fi
            """
    }
}
