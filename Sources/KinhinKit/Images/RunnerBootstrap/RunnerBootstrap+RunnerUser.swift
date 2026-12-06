import Foundation

// MARK: - Per-runner Unix users in shared guests

/// When several runners share one guest, each runs as its own Unix user (`kinhin-rN`), so one runner's agent
/// directory, `_work` and registration credentials are not readable by another runner. This is defence in depth:
/// the guest's SSH user keeps its passwordless sudo, and single-runner scripts never reach this code.
///
/// Layout for runner N of a multi-runner guest (`isolatedUsers` on the registration scripts):
/// - the agent directory is `/opt/actions-runner-N` (Gitea: `/opt/gitea-runner/run-N`), owned by `kinhin-rN`, with the
///   SSH user's primary group and mode 0750. `/opt` is traversable by everyone; the group lets the SSH user keep
///   reading `_diag` and the Gitea `joblogs` that kinhin streams. Other runner users are not in that group.
/// - `.credentials`, `.credentials_rsaparams` and `.runner` are chmod 0600 after registration (owner only).
/// - Runner processes start through `runuser -u` (Linux) or `sudo -H -u` (macOS). `kinhin_as` rewrites the caller's
///   PATH from the template home to the runner user's home and sets HOME and the mise, rustup and cargo variables.
/// - Toolchains are baked once, in the template home (`toolchainHomePaths`). Before a runner starts, its user gets its
///   own copy of that state (`toolchainHomeCopyScript`), so the runner user owns what it runs from. Homebrew
///   (`/opt/homebrew`) and `/usr/local/bin` are system-wide and stay shared.
/// - Disk: each runner user holds its own toolchain copy. On APFS it is a clone (cheap until written); on Linux it is a
///   reflink where the filesystem supports it, and a real copy otherwise.
///
/// The OS is detected in the guest (`uname -s`), because a Tart VM's guest OS is not known to the runtime and one
/// script serves both. Tradeoffs: a copy per runner user. Secrets (the registration token, the Gitea token and the JIT
/// config) never reach `sudo` or `runuser` in an argument: they travel in a per-runner file (`secretFileScript`), so
/// the system log sees only paths.
extension RunnerBootstrap {
    /// Toolchain state the bake keeps under the template home, relative to that home (the SSH user's `$HOME` in a Tart
    /// guest, root's in a container). Mise's data, state and config directories and rustup's and cargo's homes, which
    /// the bake leaves at their defaults. Mise's cache (`~/.cache/mise`) and cargo's registry (`~/.cargo/registry`)
    /// are not copied: they are caches, rebuilt per user. This is the one list both the copy and the PATH rewrite use.
    static let toolchainHomePaths = [
        ".local/share/mise", ".local/state/mise", ".config/mise", ".rustup", ".cargo/bin", ".cargo/env",
    ]

    /// Shell prelude for the isolated scripts. Defines:
    /// - `kinhin_sudo` (empty for root, `sudo` otherwise);
    /// - `kinhin_template_home`, the home the bake used (the script's own `$HOME`);
    /// - `kinhin_home_of USER`, the home directory of a runner user, looked up through the system;
    /// - `kinhin_copy_tree SRC DST`, a clone where the filesystem allows one, otherwise a real copy;
    /// - `kinhin_as USER CMD…`, which runs a command as a runner user with that user's HOME and PATH.
    static let runnerUserPrelude = """
        kinhin_sudo=""
        if [ "$(id -u)" -ne 0 ]; then kinhin_sudo="sudo"; fi
        kinhin_template_home="$HOME"
        kinhin_home_of() {
          kinhin_h="$(eval "printf '%s' ~$1")"
          case "$kinhin_h" in
            /*) printf '%s' "$kinhin_h" ;;
            *) echo "kinhin: no home directory for $1" >&2; return 1 ;;
          esac
        }
        kinhin_copy_tree() {
          if [ "$(uname -s)" = Linux ]; then
            $kinhin_sudo cp -a --reflink=auto "$1" "$2" 2>/dev/null || { $kinhin_sudo rm -rf "$2"; $kinhin_sudo cp -a "$1" "$2"; }
          else
            $kinhin_sudo cp -c -R "$1" "$2" 2>/dev/null || { $kinhin_sudo rm -rf "$2"; $kinhin_sudo cp -R "$1" "$2"; }
          fi
        }
        kinhin_as() {
          kinhin_user="$1"
          shift
          kinhin_home="$(kinhin_home_of "$kinhin_user")"
          kinhin_path="$PATH"
          if [ -n "$kinhin_template_home" ] && [ "$kinhin_template_home" != / ]; then
            kinhin_path="$(printf '%s' "$PATH" | sed "s|$kinhin_template_home/|$kinhin_home/|g")"
          fi
          set -- env HOME="$kinhin_home" PATH="$kinhin_path" MISE_DATA_DIR="$kinhin_home/.local/share/mise" MISE_CONFIG_DIR="$kinhin_home/.config/mise" RUSTUP_HOME="$kinhin_home/.rustup" CARGO_HOME="$kinhin_home/.cargo" "$@"
          if [ "$(uname -s)" = Linux ]; then
            runuser -u "$kinhin_user" -- "$@"
          else
            sudo -H -u "$kinhin_user" -- "$@"
          fi
        }
        """

