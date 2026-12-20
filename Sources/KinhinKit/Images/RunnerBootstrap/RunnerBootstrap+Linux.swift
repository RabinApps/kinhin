import Foundation

/// Scripts injected into Linux VMs and containers over SSH to turn them into
/// GitHub, Gitea, GitLab, Buildkite, Azure DevOps and Bitbucket runners.
extension RunnerBootstrap {
    // MARK: - Linux (Apple container runtime)

    /// Installs, via apt, whichever of the given tools the base image lacks.
    /// Minimal images (ubuntu:24.04) ship neither curl nor CA certificates,
    /// and every download step below needs them. `tools` pairs a command
    /// to look for with the package that provides it. Idempotent: a no-op
    /// once everything is present (containers run as root — no sudo).
    ///
    /// The append must stay a *single* assignment word: `need="$need pkg"`.
    /// Written as two words (`need=""$need "pkg"`) bash reads the first as an
    /// assignment prefix and runs `pkg` itself — so a bare base image dies with
    /// `curl: command not found` (127) instead of installing curl.
    static func linuxPrerequisitesScript(
        tools: [(command: String, package: String)], libraries: [String] = []
    ) -> String {
        let checks = tools.map { t in
            "command -v \(t.command) >/dev/null 2>&1 || need=\"$need \(t.package)\""
        }
        return
            ([
                "# prerequisites (minimal base images lack them)",
                "need=\"\"",
            ] + checks + libraryPrerequisiteChecks(libraries) + [
                "[ -e /etc/ssl/certs/ca-certificates.crt ] || need=\"$need ca-certificates\"",
                "if [ -n \"$need\" ]; then",
                "  export DEBIAN_FRONTEND=noninteractive",
                "  apt-get update -qq",
                "  apt-get install -y --no-install-recommends $need",
                "fi",
            ]).joined(separator: "\n")
    }

    /// Stops any process that runs `executable` (matched on the first word's base name, as a fixed string) with
    /// `arguments` as its leading arguments, and fails the script if one survives five seconds. Nothing else is
    /// matched: text in another process's arguments, or in this script's own `bash -c` command line, never is. It
    /// reads `/proc` instead of calling `pkill`, which minimal images lack, and does nothing where there is no
    /// `/proc` (a macOS guest is a fresh clone). `stop_signal` sends the signal itself first, then, when the script
    /// is not root, through `sudo -n`: in a guest with per-runner Unix users each agent runs as its own `kinhin-rN`,
    /// which a plain `kill` from the SSH user (`admin` in a Tart Linux guest) cannot signal.
    static func stopLeftoverAgentScript(executable: String, arguments: [String] = []) -> String {
        """
        stop_signal() {
          kill "$1" 2>/dev/null && return 0
          [ "$(id -u)" -ne 0 ] || return 1
          sudo -n kill "$1" 2>/dev/null
        }
        stop_agent() {
          [ -d /proc/self ] || return 0
          wanted="$1"
          shift
          wanted_args="$*"
          for attempt in 1 2 3 4 5 6; do
            found=""
            for dir in /proc/[0-9]*; do
              pid="${dir#/proc/}"
              [ "$pid" != "$$" ] || continue
              line=$(tr '\\0' ' ' < "$dir/cmdline" 2>/dev/null) || continue
              first="${line%% *}"
              [ "${first##*/}" = "$wanted" ] || continue
              rest="${line#"$first"}"
              if [ -n "$wanted_args" ]; then
                case "$rest" in
                  " $wanted_args"|" $wanted_args "*) ;;
                  *) continue ;;
                esac
              fi
              found=1
              stop_signal "$pid" || true
            done
            [ -n "$found" ] || return 0
            # The sixth pass is a last scan after the fifth wait, so an agent that exits in it is not reported.
            [ "$attempt" = 6 ] || sleep 1
          done
          echo "an earlier $wanted $wanted_args is still running" >&2
          return 1
        }
        stop_agent \(([executable] + arguments).map(shellQuote).joined(separator: " "))
        """
    }

    // MARK: - Linux runner agent installers (baked into images)

