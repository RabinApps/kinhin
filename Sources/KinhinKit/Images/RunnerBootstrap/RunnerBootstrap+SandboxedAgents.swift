import Foundation

// MARK: - `runner_sandbox` for the forges without a runner-user layout

/// GitLab, Buildkite, Azure DevOps and Bitbucket under `runner_sandbox`: runner N is user `kinhin-rN` with a fresh
/// private copy of the agent in `/opt/kinhin-runners/<name>`. Its secret reaches it on a pipe from the shell builtin
/// `printf`, so it is in no argument list and no file. Every directory is prepared before any runner starts.
extension RunnerBootstrap {
    static let sandboxedRunnersBase = "/opt/kinhin-runners"

    /// What each runner gets of the baked agent.
    enum SandboxedAgentFiles {
        /// One binary (a shell word).
        case binary(String)
        /// A whole install directory (a shell word).
        case tree(String)
    }

    static func sandboxedGitLabScript(instance: String, runners: [(name: String, token: String)], binary: String)
        -> String
    {
        var url = instance
        while url.hasSuffix("/") { url.removeLast() }
        // As in `gitlabRegistrationScript`: one job, then the runner deletes itself with its token on curl's stdin.
        let run = """
            exec > runner.log 2>&1
            IFS= read -r CI_SERVER_TOKEN || true
            export CI_SERVER_TOKEN
            export CI_SERVER_URL="$1"
            ./gitlab-runner run-single --description "$2" --executor shell \\
              --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1 < /dev/null
            for attempt in 1 2 3 4 5; do
              printf %s "$CI_SERVER_TOKEN" |
                curl -fsS -X DELETE "$1/api/v4/runners" -F "token=<-" >/dev/null && break
              sleep 2
            done
            """
        return sandboxedAgentsScript(
            names: runners.map(\.name), files: .binary(binary),
            starts: runners.enumerated().map { index, runner in
                sandboxedStart(user: index + 1, secret: runner.token, run: run, arguments: [url, runner.name])
            })
    }

    static func sandboxedBuildkiteScript(
        token: String, tags: [String], runnerNames: [String], ephemeral: Bool, binary: String,
        acquireJob: String? = nil, settleSeconds: Int = 5
    ) -> String {
        let lifetime = ephemeral ? " --disconnect-after-job" : ""
        let run = """
            exec > agent.log 2>&1
            IFS= read -r BUILDKITE_AGENT_TOKEN || true
            export BUILDKITE_AGENT_TOKEN
            if [ -n "$3" ]; then export BUILDKITE_AGENT_ACQUIRE_JOB="$3"; fi
            exec ./buildkite-agent start --name "$1" --tags "$2"\(lifetime) \\
              --build-path "$PWD/builds" --plugins-path "$PWD/plugins" < /dev/null
            """
        let tagList = tags.joined(separator: ",")
        return sandboxedAgentsScript(
            names: runnerNames, files: .binary(binary),
            starts: runnerNames.enumerated().map { index, runner in
                sandboxedStart(
                    user: index + 1, secret: token, run: run, arguments: [runner, tagList, acquireJob ?? ""])
            },
            settleSeconds: settleSeconds, log: "agent.log")
    }

    static func sandboxedAzureScript(
        organization: String, token: String, pool: String, runnerNames: [String], capabilities: [String],
        template: String, ephemeral: Bool
    ) -> String {
        // Capabilities are not secret: they travel as `env` assignments, which survive sudo's `env_reset`.
        let environment =
            capabilities.isEmpty ? "" : "env " + capabilities.map(ShellWord.singleQuoted).joined(separator: " ") + " "
        let register = """
            IFS= read -r VSTS_AGENT_INPUT_TOKEN || true
            export VSTS_AGENT_INPUT_TOKEN
            exec ./config.sh --unattended --url "$1" --auth pat --pool "$2" --agent "$3" --replace --acceptTeeEula \\
              --work "$PWD/_work" > agent.log 2>&1
            """
        let once = ephemeral ? " --once" : ""
        let run = "exec ./run.sh\(once) >> agent.log 2>&1 < /dev/null"
        let starts = runnerNames.enumerated().map { index, runner in
            let user = RunnerUser(index: index + 1).name
            return """
                if ! printf '%s' \(ShellWord.singleQuoted(token)) | kinhin_as \(user) \(environment)bash -c \(ShellWord.singleQuoted(register)) bash \
                \(ShellWord.singleQuoted(organization)) \(ShellWord.singleQuoted(pool)) \(ShellWord.singleQuoted(runner)); then
                  echo "error: azure pipelines agent '\(ShellWord.doubleQuoteSafe(runner))' failed to register:" >&2
                  tail -n 40 agent.log >&2
                  exit 1
                fi
                kinhin_start \(user) \(environment)bash -c \(ShellWord.singleQuoted(run)) >/dev/null 2>&1 < /dev/null &
                """
        }
        return sandboxedAgentsScript(names: runnerNames, files: .tree(template), starts: starts)
    }

