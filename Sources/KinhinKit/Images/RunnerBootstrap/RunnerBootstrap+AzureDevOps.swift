import Foundation

// MARK: - Azure Pipelines agent

extension RunnerBootstrap {
    /// Installs the Azure Pipelines agent into the macOS base image, as the
    /// template every runner copies.
    static func azureAgentInstallScript(version: String) -> String {
        """
        set -euo pipefail

        # Azure Pipelines agent (each runner clones it; one job per run.sh --once).
        if [ ! -x "$HOME/azure-agent/config.sh" ]; then
          mkdir -p "$HOME/azure-agent"
          cd "$HOME/azure-agent"
          \(azureAgentDownloadScript(version: version, platform: "osx-arm64", file: "agent.tar.gz").replacingOccurrences(of: "\n", with: "\n  "))
          tar xzf agent.tar.gz
          rm agent.tar.gz
          echo "azure pipelines agent v\(version) installed"
        else
          echo "azure pipelines agent already installed"
        fi
        """
    }

    /// Installs the Azure Pipelines agent and its system dependencies (ICU and
    /// friends, via the agent's own script) into a Linux image. `platform` is
    /// "linux-arm64", or "linux-x64" for emulated bakes.
    static func linuxAzureAgentInstallScript(version: String, platform: String = "linux-arm64") -> String {
        """
        set -euo pipefail
        \(linuxPrerequisitesScript(tools: [("curl", "curl"), ("git", "git")]))
        if [ ! -x /opt/azure-agent/config.sh ]; then
          mkdir -p /opt/azure-agent
          cd /opt/azure-agent
          \(azureAgentDownloadScript(version: version, platform: platform, file: "agent.tar.gz").replacingOccurrences(of: "\n", with: "\n  "))
          tar xzf agent.tar.gz
          rm agent.tar.gz
          ./bin/installdependencies.sh
          ./bin/Agent.Listener --version
        fi
        echo "linux azure pipelines agent v\(version) installed"
        """
    }

    /// How a runtime copies the installed agent into a per-runner directory:
    /// an agent keeps its registration in its own directory, so every runner
    /// needs its own copy.
    enum AgentCopy {
        /// APFS clone (`cp -c`): instant and free on macOS.
        case apfsClone
        /// Plain archive copy (Linux).
        case archive
        /// Guest-adaptive (tart VMs can be macOS or Linux guests): try the
        /// APFS clone and fall back to a plain copy when the guest rejects
        /// it. The fallback wipes the target first — a failed `cp` may have
        /// left a partial directory behind.
        case vmGuest

        /// The shell that copies `template` to `dir` (both shell words).
        func copyLine(template: String, dir: String) -> String {
            switch self {
            case .apfsClone:
                return "cp -cR \(template) \(dir)"
            case .archive:
                return "cp -a \(template) \(dir)"
            case .vmGuest:
                return """
                    if ! cp -cR \(template) \(dir) 2>/dev/null; then
                      rm -rf \(dir)
                      cp -a \(template) \(dir)
                    fi
                    """
            }
        }
    }

    /// Starts one Azure Pipelines agent per runner name. Each runner copies
    /// the installed agent (`template`) into `baseDir/<name>` and registers it
    /// in the foreground (`config.sh --unattended`, the PAT handed over in
    /// `VSTS_AGENT_INPUT_TOKEN` for that one command only, never a command
    /// line), so a registration failure fails this script: it exits non-zero
    /// with the tail of `agent.log` on stderr instead of vanishing into a
    /// background shell. The registered agent then runs in the background
    /// (`run.sh --once` when `ephemeral`, plain `run.sh` otherwise).
    /// `capabilities` (`name=value`, names already valid environment variable
    /// names) and `extraEnvironment` (for the runtime, e.g. allowing root in
    /// containers) are exported before registration so the agent advertises them.
    ///
    /// The PAT never outlives registration in the guest: `tok` is unset as soon
    /// as `config.sh` returns, so job code cannot read it from a waiting shell.
    /// The agent does not remove itself afterwards; the host deletes its record
    /// once it has gone offline (`AgentPresence`), which is also the "finished"
    /// signal the engine's ephemeral watch waits for.
    ///
    /// With `holdBeforeJob` (`isolation: strict`, one runner) the job waits in the guest until the host has disabled
    /// the agent (see `RunnerBootstrap+AzureHold.swift`).
    ///
    /// `template` and `baseDir` are shell words (already quoted, or `$HOME/…`).
    static func azureRegistrationScript(
        organization: String, token: String, pool: String, runnerNames: [String], capabilities: [String],
        template: String, baseDir: String, copy: AgentCopy, ephemeral: Bool = true, extraEnvironment: [String] = [],
        holdBeforeJob: Bool = false
    ) -> String {
        let exports = (extraEnvironment + capabilities).map { "export \(ShellWord.singleQuoted($0))" }.joined(
            separator: "\n")
        let run =
            holdBeforeJob
            ? azureHeldRun : ephemeral ? "./run.sh --once < /dev/null || true" : "./run.sh < /dev/null || true"
        let hold = holdBeforeJob ? "\n\(azureHoldSetup)" : ""
        var blocks = ""
        for (index, runner) in runnerNames.enumerated() {
            let dir = "\(baseDir)/\(ShellWord.singleQuoted(runner))"
            blocks += """
                # Azure Pipelines agent \(index + 1) of \(runnerNames.count)
                mkdir -p \(baseDir)
                rm -rf \(dir)
                \(copy.copyLine(template: template, dir: dir))
                cd \(dir)
                tok=\(ShellWord.singleQuoted(token))
                rc=0
                VSTS_AGENT_INPUT_TOKEN="$tok" ./config.sh --unattended --url \(ShellWord.singleQuoted(organization)) --auth pat \\
                  --pool \(ShellWord.singleQuoted(pool)) --agent \(ShellWord.singleQuoted(runner)) --replace --acceptTeeEula \\
                  --work "$PWD/_work" > agent.log 2>&1 < /dev/null || rc=$?
                if [ "$rc" -ne 0 ]; then
                  echo "error: azure pipelines agent '\(ShellWord.doubleQuoteSafe(runner))' failed to register (config.sh exit $rc):" >&2
                  tail -n 40 agent.log >&2
                  exit 1
                fi
                unset tok\(hold)
                nohup /bin/bash -c \(ShellWord.singleQuoted(run)) azure-agent >> agent.log 2>&1 &
                echo $! > agent.pid

                """
        }
        return """
            set -euo pipefail
            \(exports)

            \(blocks)echo "\(runnerNames.count) azure pipelines agent(s) started"
            """
    }