    /// The dedicated user of runner `index` (1-based). Its name is unique within one guest, which is the only scope
    /// that matters: each guest is its own OS.
    struct RunnerUser: Equatable {
        let index: Int

        var name: String { "kinhin-r\(index)" }
    }

    /// Creates runner N's user, idempotently: `useradd` on Linux, `dscl` on macOS. `dscl` is used rather than
    /// `sysadminctl`, which wants a password and prints GUI-oriented warnings on a headless guest.
    static func createRunnerUserScript(_ user: RunnerUser) -> String {
        let name = user.name
        return """
            if ! id \(name) >/dev/null 2>&1; then
              if [ "$(uname -s)" = Linux ]; then
                $kinhin_sudo useradd -m -s /bin/bash \(name)
              else
                $kinhin_sudo dscl . -create /Users/\(name)
                $kinhin_sudo dscl . -create /Users/\(name) UserShell /bin/bash
                $kinhin_sudo dscl . -create /Users/\(name) RealName \(shellQuote("kinhin runner \(user.index)"))
                $kinhin_sudo dscl . -create /Users/\(name) UniqueID \(600 + user.index)
                $kinhin_sudo dscl . -create /Users/\(name) PrimaryGroupID 20
                $kinhin_sudo dscl . -create /Users/\(name) NFSHomeDirectory /Users/\(name)
                $kinhin_sudo dscl . -create /Users/\(name) IsHidden 1
                $kinhin_sudo mkdir -p /Users/\(name)
                $kinhin_sudo chown \(name):staff /Users/\(name)
              fi
            fi
            """
    }

    /// Gives runner N's user its own copy of each `toolchainHomePaths` entry the template home has, unless the user
    /// already has one (idempotent). The copy runs as root or through sudo, so the template only has to be readable
    /// by its owner; the copy is handed to the runner user. Parent directories are made as the runner user, inside its
    /// own home. A missing source is skipped, so a guest with no toolchains bakes nothing and fails nothing.
    /// Expects `runnerUserPrelude` (for `kinhin_home_of`, `kinhin_copy_tree` and `kinhin_template_home`) and
    /// `runner_group` to be set.
    static func toolchainHomeCopyScript(user: RunnerUser) -> String {
        """
        kinhin_user_home="$(kinhin_home_of \(user.name))"
        for kinhin_rel in \(toolchainHomePaths.joined(separator: " ")); do
          if [ -e "$kinhin_template_home/$kinhin_rel" ] && [ ! -e "$kinhin_user_home/$kinhin_rel" ]; then
            kinhin_as \(user.name) mkdir -p "$(dirname "$kinhin_user_home/$kinhin_rel")"
            kinhin_copy_tree "$kinhin_template_home/$kinhin_rel" "$kinhin_user_home/$kinhin_rel"
            $kinhin_sudo chown -R \(user.name):"$runner_group" "$kinhin_user_home/$kinhin_rel"
          fi
        done
        """
    }