    /// Installs the GitHub Actions runner agent into a Linux image for the
    /// Apple-container runtime (baked during `kinhin image prepare` when a
    /// GitHub credential exists). Mirrors installScript but for Linux tarballs.
    static func linuxGitHubAgentInstallScript(version: String, arch: String = "arm64", caBundlePath: String? = nil)
        -> String
    {
        let caExport: String
        if let caBundlePath = caBundlePath {
            caExport = """
                if [ -f \(shellQuote(caBundlePath)) ]; then
                  cp \(shellQuote(caBundlePath)) /etc/ssl/certs/kinhin-ca.pem 2>/dev/null || true
                  export NODE_EXTRA_CA_CERTS=/etc/ssl/certs/kinhin-ca.pem
                  export GIT_SSL_CAINFO=/etc/ssl/certs/kinhin-ca.pem
                  export SSL_CERT_FILE=/etc/ssl/certs/kinhin-ca.pem
                fi

                """
        } else {
            caExport = ""
        }
        // The density copies run in the *guest's* bash, so `{2..10}` and
        // `$index` must reach it verbatim. Swift's spelling (`2...10`,
        // `\(index)`) bakes a single `/opt/actions-runner-(Function)`
        // directory instead: `index` resolves to Darwin's C function.
        return """
            set -euo pipefail
            \(linuxPrerequisitesScript(tools: [("curl", "curl"), ("tar", "tar"), ("gzip", "gzip")]))
            mkdir -p /opt/actions-runner
            cd /opt/actions-runner
            if [ ! -x config.sh ]; then
              if [ ! -x ./config.sh ]; then
                \(githubRunnerDownloadScript(version: version, platform: "linux-\(arch)", file: "runner.tar.gz").replacingOccurrences(of: "\n", with: "\n  "))
                tar xzf runner.tar.gz
                rm runner.tar.gz
                ./bin/installdependencies.sh || echo "warning: installdependencies.sh reported issues"
              fi
            fi
            \(caExport)cd /opt/actions-runner
            for index in {2..10}; do
              mkdir -p "/opt/actions-runner-$index"
              cp -a /opt/actions-runner/. "/opt/actions-runner-$index/"
            done
            echo "linux actions-runner v\(version) installed"
            """
    }

    /// Installs the Gitea runner into a Linux image for the Apple-container
    /// runtime (baked during `kinhin image prepare` when a Gitea credential
    /// exists). Mirrors installScript but for Linux xz-compressed runners.
    static func linuxGiteaRunnerInstallScript(version: String, arch: String = "arm64") -> String {
        """
        set -euo pipefail
        \(linuxPrerequisitesScript(tools: [("curl", "curl"), ("xz", "xz-utils")]))
        if [ ! -x /opt/gitea-runner/gitea-runner ]; then
          mkdir -p /opt/gitea-runner
          cd /opt/gitea-runner
          \(giteaRunnerDownloadScript(version: version, platform: "linux-\(arch)", file: "runner.xz").replacingOccurrences(of: "\n", with: "\n  "))
          xz -d --no-sparse runner.xz
          chmod +x runner
          mv runner gitea-runner
          ./gitea-runner --version
        fi
        echo "linux gitea-runner v\(version) installed"
        """
    }

    // MARK: - Linux container registration scripts

    /// GitHub registration inside a Linux container. The agent directory is
    /// baked at /opt/actions-runner; registration runs as root (the default
    /// container user), so config.sh needs --runasservice=false semantics —
    /// plain unattended registration + foreground nohup run.sh, same shape
    /// as the VM script.
    static func linuxGitHubRegistrationScript(
        configureURL: String,
        token: String,
        labels: [String],
        ephemeral: Bool,
        name: String,
        runnerCount: Int = 1,
        isolatedUsers: Bool = true,
        runnerUserSudo: Bool = false,
        sandbox: Bool = false
    ) -> String {
        if isolatedUsers && (runnerCount > 1 || sandbox) {
            // Same cleanup as the shared layout; the runner users are created by the isolated body.
            return """
                set -euo pipefail
                export RUNNER_ALLOW_RUNASROOT=1
                \(stopLeftoverAgentScript(executable: "Runner.Listener"))

                \(isolatedGitHubRegistrationBody(
                    configureURL: configureURL, token: token, labels: labels, ephemeral: ephemeral, name: name,
                    runnerCount: runnerCount, templateDirectory: "/opt/actions-runner",
                    directory: { "/opt/actions-runner-\($0)" }, workDirectory: { "/opt/work-\($0)" },
                    runnerUserSudo: runnerUserSudo, sandbox: sandbox))
                """
        }
        let labelList = labels.joined(separator: ",")
        let ephemeralFlag = ephemeral ? "--ephemeral " : ""
        var blocks = ""
        for index in 1...max(1, runnerCount) {
            let runnerName = runnerCount == 1 ? name : "\(name)-r\(index)"
            let dir = runnerCount == 1 ? "/opt/actions-runner" : "/opt/actions-runner-\(index)"
            blocks += """
                # GitHub runner \(index) of \(max(1, runnerCount))
                mkdir -p "\(dir)"
                cd "\(dir)"
                if [ ! -x ./config.sh ]; then
                  cp -a /opt/actions-runner/. "\(dir)" 2>/dev/null || true
                fi
                if [ -f .runner ]; then
                  ./config.sh remove --token \(shellQuote(token)) >/dev/null 2>&1 || true
                fi
                ./config.sh --url \(shellQuote(configureURL)) \\
                            --token \(shellQuote(token)) \\
                            --labels \(shellQuote(labelList)) \\
                            --name \(shellQuote(runnerName)) \\
                            --unattended \\
                            --replace \\
                            \(ephemeralFlag)--work /opt/work-\(index) >/dev/null
                nohup ./run.sh > run-\(index).log 2>&1 < /dev/null &

                """
        }
        return """

            set -euo pipefail
            # Containers run as root, which the runner refuses unless allowed.
            export RUNNER_ALLOW_RUNASROOT=1
            # An agent left from an earlier registration (this container is being registered again) would hold
            # the runner's session and make the new one fail to connect.
            \(stopLeftoverAgentScript(executable: "Runner.Listener"))

            \(blocks)
            """
    }

