import Foundation

// MARK: - One job per runner (Gitea/Forgejo)

/// Under `isolation: strict` a Gitea/Forgejo runner registers with `gitea-runner register --ephemeral`. The server
/// (Gitea 1.24+, Forgejo 15+) then gives those credentials one job and removes the runner when it ends, so job code that
/// reads them cannot fetch another. An older server ignores the flag and the credentials stay valid for good.
/// `register` exits 0 either way and only logs it, so the script looks for that line and stops before any runner
/// serves a job, except in a `strict` container, where the runner takes one job with its credential hidden
/// (`RunnerBootstrap+GiteaCredential.swift`). The engine refuses such a server earlier on a VM or the host, from its
/// release, and also one whose release it could not read (`FleetEngine.oneJobUnconfirmed`), so there this check is a
/// second line.
extension RunnerBootstrap {
    /// What the script writes to stderr when the server did not register the runner as ephemeral.
    static let oneJobRefusedNote =
        "kinhin: isolation: strict starts no runner here: this server did not register the runner as ephemeral "
        + "(needs Gitea 1.24+ or Forgejo 15+), so job code could use the runner's credentials to fetch more jobs; "
        + "upgrade the server or set isolation: shared"

    /// `gitea-runner`'s own words (`register.go`), up to where Gitea and Forgejo builds differ.
    static let giteaNotEphemeralLog = "cannot register new runner as ephemeral"

    /// `command` (a `gitea-runner register …` invocation without redirections) as the registration script runs it.
    /// `oneJobFallback` (a `strict` container, `RunnerBootstrap+GiteaCredential.swift`): the runner may still start on
    /// such a server, one job at a time with its credential hidden, so the script sets `kinhin_one_job_fallback=1`
    /// instead of stopping.
    static func giteaRegisterCommand(_ command: String, ephemeral: Bool, oneJobFallback: Bool = false) -> String {
        guard ephemeral else { return command + " >/dev/null" }
        let refused =
            oneJobFallback
            ? "kinhin_one_job_fallback=1" : "echo \(ShellWord.singleQuoted(oneJobRefusedNote)) >&2; exit 1"
        return """
            kinhin_register="$(\(command) 2>&1)" || { printf '%s\\n' "$kinhin_register" >&2; exit 1; }
            case "$kinhin_register" in
              *\(ShellWord.singleQuoted(giteaNotEphemeralLog))*) \(refused) ;;
            esac
            """
    }
}
