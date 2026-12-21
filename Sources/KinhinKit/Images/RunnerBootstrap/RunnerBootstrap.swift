import Foundation

/// Scripts injected into VMs over SSH to turn them into GitHub, Gitea, GitLab, Buildkite, Azure DevOps and Bitbucket runners.
enum RunnerBootstrap {
    /// The tools every baked image needs that no agent download installs:
    /// `actions/checkout` and `git ls-files` run git, workflow scripts pipe
    /// through jq, setup actions unpack with unzip, and `runner_user_sudo`
    /// needs sudo (and its `visudo`). Both Linux bake paths install them before any agent —
    /// `LinuxImageBaker` for the containers (plain apt, root) and the tart
    /// Linux guest in `ImagePreparer` (passwordless sudo, admin user) — so
    /// parity between the two lives in this one list.
    static let ciPrerequisiteTools: [(command: String, package: String)] = [
        ("git", "git"), ("jq", "jq"), ("sudo", "sudo"), ("unzip", "unzip"),
    ]

    /// The default Linux container image is also the step image for Bitbucket's
    /// strict outside runner, which needs zsh and rsync during guest preparation.
    static let linuxContainerStepTools: [(command: String, package: String)] = [
        ("zsh", "zsh"), ("rsync", "rsync"),
    ]

    /// Libraries every baked Linux image needs. They have no command to look for, so dpkg is asked. The pnpm
    /// binary `pnpm/action-setup` downloads does not load without libatomic1.
    static let ciPrerequisiteLibraries = ["libatomic1"]

    /// One shell line per package in `libraries` that adds it to `need` unless dpkg has it installed.
    static func libraryPrerequisiteChecks(_ libraries: [String]) -> [String] {
        libraries.map {
            "dpkg-query -W -f='${Status}' \($0) 2>/dev/null | grep -q 'ok installed' || need=\"$need \($0)\""
        }
    }

    /// POSIX single-quote escaping for values interpolated into the scripts
    /// below (config-supplied URLs, names and labels, and the token). A value
    /// with a quote, space or `$(…)` stays one literal argument.
    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// `value` for use inside a double-quoted shell string (an `echo "…"` message): `$`, a backtick, `"` and `\`
    /// are escaped so nothing in it expands. Single quotes do not protect a value there, so `shellQuote` is not
    /// enough inside double quotes.
    static func doubleQuoteSafe(_ value: String) -> String {
        var out = ""
        for character in value {
            if "\\\"$`".contains(character) { out.append("\\") }
            out.append(character)
        }
        return out
    }