    /// Creates runner N's user, copies its toolchain state, then its agent directory (copied from `template` when the
    /// directory has no `config.sh` yet) and, when `workDirectory` is absolute, its work directory, and hands both to
    /// the user. Expects `runnerUserPrelude` to have run. `directory` and `template` may start with `~/` (see
    /// `guestPathWord`).
    static func runnerDirectorySetupScript(
        user: RunnerUser, directory: String, template: String?, workDirectory: String? = nil
    ) -> String {
        let dir = guestPathWord(directory)
        let owner = "\(user.name):\"$runner_group\""
        var lines = [
            createRunnerUserScript(user),
            "runner_group=\"$(id -gn)\"",
            toolchainHomeCopyScript(user: user),
        ]
        if let template {
            let copyTemplate = """
                if [ ! -x \(guestPathWord(directory + "/config.sh")) ]; then
                  $kinhin_sudo mkdir -p \(dir)
                  $kinhin_sudo cp -a \(guestPathWord(template + "/.")) \(dir)/
                fi
                """
            lines.append(copyTemplate)
        }
        lines.append("$kinhin_sudo mkdir -p \(dir)")
        lines.append("$kinhin_sudo chown -R \(owner) \(dir)")
        lines.append("$kinhin_sudo chmod 0750 \(dir)")
        if let work = workDirectory {
            let quotedWork = guestPathWord(work)
            lines.append("$kinhin_sudo mkdir -p \(quotedWork)")
            lines.append("$kinhin_sudo chown -R \(owner) \(quotedWork)")
            lines.append("$kinhin_sudo chmod 0750 \(quotedWork)")
        }
        return lines.joined(separator: "\n")
    }

    /// Makes the runner's credential files owner-only after `config.sh` or `register` wrote them. Run in the
    /// directory the runner registered from.
    static let credentialLockdownScript = """
        $kinhin_sudo chmod 0600 .credentials .credentials_rsaparams .runner 2>/dev/null || true
        """

    /// Hands one secret to runner N's user through a file, so no argv carries it: `sudo` and `runuser` log their
    /// command lines, and `kinhin_as` must only ever see a path. `printf` is a shell builtin, so it runs no process.
    /// It writes under umask 077 into a staging file in the SSH user's own home, because the agent directory already
    /// belongs to the runner user and the SSH user cannot create files there. `sudo mv` then moves the file to `path`,
    /// and it is chowned to the runner user and made 0600. The runner command reads it and removes it (see the
    /// `sh -c` bodies below). Expects `runnerUserPrelude` (for `kinhin_template_home`) and `runner_group`, which
    /// `runnerDirectorySetupScript` sets.
    static func secretFileScript(value: String, path: String, user: RunnerUser) -> String {
        let stage = "\"$kinhin_template_home/.kinhin-stage-\(user.index)\""
        return """
            (umask 077; printf '%s' \(shellQuote(value)) > \(stage))
            $kinhin_sudo mv -f \(stage) \(path) || { rm -f \(stage); exit 1; }
            $kinhin_sudo chown \(user.name):"$runner_group" \(path)
            $kinhin_sudo chmod 0600 \(path)
            """
    }

    /// Removes runner N's user and its directories. Not wired into a script yet: guests are destroyed as a whole
    /// (`tart delete`, container removal), which takes their users with them. Use it only where a script runs
    /// inside a guest that outlives its runners.
    static func removeRunnerUserScript(index: Int, directories: [String]) -> String {
        let name = RunnerUser(index: index).name
        var lines = [
            runnerUserPrelude,
            "if [ \"$(uname -s)\" = Linux ]; then",
            "  $kinhin_sudo userdel -r \(name) 2>/dev/null || true",
            "else",
            "  $kinhin_sudo dscl . -delete /Users/\(name) 2>/dev/null || true",
            "  $kinhin_sudo rm -rf /Users/\(name)",
            "fi",
        ]
        if !directories.isEmpty {
            lines.append("$kinhin_sudo rm -rf " + directories.map(guestPathWord).joined(separator: " "))
        }
        return lines.joined(separator: "\n")
    }

