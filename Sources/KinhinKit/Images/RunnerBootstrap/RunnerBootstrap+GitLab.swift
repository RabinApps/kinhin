import Foundation

// MARK: - GitLab runner

extension RunnerBootstrap {
    /// Installs the GitLab runner binary into the macOS base image.
    static func gitlabRunnerInstallScript(version: String) -> String {
        """
        set -euo pipefail

        # GitLab runner (shell executor; one job per run-single).
        if [ ! -x "$HOME/gitlab-runner/gitlab-runner" ]; then
          mkdir -p "$HOME/gitlab-runner"
          cd "$HOME/gitlab-runner"
          \(gitlabRunnerDownloadScript(version: version, platform: "darwin-arm64", file: "gitlab-runner").replacingOccurrences(of: "\n", with: "\n  "))
          chmod +x gitlab-runner
          ./gitlab-runner --version
          echo "gitlab runner v\(version) installed"
        else
          echo "gitlab runner already installed"
        fi
        """
    }

    /// Installs the GitLab runner binary into a Linux image (`arch` is
    /// "arm64", or "amd64" for emulated bakes).
    static func linuxGitLabRunnerInstallScript(version: String, arch: String = "arm64") -> String {
        """
        set -euo pipefail
        \(linuxPrerequisitesScript(tools: [("curl", "curl")]))
        if [ ! -x /opt/gitlab-runner/gitlab-runner ]; then
          mkdir -p /opt/gitlab-runner
          cd /opt/gitlab-runner
          \(gitlabRunnerDownloadScript(version: version, platform: "linux-\(arch)", file: "gitlab-runner").replacingOccurrences(of: "\n", with: "\n  "))
          chmod +x gitlab-runner
          ./gitlab-runner --version
        fi
        echo "linux gitlab-runner v\(version) installed"
        """
    }

    /// Starts one single-job GitLab runner per name. Each runner was already
    /// created through the API; its authentication token reaches the runner's
    /// shell on a pipe (never on a command line, never in a file) and is handed
    /// to `gitlab-runner run-single` through `CI_SERVER_TOKEN`. After its one
    /// job the runner deletes itself (`DELETE /api/v4/runners`, token on curl's
    /// stdin), which is the "deregistered" signal the engine's ephemeral watch
    /// waits for.
    ///
    /// `run-single` needs the token until it has its job, so it stays in that process's environment, which the job
    /// can read. It is not on disk and not in `ps` argv. With `revokeBeforeJob` (`isolation: strict`), every `bash`
    /// the runner starts goes through `gitlabRevokingShell`, which revokes the token before the first stage of the
    /// job; the runner can then no longer delete itself, and the engine does it (`retireSingleJobRunners`).
    ///
    /// `binary` and `baseDir` are shell words (already quoted, or `$HOME/…`);
    /// each runner lives in `baseDir/<name>` with its builds, cache, log and
    /// the pid of its background job.
    static func gitlabRegistrationScript(
        instance: String, runners: [(name: String, token: String)], binary: String, baseDir: String,
        revokeBeforeJob: Bool = false
    ) -> String {
        let url = gitlabServerURL(instance)
        // The feature flags keep every job on the runner's shell path: the step-runner's concrete path would run a job
        // without it. Runner settings override the job's variables.
        // Extra lines of the launch body, before `run-single`.
        let shellPath =
            revokeBeforeJob
            ? """

              export KINHIN_BASH="$(command -v bash)" KINHIN_PATH="$PATH"
              export PATH="$PWD/kinhin-shell:$PATH"
            """ : ""
        let shellFlags =
            revokeBeforeJob
            ? " --shell bash --feature-flags FF_CONCRETE:false --feature-flags FF_SCRIPT_TO_STEP_MIGRATION:false" : ""
        var blocks = ""
        for (index, runner) in runners.enumerated() {
            blocks += """
                # GitLab runner \(index + 1) of \(runners.count)
                mkdir -p \(baseDir)/\(ShellWord.singleQuoted(runner.name))
                cd \(baseDir)/\(ShellWord.singleQuoted(runner.name))
                \(revokeBeforeJob ? gitlabRevokingShellSetup : "")
                printf '%s' \(ShellWord.singleQuoted(runner.token)) | nohup /bin/bash -c '
                  IFS= read -r CI_SERVER_TOKEN || true
                  export CI_SERVER_TOKEN
                  export CI_SERVER_URL="$1"\(shellPath)
                  "$0" run-single --description "$2" --executor shell \\
                    --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1\(shellFlags) < /dev/null
                  \(gitlabDeregisterScript.replacingOccurrences(of: "\n", with: "\n  "))
                ' \(binary) \(ShellWord.singleQuoted(url)) \(ShellWord.singleQuoted(runner.name)) > runner.log 2>&1 &
                echo $! > runner.pid

                """
        }
        return """
            set -euo pipefail

            \(blocks)echo "\(runners.count) gitlab runner(s) started"
            """
    }
}

// MARK: - GitLab runners as separate users