    /// Start one runner using an already-generated scale-set JIT config.
    /// The config is secret material: it is shell-quoted so it never becomes executable syntax, and it reaches
    /// `run.sh` through an owner-only file and its environment (`jitSingleStartScript`), never its arguments.
    ///
    /// `agentDirectory` is the per-runner agent directory the script `cd`s into before
    /// starting `run.sh`. For GitHub Actions Tart VMs it should match the
    /// layout `kinhin image prepare` bakes onto the base image: `~/actions-runner` for the
    /// first runner and `~/actions-runner-2..N` for the rest (the classic script and the
    /// image-bake step agree on this layout).
    ///
    /// `agentTemplate`, when non-nil, is the directory kinhin bakes as the runner template
    /// (usually `~/actions-runner`). If the target `agentDirectory` does not already contain
    /// a `config.sh`, the script copies the template into it. When the template copy fails
    /// (for example because the scale-set base image did not pre-bake `~/actions-runner`)
    /// *and* a `runnerVersion` is supplied, the script falls back to downloading the runner
    /// into `agentDirectory` instead of aborting — only the subsequent `run.sh` start
    /// can still fail. When no `runnerVersion` is supplied and the template is missing, the
    /// script still aborts later at `run.sh`, which is the existing behavior.
    static func jitRegistrationScript(
        encodedJitConfig: String,
        name: String,
        workFolder: String = "_work",
        agentDirectory: String = "~/actions-runner",
        agentTemplate: String? = nil,
        pidFile: String? = nil,
        caBundlePath: String? = nil,
        runnerVersion: String? = nil
    ) -> String {
        let agentDirectoryCommand = "agent_dir=\(guestPathWord(agentDirectory))"
        let agentMaterialization: String
        if let template = agentTemplate {
            let fallbackBlock: String
            if let version = runnerVersion {
                // Apple-silicon guest: `osx-arm64` is the asset GitHub
                // publishes (a bare `osx` URL 404s, and its digest marker
                // would never match).
                let download = githubRunnerDownloadScript(
                    version: version, platform: "osx-arm64", file: "runner.tar.gz")
                fallbackBlock = """
                        # The template copy can fail on scale-set base images that did not
                        # pre-bake ~/actions-runner. When a runner version is available, download
                        # the runner into the target dir instead of aborting — only the later
                        # run.sh start can still fail.
                        mkdir -p "$agent_dir"
                        cd "$agent_dir"
                        \(download)
                        tar xzf runner.tar.gz
                        rm -f runner.tar.gz
                        cd - >/dev/null
                    """
            } else {
                fallbackBlock = ""
            }
            agentMaterialization = """
                if [ ! -x "$agent_dir/config.sh" ]; then
                  mkdir -p "$agent_dir"
                  cp -a \(guestPathWord(template + "/.")) "$agent_dir/" 2>/dev/null || {
                    \(fallbackBlock)
                  }
                fi

                """
        } else {
            agentMaterialization = ""
        }
        let pidSetup =
            pidFile.map {
                "mkdir -p \(shellQuote(URL(fileURLWithPath: $0).deletingLastPathComponent().path)); echo $! > \(shellQuote($0))"
            } ?? ""
        let caEnvExports: String
        if let caBundlePath = caBundlePath {
            caEnvExports = """
                if [ -f \(shellQuote(caBundlePath)) ]; then
                  cp \(shellQuote(caBundlePath)) /etc/ssl/certs/kinhin-ca.pem 2>/dev/null || true
                  export NODE_EXTRA_CA_CERTS=/etc/ssl/certs/kinhin-ca.pem
                  export GIT_SSL_CAINFO=/etc/ssl/certs/kinhin-ca.pem
                  export SSL_CERT_FILE=/etc/ssl/certs/kinhin-ca.pem
                fi

                """
        } else {
            caEnvExports = ""
        }
        return """
            set -euo pipefail
            \(agentDirectoryCommand)
            \(agentMaterialization)
            \(caEnvExports)cd "$agent_dir"
            \(jitSingleStartScript(encodedJitConfig: encodedJitConfig))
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

    /// Where a JIT runner's encoded config waits for `run.sh`, in its agent directory.
    static let jitConfigFileName = ".kinhin-jitconfig"

    /// The `sh -c` body that starts a JIT runner from its config file (`$1`). JIT runners are already registered by
    /// the scale-set API (the work folder was fixed at generate time), so `config.sh` never runs; `run.sh` takes the
    /// config. The body reads the file into `ACTIONS_RUNNER_INPUT_JITCONFIG`, removes it and `exec`s `run.sh`: the
    /// runner's `CommandSettings` takes every `ACTIONS_RUNNER_INPUT_<arg>` in place of `--<arg>` and removes it from
    /// the environment its jobs inherit. The config is in no process's arguments, which `ps` shows to every user of
    /// the machine (and prints into a job log that runs it), and the file is gone before a job starts.
    static let jitConfigFileRunBody =
        "ACTIONS_RUNNER_INPUT_JITCONFIG=\"$(cat \"$1\")\"; export ACTIONS_RUNNER_INPUT_JITCONFIG; rm -f \"$1\"; "
        + "exec ./run.sh > run.log 2>&1 </dev/null"

    /// Starts one JIT runner from the current (agent) directory as the current user, detached. The config is written
    /// to an owner-only `.kinhin-jitconfig` with `printf`, a shell builtin, so no process gets it as an argument, and
    /// `jitConfigFileRunBody` hands it to `run.sh`. `$!` afterwards is `run.sh`'s pid (`nohup` and `sh` `exec` it).
    static func jitSingleStartScript(encodedJitConfig: String) -> String {
        """
        (umask 077; rm -f \(jitConfigFileName) && printf '%s' \(shellQuote(encodedJitConfig)) > \(jitConfigFileName))
        nohup sh -c \(shellQuote(jitConfigFileRunBody)) sh \(jitConfigFileName) >/dev/null 2>&1 </dev/null &
        """
    }

    /// `path` as one shell word: quoted, except that a leading `~/` becomes
    /// `"$HOME"/` (a quoted `~` is never expanded, so `'~/x'` names a
    /// directory literally called `~`).
    static func guestPathWord(_ path: String) -> String {
        path.hasPrefix("~/") ? "\"$HOME\"/" + shellQuote(String(path.dropFirst(2))) : shellQuote(path)
    }

    /// Installer for the GitHub Actions runner on macOS (called by
    /// `kinhin image prepare` when a GitHub credential exists). The bake runs
    /// one SSH session that starts in `$HOME`, so the download cd's into the
    /// agent directory registration later uses — extracted at `$HOME` the
    /// runner lands *beside* `~/actions-runner`, not in it.
    static func installScript(runnerVersion: String, runnerCount: Int = 1) -> String {
        """
        set -euo pipefail
        # Download and install the GitHub Actions runner
        if [ ! -x "$HOME/actions-runner/config.sh" ]; then
          mkdir -p "$HOME/actions-runner"
          cd "$HOME/actions-runner"
          \(githubRunnerDownloadScript(version: runnerVersion, platform: "osx-arm64", file: "runner.tar.gz").replacingOccurrences(of: "\n", with: "\n  "))
          tar xzf runner.tar.gz
          rm runner.tar.gz
          ./bin/installdependencies.sh
        fi
        """
    }

    /// Prepended to every registration script run in a tart VM. The runner agents it starts pass their PATH on to
    /// every job, and a non-login SSH session on macOS has only `/usr/bin:/bin:/usr/sbin:/sbin`: jobs could not find
    /// `kinhin-toolchain` (`/usr/local/bin`), Homebrew or mise's shims (found by the e2e per-job install on the Tart
    /// macOS lane). This gives the agents the login PATH: `path_helper` on macOS, then the toolchain directories that
    /// exist. Guest-agnostic: a Linux guest has no `path_helper` and keeps what it has.
    static let guestLoginPathPrelude = """
        if [ -x /usr/libexec/path_helper ]; then eval "$(/usr/libexec/path_helper -s)"; fi
        for kinhin_dir in /usr/local/bin /opt/homebrew/sbin /opt/homebrew/bin "$HOME/.local/share/mise/shims"; do
          case ":$PATH:" in *":$kinhin_dir:"*) ;; *) if [ -d "$kinhin_dir" ]; then PATH="$kinhin_dir:$PATH"; fi ;; esac
        done
        export PATH
        """

    /// Installer for the Gitea runner on macOS (called by
    /// `kinhin image prepare` when a Gitea credential exists). Same contract
    /// as `installScript`: into the directory `giteaRegistrationScript` cd's,
    /// leaving the executable `gitea-runner` it runs.
    ///
    /// The release asset is a single xz-compressed binary (no tar). Stock macOS
    /// has no `xz`, so it is decoded with the system's `compression_tool`
    /// (Apple's LZMA is the xz container). This script once ran `xz`, then
    /// `tar xf runner.tar` and the GitHub runner's `installdependencies.sh`
    /// (copied from the GitHub installer), so every macOS Gitea bake failed;
    /// found by the e2e Tart macOS lane.
    static func giteaRunnerInstallScript(version: String) -> String {
        """
        set -euo pipefail
        if [ ! -x "$HOME/gitea-runner/gitea-runner" ]; then
          mkdir -p "$HOME/gitea-runner"
          cd "$HOME/gitea-runner"
          \(giteaRunnerDownloadScript(version: version, platform: "darwin-arm64", file: "runner.xz").replacingOccurrences(of: "\n", with: "\n  "))
          \(macOSXZDecodeScript(from: "runner.xz", to: "gitea-runner"))
          ./gitea-runner --version
        fi
        """
    }

    /// Decodes the xz file `from` into the executable `to` with macOS's own `compression_tool` (stock macOS has no
    /// `xz`), removing the compressed file.
    static func macOSXZDecodeScript(from: String, to: String) -> String {
        "/usr/bin/compression_tool -decode -a lzma -i \(shellQuote(from)) -o \(shellQuote(to)) && rm -f \(shellQuote(from)) && chmod +x \(shellQuote(to))"
    }

    /// `./config.sh` with the registration token in its environment for that one command: `config.sh` reads
    /// `ACTIONS_RUNNER_INPUT_TOKEN` in place of `--token` (the runner's `CommandSettings` takes every
    /// `ACTIONS_RUNNER_INPUT_<arg>`), so the token is in no argv, which `ps` shows to every user of the machine. The
    /// scripts reach the guest on standard input, so the assignment is in no argv either. The environment of
    /// `config.sh` is still readable by its own user while it registers.
    static func githubConfigCommand(token: String) -> String {
        "ACTIONS_RUNNER_INPUT_TOKEN=\(shellQuote(token)) ./config.sh"
    }

    /// Register and start `runnerCount` runner processes in the VM. GitHub's
    /// model is one job per runner process, so density (many-to-one) comes
    /// from registering several runners, each with its own agent directory
    /// and work directory. `runnerCount = 1` produces exactly the classic
    /// single-runner script. `run.sh` runs in the foreground; because the
    /// SSH session must return, each runner is launched detached with nohup.
    ///
    /// `isolatedUsers` (default `true`) gives each runner of a multi-runner guest its own Unix user and directory
    /// (see `RunnerBootstrap+RunnerUser.swift`). It only applies when `runnerCount > 1`: a single runner keeps the
    /// classic script, because a guest with one runner has no other runner to be isolated from. The host runtime
    /// registers as the Mac's own user and must pass `isolatedUsers: false`. `runnerUserSudo` (`runner_user_sudo`,
    /// default off) gives each isolated runner user passwordless sudo.
    static func registrationScript(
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
        let labelList = labels.joined(separator: ",")
        let ephemeralFlag = ephemeral ? "--ephemeral " : ""

        guard runnerCount > 1 || sandbox else {
            return """
                set -euo pipefail
                cd ~/actions-runner

                # Register (idempotent: remove stale config first).
                if [ -f .runner ]; then
                  \(githubConfigCommand(token: token)) remove >/dev/null 2>&1 || true
                fi
                \(githubConfigCommand(token: token)) --url \(shellQuote(configureURL)) \\
                            --labels \(shellQuote(labelList)) \\
                            --name \(shellQuote(name)) \\
                            --unattended \\
                            --replace \\
                            \(ephemeralFlag)--work _work >/dev/null

                # Start serving jobs, detached from this SSH session.
                nohup ./run.sh > run.log 2>&1 &
                echo "runner started"
                """
        }

        if isolatedUsers {
            return """
                set -euo pipefail
                \(isolatedGitHubRegistrationBody(
                    configureURL: configureURL, token: token, labels: labels, ephemeral: ephemeral, name: name,
                    runnerCount: runnerCount, templateDirectory: "~/actions-runner",
                    directory: { "/opt/actions-runner-\($0)" }, workDirectory: { "_work-\($0)" },
                    runnerUserSudo: runnerUserSudo, sandbox: sandbox))
                """
        }

        // Every runner is registered before any is started: a started runner is
        // already executing job code as this user, which can read the environment
        // `config.sh` gets the registration token in. Registering first keeps
        // that token away from job processes.
        var registrations = ""
        var starts = ""
        for index in 1...runnerCount {
            let runnerName = "\(name)-r\(index)"
            // Runner 1 registers in the baked template; runners 2..N in their
            // own copies — the layout the JIT script and the Linux scripts use.
            // `~/actions-runner-1` is never created anywhere, so indexing
            // straight into a numbered directory fails at the very first `cd`.
            let dir = index == 1 ? "~/actions-runner" : "~/actions-runner-\(index)"
            // Materialize *before* the cd: the numbered copies only come into
            // existence by being copied out of the template, so `cd` first
            // aborts the whole script (`cd: …-2: No such file or directory`).
            let materialize =
                index == 1
                ? "mkdir -p ~/actions-runner"
                : """
                if [ ! -x \(dir)/config.sh ]; then
                  mkdir -p \(dir)
                  cp -a ~/actions-runner/. \(dir)/ 2>/dev/null || true
                  # Copied after runner 1 configured; left in place, the remove below deletes runner 1's registration.
                  rm -f \(dir)/.runner \(dir)/.runner_migrated \(dir)/.credentials \(dir)/.credentials_migrated \(dir)/.credentials_rsaparams
                fi
                """
            registrations += """
                # Runner \(index) of \(runnerCount).
                \(materialize)
                cd \(dir)
                runner_dir_\(index)="$PWD"
                if [ -f .runner ]; then
                  \(githubConfigCommand(token: token)) remove >/dev/null 2>&1 || true
                fi
                \(slotRegistrationScript(
                    index: index, runnerName: runnerName,
                    register: """
                        \(githubConfigCommand(token: token)) --url \(shellQuote(configureURL)) \\
                                    --labels \(shellQuote(labelList)) \\
                                    --name \(shellQuote(runnerName)) \\
                                    --unattended \\
                                    --replace \\
                                    \(ephemeralFlag)--work _work-\(index) >/dev/null
                        """))

                """
            // The recorded directory, not `dir`: the host runtime drops runner 1's `cd` (it is already there).
            starts += slotStartScript(
                index: index,
                start: """
                    cd "$runner_dir_\(index)"
                    nohup ./run.sh > run-\(index).log 2>&1 &
                    """)
        }
        return """
            set -euo pipefail

            # One runner agent directory per process (config.sh refuses shared dirs).
            \(registrations)\(noSlotRegisteredScript(runnerCount: runnerCount))
            # Now the registered runners start serving jobs.
            runners_started=0
            \(starts)echo "$runners_started runners started"
            """
    }

    /// Register and start a Gitea runner in a macOS VM. Mirrors `registrationScript`
    /// but for Gitea's runner binary and registration flow.
    static func giteaRegistrationScript(
        instance: String,
        token: String,
        labels: [String],
        name: String,
        runnerCount: Int = 1,
        isolatedUsers: Bool = true,
        runnerUserSudo: Bool = false
    ) -> String {
        // Same flow as the Linux guests: `gitea-runner` has `register` and `daemon` (no `run`, no `remove`), and
        // the macOS bake puts the binary at `$HOME/gitea-runner/gitea-runner`.
        linuxGiteaRegistrationScript(
            instance: instance, token: token, labels: labels, name: name, runnerCount: runnerCount,
            agentDirectory: "$HOME/gitea-runner", isolatedUsers: isolatedUsers, runnerUserSudo: runnerUserSudo)
    }

}
