import Foundation

// MARK: - Building blocks for an isolated forge agent

/// What a forge needs, beyond `RunnerBootstrap+RunnerUser.swift`, to run its agent as each runner user: an install
/// the users can execute, forwarded variables, secrets by file, foreground and background commands, and the check
/// that a started agent is still alive.
///
/// An isolated script is, in order: `set -euo pipefail`, `runnerUserPrelude`, the shared install copy, every runner's
/// `runnerDirectorySetupScript`, then registrations, starts and the start check. Runner N's directory is
/// `/opt/<agent>/run-N` or another path outside the SSH user's home, which runner users cannot enter. Every helper
/// expects `runnerUserPrelude` to have run, and the user's directory to have been set up.
extension RunnerBootstrap {
    /// A secret for one command of a runner user. It travels in an owner-only file (`secretFileScript`) and is
    /// exported as `variable` in the command's shell, so it is in no argv and no longer on disk when the command runs.
    struct RunnerUserSecret {
        let variable: String
        let value: String
    }

    /// An agent started by `runnerUserStartScript`, to be checked by `runnerUserStartCheckScript`.
    struct StartedRunnerUserAgent {
        let user: RunnerUser
        /// What the failure message calls it, for example `buildkite agent 'kinhin-1-r2'`.
        let label: String
        let directory: String
        let log: String
    }

    /// Copies an agent installed in the SSH user's home (a file or a directory) to `destination`, owned by root and
    /// readable and executable by every runner user. Empty when the two are the same, as in a container that already
    /// installs under `/opt`. Both paths may start with `~/` (see `guestPathWord`).
    static func runnerUserSharedCopyScript(from source: String, to destination: String) -> String {
        guard source != destination else { return "" }
        let from = guestPathWord(source)
        let to = guestPathWord(destination)
        return """
            if [ -d \(from) ]; then
              $kinhin_sudo mkdir -p \(to)
              $kinhin_sudo cp -R \(guestPathWord(source + "/.")) \(to)/
            else
              $kinhin_sudo mkdir -p "$(dirname \(to))"
              $kinhin_sudo cp \(from) \(to)
            fi
            $kinhin_sudo chmod -R a+rX,go-w \(to)
            """
    }

    /// Adds `names` to the variables `kinhin_as` forwards to a runner user. Never name a secret: the values become
    /// arguments of `env`, which `ps` and the `sudo` log show.
    static func runnerUserForwardEnvScript(_ names: [String]) -> String {
        guard !names.isEmpty else { return "" }
        return "KINHIN_FORWARD_ENV=\"${KINHIN_FORWARD_ENV:-} \(names.joined(separator: " "))\""
    }

    /// Runs `command` (bash; `arguments` are its `$1`, `$2`, …) as `user` in `directory` and waits for it. Output is
    /// appended to `log` there. When it fails, the script prints `failure` and the end of the log, and exits 1.
    static func runnerUserRunScript(
        user: RunnerUser, directory: String, command: String, arguments: [String] = [],
        secret: RunnerUserSecret? = nil, log: String, failure: String
    ) -> String {
        let (prepare, invocation) = runnerUserInvocation(
            user: user, directory: directory, prologue: [], command: command, arguments: arguments, secret: secret,
            log: log)
        return """
            \(prepare)
            if ! \(invocation); then
              echo \(ShellWord.singleQuoted(failure)) >&2
              kinhin_as \(user.name) tail -n 40 \(ShellWord.singleQuoted(log)) >&2
              exit 1
            fi
            """
    }

    /// Like `runnerUserRunScript`, but leaves `command` running in the background, ignoring SIGHUP (`nohup` fails
    /// under `sudo` on macOS). Sets `kinhin_pid_<index>` to the job this shell can signal and wait for, and writes
    /// the pid of the runner user's own shell (the agent's, when `command` ends in `exec`) to `pidFile`.
    static func runnerUserStartScript(
        user: RunnerUser, directory: String, command: String, arguments: [String] = [],
        secret: RunnerUserSecret? = nil, log: String, pidFile: String
    ) -> String {
        let (prepare, invocation) = runnerUserInvocation(
            user: user, directory: directory,
            prologue: ["trap '' HUP", "echo $$ > \(ShellWord.singleQuoted(pidFile))"],
            command: command, arguments: arguments, secret: secret, log: log)
        let recorded =
            pidFile.hasPrefix("/") ? ShellWord.singleQuoted(pidFile) : "\"$PWD\"/" + ShellWord.singleQuoted(pidFile)
        return """
            \(prepare)
            \(invocation) &
            kinhin_pid_\(user.index)=$!
            kinhin_pid_file_\(user.index)=\(recorded)
            """
    }

