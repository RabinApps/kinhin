import Foundation

// MARK: - One job per runner (Gitea/Forgejo)

/// Under `isolation: strict` a Gitea/Forgejo runner registers with `gitea-runner register --ephemeral`. The server
/// (Gitea 1.24+, Forgejo 15+) then gives those credentials one job and removes the runner when it ends, so job code that
/// reads `.runner` cannot fetch another. An older server ignores the flag: `gitea-runner` still exits after one job,
/// but the credentials stay valid. `register` exits 0 either way and only logs it, so the script looks for that line.
extension RunnerBootstrap {
    /// What the script writes to stderr when the server did not register the runner as ephemeral.
    static let oneJobUnenforcedNote =
        "kinhin: one job per runner is not enforced: this server did not register the runner as ephemeral "
        + "(needs Gitea 1.24+ or Forgejo 15+), so job code can use the runner's credentials to fetch more jobs"

    /// `gitea-runner`'s own words (`register.go`), up to where Gitea and Forgejo builds differ.
    static let giteaNotEphemeralLog = "cannot register new runner as ephemeral"

    /// `command` (a `gitea-runner register …` invocation without redirections) as the registration script runs it.
    static func giteaRegisterCommand(_ command: String, ephemeral: Bool) -> String {
        guard ephemeral else { return command + " >/dev/null" }
        return """
            kinhin_register="$(\(command) 2>&1)" || { printf '%s\\n' "$kinhin_register" >&2; exit 1; }
            case "$kinhin_register" in
              *\(shellQuote(giteaNotEphemeralLog))*) echo \(shellQuote(oneJobUnenforcedNote)) >&2 ;;
            esac
            """
    }
}