    /// `azureRegistrationScript` for a guest with several runners: each agent runs as its own Unix user (see
    /// `RunnerBootstrap+RunnerUser.swift`) from `baseDirectory/<name>`, a copy of `templateDirectory` that root
    /// makes and hands to that user. The directory is wiped first, as the shared layout does, so `config.sh` never
    /// finds an earlier configuration. Every runner registers before any starts, with the PAT handed over in a
    /// secret file that becomes `VSTS_AGENT_INPUT_TOKEN`, so it is in no argv. `capabilities` are exported and
    /// forwarded to the runner users. The script fails when a started agent exits during start-up (an `ephemeral`
    /// one may already have run its job and exited cleanly). Paths may start with `~/` (see `guestPathWord`).
    static func isolatedAzureRegistrationScript(
        organization: String, token: String, pool: String, runnerNames: [String], capabilities: [String],
        templateDirectory: String, baseDirectory: String = "/opt/azure-agents", ephemeral: Bool = true,
        runnerUserSudo: Bool = false
    ) -> String {
        let names = capabilities.map { String($0.prefix { $0 != "=" }) }
        let exports = capabilities.map { "export \(ShellWord.singleQuoted($0))" }.joined(separator: "\n")
        let register =
            "./config.sh --unattended --url \"$1\" --auth pat --pool \"$2\" --agent \"$3\" --replace "
            + "--acceptTeeEula --work \"$PWD/_work\""
        let run = ephemeral ? "exec ./run.sh --once" : "exec ./run.sh"
        var setups: [String] = []
        var registrations: [String] = []
        var starts: [String] = []
        var agents: [StartedRunnerUserAgent] = []
        for (offset, runner) in runnerNames.enumerated() {
            let user = RunnerUser(index: offset + 1)
            let directory = "\(baseDirectory)/\(runner)"
            setups.append(
                """
                $kinhin_sudo rm -rf \(guestPathWord(directory))
                \(runnerDirectorySetupScript(
                    user: user, directory: directory, template: templateDirectory, sudo: runnerUserSudo))
                """)
            registrations.append(
                """
                # Azure Pipelines agent \(offset + 1) of \(runnerNames.count), as \(user.name).
                \(runnerUserRunScript(
                    user: user, directory: directory, command: register, arguments: [organization, pool, runner],
                    secret: RunnerUserSecret(variable: "VSTS_AGENT_INPUT_TOKEN", value: token), log: "agent.log",
                    failure: "error: azure pipelines agent \(runner) failed to register:"))
                \(credentialLockdownScript(user: user))
                """)
            starts.append(
                runnerUserStartScript(
                    user: user, directory: directory, command: run, log: "agent.log", pidFile: "agent.pid"))
            agents.append(
                StartedRunnerUserAgent(
                    user: user, label: "azure pipelines agent \(runner)", directory: directory, log: "agent.log"))
        }
        return """
            set -euo pipefail
            \(exports)
            \(runnerUserPrelude)
            \(runnerUserForwardEnvScript(names))

            # One Unix user per runner: its agent directory, _work and credentials are its own.
            \(setups.joined(separator: "\n"))
            # Register every runner before any starts serving jobs.
            \(registrations.joined(separator: "\n"))
            \(starts.joined(separator: "\n"))
            \(runnerUserStartCheckScript(agents, cleanExitIsSuccess: ephemeral))
            echo "\(runnerNames.count) azure pipelines agent(s) started"
            """
    }
}