    /// The registration and start blocks for an isolated GitHub runner set (classic registration, not JIT).
    /// Every user and directory is prepared first, then each runner registers as its own user, then all start.
    /// Runner N's `--work` is `workDirectory(N)`: absolute paths are created and handed over, relative ones are
    /// inside the agent directory. The token reaches the runner user only through `<agentdir>/.kinhin-token`
    /// (`secretFileScript`), never in an argument of `kinhin_as`; `config.sh` reads it from that file and the file is
    /// removed after registration.
    static func isolatedGitHubRegistrationBody(
        configureURL: String,
        token: String,
        labels: [String],
        ephemeral: Bool,
        name: String,
        runnerCount: Int,
        templateDirectory: String,
        directory: (Int) -> String,
        workDirectory: (Int) -> String
    ) -> String {
        let labelList = labels.joined(separator: ",")
        let ephemeralFlag = ephemeral ? "--ephemeral " : ""
        var setup = ""
        var registrations = ""
        var starts = ""
        for index in 1...runnerCount {
            let user = RunnerUser(index: index)
            let dir = directory(index)
            let work = workDirectory(index)
            let directorySetup = runnerDirectorySetupScript(
                user: user, directory: dir, template: templateDirectory, workDirectory: work.hasPrefix("/") ? work : nil
            )
            setup += directorySetup + "\n\n"
            // Both calls read the token from the file: `remove` leaves it for `register`, which removes it.
            let tokenFile = guestPathWord(dir + "/.kinhin-token")
            let remove = "./config.sh remove --token \"$(cat \"$1\")\" >/dev/null 2>&1"
            let register =
                "./config.sh --url \"$1\" --token \"$(cat \"$2\")\" --labels \"$3\" --name \"$4\" --unattended --replace "
                + "\(ephemeralFlag)--work \"$5\" >/dev/null; rc=$?; rm -f \"$2\"; exit $rc"
            registrations += """
                # Runner \(index) of \(runnerCount), as \(user.name).
                cd \(guestPathWord(dir))
                \(secretFileScript(value: token, path: tokenFile, user: user))
                if [ -f .runner ]; then
                  kinhin_as \(user.name) sh -c \(shellQuote(remove)) sh \(tokenFile) >/dev/null 2>&1 || true
                fi
                kinhin_as \(user.name) sh -c \(shellQuote(register)) sh \(shellQuote(configureURL)) \(tokenFile) \\
                  \(shellQuote(labelList)) \(shellQuote("\(name)-r\(index)")) \(shellQuote(work)) >/dev/null
                \(credentialLockdownScript)

                """
            starts += """
                cd \(guestPathWord(dir))
                kinhin_as \(user.name) sh -c 'nohup ./run.sh > run-\(index).log 2>&1 </dev/null' \\
                  >/dev/null 2>&1 </dev/null &

                """
        }
        return """
            \(runnerUserPrelude)

            # One Unix user per runner: its agent directory, _work and credentials are its own.
            \(setup)# Register every runner before any starts serving jobs.
            \(registrations)# All registered; now start serving jobs.
            \(starts)echo "\(runnerCount) runners started"
            """
    }

    /// The JIT block for one isolated runner: the agent directory is prepared for its user, the encoded config is
    /// written to `<agentdir>/.kinhin-jitconfig` (`secretFileScript`), then `run.sh --jitconfig` starts as that user.
    /// The `sh -c` reads the file and removes it before `exec`, so the file is gone before the job starts and the
    /// config never appears in an argument of `kinhin_as`.
    static func isolatedJitRunnerBlock(
        user: RunnerUser,
        encodedJitConfig: String,
        directory: String,
        templateDirectory: String,
        workFolder: String?,
        pidFile: String?
    ) -> String {
        let configFile = guestPathWord(directory + "/.kinhin-jitconfig")
        let inner = "jit=\"$(cat \"$1\")\"; rm -f \"$1\"; exec ./run.sh --jitconfig \"$jit\" > run.log 2>&1 </dev/null"
        let pidSetup =
            pidFile.map {
                "mkdir -p \(shellQuote(URL(fileURLWithPath: $0).deletingLastPathComponent().path)); echo $! > \(shellQuote($0))"
            } ?? ""
        let setup = runnerDirectorySetupScript(
            user: user, directory: directory, template: templateDirectory,
            workDirectory: workFolder?.hasPrefix("/") == true ? workFolder : nil)
        return """
            set -euo pipefail
            \(runnerUserPrelude)
            \(setup)
            cd \(guestPathWord(directory))
            \(secretFileScript(value: encodedJitConfig, path: configFile, user: user))
            # JIT runners are already registered by the scale-set API; config.sh does not take --jitconfig.
            kinhin_as \(user.name) sh -c \(shellQuote(inner)) sh \(configFile) >/dev/null 2>&1 </dev/null &
            runner_pid=$!
            \(pidSetup)
            sleep 2
            if ! kill -0 "$runner_pid" 2>/dev/null; then
              echo "runner exited immediately:"
              tail -n 20 run.log
              exit 1
            fi
            echo "runner started"
            """
    }