    /// `template` is a Linux install of the runner package with its JDK (`jdk/bin/java`).
    static func sandboxedBitbucketScript(
        runners: [(name: String, bundle: String)], template: String, startupGrace: Int = 5
    ) -> String {
        // The runner takes the OAuth secret as an argument; in its own PID namespace no other job can list it.
        let run = """
            exec > runner.log 2>&1
            IFS="|" read -r WORKSPACE_UUID REPOSITORY_UUID RUNNER_UUID OAUTH_CLIENT_ID OAUTH_CLIENT_SECRET || true
            export JAVA_HOME="$PWD/jdk"
            export PATH="$JAVA_HOME/bin:$PATH"
            mkdir -p work
            set -- ./bin/start.sh --accountUuid "$WORKSPACE_UUID" --runnerUuid "$RUNNER_UUID" \\
              --OAuthClientId "$OAUTH_CLIENT_ID" --OAuthClientSecret "$OAUTH_CLIENT_SECRET" \\
              --workingDirectory "$PWD/work" --runtime linux-shell
            if [ -n "$REPOSITORY_UUID" ]; then set -- "$@" --repositoryUuid "$REPOSITORY_UUID"; fi
            exec "$@" < /dev/null
            """
        return sandboxedAgentsScript(
            names: runners.map(\.name), files: .tree(template),
            starts: runners.enumerated().map { index, runner in
                sandboxedStart(user: index + 1, secret: runner.bundle, run: run, arguments: [])
            },
            settleSeconds: startupGrace, log: "runner.log")
    }

    /// One runner's start line, its `secret` on stdin.
    private static func sandboxedStart(user: Int, secret: String, run: String, arguments: [String]) -> String {
        let words = arguments.map(ShellWord.singleQuoted).joined(separator: " ")
        return "printf '%s' \(ShellWord.singleQuoted(secret)) | kinhin_start \(RunnerUser(index: user).name) bash -c "
            + "\(ShellWord.singleQuoted(run)) bash \(words) >/dev/null 2>&1 &"
    }

    /// The common script. `starts[i]` runs in runner i's directory. With `settleSeconds`, a runner that has exited
    /// non-zero by then fails the script with its `log`.
    private static func sandboxedAgentsScript(
        names: [String], files: SandboxedAgentFiles, starts: [String], settleSeconds: Int? = nil, log: String = ""
    ) -> String {
        var setups = ""
        var launches = ""
        var checks = ""
        for (index, name) in names.enumerated() {
            let user = RunnerUser(index: index + 1)
            let dir = "\(sandboxedRunnersBase)/\(ShellWord.singleQuoted(name))"
            let copy: String
            switch files {
            case .binary(let path): copy = "$kinhin_sudo cp \(path) \(dir)/"
            case .tree(let path): copy = "$kinhin_sudo cp -a \(path)/. \(dir)/"
            }
            // Removed and copied while root owns it, then handed over: nothing a previous runner left survives,
            // and no root write goes through a link a runner user made.
            setups += """
                # Runner \(index + 1) of \(names.count), as \(user.name).
                # Registering again: whatever an earlier runner of this user left running goes first.
                $kinhin_sudo pkill -KILL -u \(user.name) 2>/dev/null || true
                $kinhin_sudo rm -rf \(dir)
                $kinhin_sudo mkdir -p \(dir)
                \(copy)
                \(runnerDirectorySetupScript(user: user, directory: "\(sandboxedRunnersBase)/\(name)", template: nil))

                """
            launches += """
                cd \(dir)
                \(starts[index])
                pid_\(index)=$!

                """
            guard settleSeconds != nil else { continue }
            checks += """
                if ! kill -0 "$pid_\(index)" 2>/dev/null; then
                  status=0
                  wait "$pid_\(index)" || status=$?
                  if [ "$status" -ne 0 ]; then
                    echo "runner "\(ShellWord.singleQuoted(name))" exited immediately (status $status):"
                    tail -n 20 \(dir)/\(log)
                    exit 1
                  fi
                fi

                """
        }
        if let settleSeconds { checks = "sleep \(settleSeconds)\n" + checks }
        return """
            set -euo pipefail
            \(runnerUserPrelude)
            \(sandboxPrelude)

            \(setups)# Every directory is ready; now start serving jobs.
            \(launches)\(checks)echo "\(names.count) sandboxed runner(s) started"
            """
    }
}