    /// Gitea/Forgejo registration inside a guest (a Linux container, or a Tart VM of either OS). Forgejo shares the
    /// Gitea runner binary. `agentDirectory` is where the bake put `gitea-runner` ("/opt/gitea-runner" in a
    /// container, "$HOME/gitea-runner" in a VM); it is expanded by the guest's shell. Each runner gets its own
    /// `run-N` directory beside the binary, because `register` writes `.runner` into the working directory and the
    /// daemon reads it from there. The `gitea-runner` CLI has `register` and `daemon` only (no `run`, no `remove`).
    static func linuxGiteaRegistrationScript(
        instance: String,
        token: String,
        labels: [String],
        name: String,
        runnerCount: Int = 1,
        agentDirectory: String = "/opt/gitea-runner",
        isolatedUsers: Bool = true,
        runnerUserSudo: Bool = false,
        sandbox: Bool = false,
        ephemeral: Bool = false
    ) -> String {
        if isolatedUsers && (runnerCount > 1 || sandbox) {
            return """
                set -euo pipefail
                \(stopLeftoverAgentScript(executable: "gitea-runner", arguments: ["daemon"]))

                \(isolatedGiteaRegistrationBody(
                    instance: instance, token: token, labels: labels, name: name, runnerCount: runnerCount,
                    agentDirectory: agentDirectory, runnerUserSudo: runnerUserSudo, sandbox: sandbox, ephemeral: ephemeral))
                """
        }
        let labelList = labels.joined(separator: ",")
        let count = max(1, runnerCount)
        let ephemeralFlag = ephemeral ? "--ephemeral " : ""
        var blocks = ""
        for index in 1...count {
            let runnerName = count == 1 ? name : "\(name)-r\(index)"
            // The token goes to a file that `register` reads with `--token-file`, so the register argv holds only the
            // path. The file is owner-only (umask 077) and removed after register.
            let register = giteaRegisterCommand(
                """
                "\(agentDirectory)/gitea-runner" register --no-interactive \(ephemeralFlag)\\
                    --instance \(shellQuote(instance)) \\
                    --token-file .kinhin-token \\
                    --labels \(shellQuote(labelList)) \\
                    --name \(shellQuote(runnerName))
                """, ephemeral: ephemeral)
            blocks += """
                # Gitea/Forgejo runner \(index) of \(count)
                mkdir -p "\(agentDirectory)/run-\(index)"
                cd "\(agentDirectory)/run-\(index)"
                rm -f .runner
                (umask 077; printf '%s' \(shellQuote(token)) > .kinhin-token)
                \(register)
                rm -f .kinhin-token
                # Keep a copy of each task's log in joblogs/ as the job runs: the Gitea API has no log, and kinhin
                # streams these files into the pipeline view.
                mkdir -p joblogs
                printf 'log:\\n  job:\\n    dir: "%s/joblogs"\\n' "$PWD" > config.yaml
                nohup "\(agentDirectory)/gitea-runner" daemon --config config.yaml > daemon.log 2>&1 < /dev/null &

                """
        }
        return """
            set -euo pipefail
            # A daemon left from an earlier registration would keep running beside the new one.
            \(stopLeftoverAgentScript(executable: "gitea-runner", arguments: ["daemon"]))

            \(blocks)
            """
    }

    // MARK: - Linux JIT registration (GitHub Actions scale-set tokens)

    /// JIT-config registration inside a Linux container (GitHub Actions
    /// scale-set tokens). Same shape as the VM script but rooted at
    /// /opt/actions-runner.
    static func linuxJitRegistrationScript(
        encodedJitConfig: String,
        name: String,
        workFolder: String = "/opt/work",
        agentDirectory: String = "/opt/actions-runner",
        pidFile: String? = nil
    ) -> String {
        let pidSetup =
            pidFile.map {
                "mkdir -p \(shellQuote(URL(fileURLWithPath: $0).deletingLastPathComponent().path)); echo $! > \(shellQuote($0))"
            } ?? ""
        return """
            set -euo pipefail
            # Containers run as root, which the runner refuses ("Must not run interactively
            # with sudo") unless allowed.
            export RUNNER_ALLOW_RUNASROOT=1
            mkdir -p \(shellQuote(agentDirectory))
            cd \(shellQuote(agentDirectory))
            if [ ! -x ./config.sh ]; then
              cp -a /opt/actions-runner/. . 2>/dev/null || true
            fi
            # JIT runners are already registered by the scale-set API; config.sh does not
            # take --jitconfig, run.sh does (the work folder was fixed at generate time).
            nohup ./run.sh --jitconfig \(shellQuote(encodedJitConfig)) > run.log 2>&1 &
            runner_pid=$!
            \(pidSetup)
            # A runner that dies at once (bad config, job already cancelled) must fail
            # registration with its own output, not look started.
            sleep 2
            if ! kill -0 "$runner_pid" 2>/dev/null; then
              echo "runner exited immediately:"
              tail -n 20 run.log
              exit 1
            fi
            echo "runner started"
            """
    }
}