    /// The isolated Gitea/Forgejo runner set. The binary is copied to `/opt/gitea-runner` when it was baked elsewhere
    /// (a tart VM's `$HOME/gitea-runner`), so runner users can execute it. Each runner's `run-N` directory lives
    /// under `/opt/gitea-runner` and is handed to its user, with `config.yaml` and `joblogs` written first, as
    /// root, so the daemon's log directory is the one kinhin streams.
    static func isolatedGiteaRegistrationBody(
        instance: String,
        token: String,
        labels: [String],
        name: String,
        runnerCount: Int,
        agentDirectory: String
    ) -> String {
        let base = "/opt/gitea-runner"
        let binary = "\(base)/gitea-runner"
        let labelList = labels.joined(separator: ",")
        var copyBinary = ""
        if agentDirectory != base {
            copyBinary = """
                $kinhin_sudo mkdir -p \(base)
                $kinhin_sudo cp "\(agentDirectory)/gitea-runner" \(shellQuote(binary))
                $kinhin_sudo chmod 0755 \(shellQuote(binary))

                """
        }
        var blocks = ""
        for index in 1...max(1, runnerCount) {
            let user = RunnerUser(index: index)
            let dir = "\(base)/run-\(index)"
            let runnerName = runnerCount == 1 ? name : "\(name)-r\(index)"
            let setup = runnerDirectorySetupScript(user: user, directory: dir, template: nil)
            // The token reaches `register` through `<run-N>/.kinhin-token`; the `sh -c` removes the file after it.
            let tokenFile = guestPathWord(dir + "/.kinhin-token")
            let register =
                "\"$1\" register --no-interactive --instance \"$2\" --token \"$(cat \"$3\")\" --labels \"$4\" "
                + "--name \"$5\" >/dev/null; rc=$?; rm -f \"$3\"; exit $rc"
            blocks += """
                # Gitea/Forgejo runner \(index) of \(runnerCount), as \(user.name).
                \(setup)
                $kinhin_sudo mkdir -p \(shellQuote(dir + "/joblogs"))
                printf 'log:\\n  job:\\n    dir: "%s/joblogs"\\n' \(shellQuote(dir)) | $kinhin_sudo tee \(shellQuote(dir + "/config.yaml")) >/dev/null
                $kinhin_sudo chown -R \(user.name):"$runner_group" \(shellQuote(dir))
                cd \(shellQuote(dir))
                \(secretFileScript(value: token, path: tokenFile, user: user))
                $kinhin_sudo rm -f .runner
                kinhin_as \(user.name) sh -c \(shellQuote(register)) sh \(shellQuote(binary)) \(shellQuote(instance)) \\
                    \(tokenFile) \(shellQuote(labelList)) \(shellQuote(runnerName)) >/dev/null
                \(credentialLockdownScript)
                # Keep a copy of each task's log in joblogs/ as the job runs (the Gitea API has no log).
                kinhin_as \(user.name) sh -c \(shellQuote("nohup \(binary) daemon --config config.yaml > daemon.log 2>&1 </dev/null")) \\
                    >/dev/null 2>&1 </dev/null &

                """
        }
        return """
            \(runnerUserPrelude)
            \(copyBinary)\(blocks)
            """
    }
}