extension RunnerBootstrap {
    /// `gitlabRegistrationScript` for a shared guest with several runners: runner N runs as `kinhin-rN` in
    /// `baseDir/run-N`, which holds its builds, cache, log and pid. The binary is copied to `baseDir` when it was
    /// baked elsewhere (`installedBinary`, a guest path that may start with `~/`; a Tart VM's `$HOME`), which runner
    /// users cannot enter. Each token travels as a `RunnerUserSecret`, so it is in no argv, and the runner's own
    /// shell deregisters it after its one job. Every directory is set up before any runner starts, and the script
    /// fails when a runner exits with an error during start-up.
    static func isolatedGitLabRegistrationScript(
        instance: String, runners: [(name: String, token: String)], installedBinary: String,
        baseDir: String = "/opt/gitlab-runner", runnerUserSudo: Bool = false
    ) -> String {
        let url = gitlabServerURL(instance)
        let binary = "\(baseDir)/gitlab-runner"
        let command = """
            export CI_SERVER_URL="$1"
            kinhin_status=0
            \(ShellWord.singleQuoted(binary)) run-single --description "$2" --executor shell \\
              --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1 || kinhin_status=$?
            \(gitlabDeregisterScript)
            exit "$kinhin_status"
            """
        var setups: [String] = []
        var starts: [String] = []
        var agents: [StartedRunnerUserAgent] = []
        for (offset, runner) in runners.enumerated() {
            let user = RunnerUser(index: offset + 1)
            let directory = "\(baseDir)/run-\(user.index)"
            setups.append(
                runnerDirectorySetupScript(user: user, directory: directory, template: nil, sudo: runnerUserSudo))
            starts.append(
                runnerUserStartScript(
                    user: user, directory: directory, command: command, arguments: [url, runner.name],
                    secret: RunnerUserSecret(variable: "CI_SERVER_TOKEN", value: runner.token),
                    log: "runner.log", pidFile: "runner.pid"))
            agents.append(
                StartedRunnerUserAgent(
                    user: user, label: "gitlab runner '\(runner.name)'", directory: directory, log: "runner.log"))
        }
        return """
            set -euo pipefail
            \(runnerUserPrelude)
            \(runnerUserSharedCopyScript(from: installedBinary, to: binary))
            \(setups.joined(separator: "\n"))
            \(starts.joined(separator: "\n"))
            \(runnerUserStartCheckScript(agents, cleanExitIsSuccess: true))
            echo "\(runners.count) gitlab runner(s) started"
            """
    }

    /// Writes `gitlabRevokingShell` as `kinhin-shell/bash` in the runner's directory.
    private static let gitlabRevokingShellSetup = """
        mkdir -p kinhin-shell
        rm -f kinhin-shell/revoked
        cat > kinhin-shell/bash <<'KINHIN_SHELL'
        \(gitlabRevokingShell)
        KINHIN_SHELL
        chmod 0755 kinhin-shell/bash
        """

    /// Stands in for `bash` on `run-single`'s PATH. The runner starts every stage of a job with it, the first
    /// (`prepare_script`) before any job variable is exported, and passes the stage's script on stdin: nothing the job
    /// controls reaches this process's arguments or environment. It resets the runner authentication token, which
    /// needs only the current one, and discards the answer, which holds the new one. A stage that cannot confirm the
    /// old token is dead does not run. A shell hook (`pre_build_script`) would run too late: job variables are
    /// exported before it, `after_script` runs when it fails, and `GIT_STRATEGY: none` and `run:` skip hooks.
    static let gitlabRevokingShell = """
        #!/bin/bash
        kinhin_post() {
          printf %s "$CI_SERVER_TOKEN" |
            curl -q -sS --max-time 30 -o /dev/null -w "%{http_code}" -F "token=<-" "$CI_SERVER_URL/api/v4/runners$1"
        }
        kinhin_revoked="${0%/*}/revoked"
        if [ ! -e "$kinhin_revoked" ]; then
          for kinhin_wait in 1 2 4 8 0; do
            kinhin_code=$(kinhin_post /reset_authentication_token) || true
            case "$kinhin_code" in 201 | 403) break ;; esac
            sleep "$kinhin_wait"
          done
          # 403: revoked already. Verify confirms it, so a proxy refusing only the reset is not taken for that.
          if [ "$kinhin_code" = 403 ] && [ "$(kinhin_post /verify)" = 403 ]; then kinhin_code=201; fi
          if [ "$kinhin_code" != 201 ]; then
            echo "kinhin: could not revoke the runner token (HTTP $kinhin_code); not running this job" >&2
            exit 1
          fi
          : > "$kinhin_revoked"
        fi
        PATH="$KINHIN_PATH"
        kinhin_bash="$KINHIN_BASH"
        unset CI_SERVER_TOKEN KINHIN_BASH KINHIN_PATH
        exec "$kinhin_bash" "$@"
        """

    /// The instance URL without trailing slashes.
    private static func gitlabServerURL(_ instance: String) -> String {
        var url = instance
        while url.hasSuffix("/") { url.removeLast() }
        return url
    }

    /// Deletes the runner from the instance, in the shell that ran it: `$1` is the instance URL and
    /// `CI_SERVER_TOKEN` the runner's token. No single quotes: it sits inside a quoted `bash -c` body.
    private static let gitlabDeregisterScript = """
        # The token is still in this shell: hand it to curl on stdin, so no file holds it.
        for attempt in 1 2 3 4 5; do
          printf %s "$CI_SERVER_TOKEN" |
            curl -fsS -X DELETE "$1/api/v4/runners" -F "token=<-" >/dev/null && break
          sleep 2
        done
        """
}

extension RunnerBootstrap {
    /// Pairs each of an instance's runner names with the token the forge
    /// created for it, in registration order.
    static func gitlabRunners(name: String, runnerCount: Int, tokens: [String: String]) throws
        -> [(name: String, token: String)]
    {
        try FleetEngine.runnerNames(for: name, count: runnerCount).map { runner in
            guard let token = tokens[runner] else {
                throw RuntimeWatchError.registrationFailed(vm: name, stderr: "no GitLab runner token for \(runner)")
            }
            return (runner, token)
        }
    }
}