    /// Waits `settleSeconds`, then fails the script when a started agent has exited: it prints the end of that
    /// agent's log and stops the others. With `cleanExitIsSuccess`, an exit status of 0 is not a failure (a
    /// single-job agent that already ran its job).
    static func runnerUserStartCheckScript(
        _ agents: [StartedRunnerUserAgent], settleSeconds: Int = 5, cleanExitIsSuccess: Bool = false
    ) -> String {
        // Signalling `kinhin_pid_N` reaches only the shell that wraps `kinhin_as`, and its children survive. So each
        // agent's own process tree is stopped, from the pid it recorded, as its own user.
        let stopTree = """
            tree() {
              for child in $(ps -A -o pid= -o ppid= | awk -v parent="$1" '$2 == parent { print $1 }'); do
                tree "$child"
              done
              echo "$1"
            }
            pid="$(cat "$1")" && [ "$pid" -gt 1 ] || exit 0
            pids="$(tree "$pid")"
            kill $pids
            for second in 1 2 3 4 5; do
              alive=""
              for p in $pids; do kill -0 "$p" 2>/dev/null && alive="$alive $p"; done
              [ -n "$alive" ] || exit 0
              sleep 1
            done
            kill -9 $alive
            """
        let stops = agents.map { agent in
            "kinhin_as \(agent.user.name) /bin/sh -c \(ShellWord.singleQuoted(stopTree)) sh "
                + "\"$kinhin_pid_file_\(agent.user.index)\" >/dev/null 2>&1 || true"
        }.joined(separator: "\n")
        let failed = cleanExitIsSuccess ? "[ \"$kinhin_status\" -ne 0 ]" : "true"
        let checks = agents.map { agent in
            let pid = "\"$kinhin_pid_\(agent.user.index)\""
            return """
                if ! kill -0 \(pid) 2>/dev/null; then
                  kinhin_status=0
                  wait \(pid) || kinhin_status=$?
                  if \(failed); then
                    echo \(ShellWord.singleQuoted("\(agent.label) exited during start-up, status "))"$kinhin_status"
                    cd \(guestPathWord(agent.directory)) || true
                    kinhin_as \(agent.user.name) tail -n 20 \(ShellWord.singleQuoted(agent.log)) || true
                    kinhin_stop_agents
                    exit 1
                  fi
                fi
                """
        }
        let stopAgents = "kinhin_stop_agents() {\n\(stops)\n}"
        return ([stopAgents, "sleep \(settleSeconds)"] + checks).joined(separator: "\n")
    }

    /// The `cd` and secret file a command needs, and the `kinhin_as` line that runs it. The shell started as the
    /// runner user opens the log itself, since the SSH user cannot write in that user's directory.
    private static func runnerUserInvocation(
        user: RunnerUser, directory: String, prologue: [String], command: String, arguments: [String],
        secret: RunnerUserSecret?, log: String
    ) -> (prepare: String, invocation: String) {
        var prepare = ["cd \(guestPathWord(directory))"]
        var body = prologue + ["exec >> \(ShellWord.singleQuoted(log)) 2>&1 < /dev/null"]
        var words: [String] = []
        if let secret {
            let file = directory + "/.kinhin-secret"
            prepare.append(secretFileScript(value: secret.value, path: guestPathWord(file), user: user))
            body += [
                "\(secret.variable)=\"$(cat \"$1\")\" || exit 1",
                "rm -f \"$1\"",
                "export \(secret.variable)",
                "shift",
            ]
            words.append(guestPathWord(file))
        }
        body.append(command)
        words += arguments.map(ShellWord.singleQuoted)
        let invocation =
            "kinhin_as \(user.name) /bin/bash -c \(ShellWord.singleQuoted(body.joined(separator: "\n"))) bash "
            + words.map { $0 + " " }.joined() + ">/dev/null 2>&1 </dev/null"
        return (prepare.joined(separator: "\n"), invocation)
    }
}
