import Foundation

// MARK: - Per-runner Unix users in shared guests

/// When several runners share one guest, each runs as its own Unix user (`kinhin-rN`), so one runner's agent
/// directory, `_work` and registration credentials are not readable by another runner. This is defence in depth:
/// the guest's SSH user keeps its passwordless sudo, and single-runner scripts never reach this code.
///
/// Layout for runner N of a multi-runner guest (`isolatedUsers` on the registration scripts):
/// - each runner user has its own primary group (Linux: `useradd -U`; macOS: a `kinhin-rN` group made with `dscl`,
///   GID 600+N) and a home directory of mode 0700.
/// - the agent directory is `/opt/actions-runner-N` (Gitea: `/opt/gitea-runner/run-N`), owned by `kinhin-rN`, mode
///   0750. Its group (`runner_group`) is one no other runner user is in: on Linux the SSH user's own primary group
///   (`admin` in a Tart guest, `root` in a container), so the SSH user keeps reading `_diag` and the Gitea `joblogs`
///   that kinhin streams; on macOS the SSH user's group is `staff`, which every user shares, so the directory gets the
///   runner's own group and the SSH user is given read and search access by an ACL entry instead.
/// - `.credentials`, `.credentials_rsaparams` and `.runner` are chmod 0600 after registration (owner only).
/// - Runner processes start through `runuser -u` (Linux, through `sudo` when the SSH user is not root) or
///   `sudo -H -u` (macOS). `kinhin_as` rewrites the caller's PATH from the template home to the runner user's home,
///   sets HOME and the mise, rustup and cargo variables, and forwards the variables named in `KINHIN_FORWARD_ENV`
///   (the shared-cache exports), so both OSes see the same environment despite sudo's `env_reset`.
/// - Runner users get no sudo unless `runner_user_sudo: true`, which writes a `visudo`-checked, mode 0440
///   `/etc/sudoers.d/kinhin-rN` drop-in. On Linux they join the `docker` group, and the group owning
///   `/var/run/docker.sock`, when either exists.
/// - Toolchains are baked once, in the template home (`toolchainHomePaths`). Before a runner starts, its user gets its
///   own copy of that state (`toolchainHomeCopyScript`), so the runner user owns what it runs from. Homebrew
///   (`/opt/homebrew`) and `/usr/local/bin` are system-wide and stay shared: runner users can run from them but not
///   write to them (`brew install` in a job fails), since they belong to the SSH user.
/// - Disk: each runner user holds its own toolchain copy. On APFS it is a clone (cheap until written); on Linux it is a
///   reflink where the filesystem supports it, and a real copy otherwise.
///
/// The OS is detected in the guest (`uname -s`), because a Tart VM's guest OS is not known to the runtime and one
/// script serves both. Tradeoffs: a copy per runner user. Secrets (the registration token, the Gitea token and the JIT
/// config) never reach `sudo` or `runuser` in an argument: they travel in a per-runner file (`secretFileScript`), so
/// the system log sees only paths.
extension RunnerBootstrap {
    /// Toolchain state the bake keeps under the template home, relative to that home (the SSH user's `$HOME` in a Tart
    /// guest, root's in a container). Mise's data, state and config directories, rustup's and cargo's homes, which the
    /// bake leaves at their defaults, and `~/.gem`, where `gem install --user-install` puts the gems (fastlane among
    /// them) and their executables. Mise's cache (`~/.cache/mise`) and cargo's registry (`~/.cargo/registry`) are not
    /// copied: they are caches, rebuilt per user. This is the one list both the copy and the PATH rewrite use.
    static let toolchainHomePaths = [
        ".local/share/mise", ".local/state/mise", ".config/mise", ".rustup", ".cargo/bin", ".cargo/env", ".gem",
    ]

    /// Shell prelude for the isolated scripts. Defines:
    /// - `kinhin_sudo` (empty for root, `sudo` otherwise);
    /// - `kinhin_template_home`, the home the bake used (the script's own `$HOME`);
    /// - `kinhin_home_of USER`, the home directory of a runner user, looked up through the system;
    /// - `kinhin_copy_tree SRC DST`, a clone where the filesystem allows one, otherwise a real copy;
    /// - `kinhin_as USER CMD…`, which runs a command as a runner user with that user's HOME and PATH, plus each
    ///   variable named in `KINHIN_FORWARD_ENV` that is set. Variables travel as `env` assignments because
    ///   `sudo` resets the environment; never name a secret there, since `env`'s arguments are visible in argv.
    ///   On Linux `runuser` is reached through `$kinhin_sudo`: it refuses callers that are not root.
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
            $kinhin_sudo cp -a --reflink=auto "$1" "$2" 2>/dev/null || {
              $kinhin_sudo rm -rf "$2"
              $kinhin_sudo cp -a "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
            }
          else
            $kinhin_sudo cp -c -R "$1" "$2" 2>/dev/null || {
              $kinhin_sudo rm -rf "$2"
              $kinhin_sudo cp -R "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
            }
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
          # `gem install --user-install` executables live in the runner's own copy and no login profile adds them.
          for kinhin_gem_bin in "$kinhin_home"/.gem/ruby/*/bin; do
            [ -d "$kinhin_gem_bin" ] && kinhin_path="$kinhin_gem_bin:$kinhin_path"
          done
          for kinhin_var in ${KINHIN_FORWARD_ENV:-}; do
            eval "kinhin_isset=\\${$kinhin_var+x}"
            if [ -n "$kinhin_isset" ]; then
              eval "kinhin_val=\\$$kinhin_var"
              set -- "$kinhin_var=$kinhin_val" "$@"
            fi
          done
          set -- env HOME="$kinhin_home" PATH="$kinhin_path" MISE_DATA_DIR="$kinhin_home/.local/share/mise" MISE_CONFIG_DIR="$kinhin_home/.config/mise" RUSTUP_HOME="$kinhin_home/.rustup" CARGO_HOME="$kinhin_home/.cargo" "$@"
          if [ "$(uname -s)" = Linux ]; then
            $kinhin_sudo runuser -u "$kinhin_user" -- "$@"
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

    /// Creates runner N's user, idempotently: `useradd -U` on Linux, `dscl` on macOS. `dscl` is used rather than
    /// `sysadminctl`, which wants a password and prints GUI-oriented warnings on a headless guest. Each user gets its
    /// own primary group (macOS: a `kinhin-rN` group with GID 600+N, the same number as the UID; the script stops if
    /// another group already holds that GID) and a home of mode 0700, so siblings cannot read each other's files.
    /// On Linux the user also joins `docker` and the group owning `/var/run/docker.sock` (when not root's), so jobs
    /// reach the guest's Docker daemon. `sudo` decides `runner_user_sudo` (see `runnerUserSudoersScript`).
    static func createRunnerUserScript(_ user: RunnerUser, sudo: Bool = false) -> String {
        let name = user.name
        let id = 600 + user.index
        return """
            if ! id \(name) >/dev/null 2>&1; then
              if [ "$(uname -s)" = Linux ]; then
                $kinhin_sudo useradd -m -U -s /bin/bash \(name)
              else
                if ! dscl . -read /Groups/\(name) >/dev/null 2>&1; then
                  if [ -n "$(dscl . -search /Groups PrimaryGroupID \(id))" ]; then
                    echo "kinhin: group id \(id) is already taken; cannot create the \(name) group" >&2
                    exit 1
                  fi
                  $kinhin_sudo dscl . -create /Groups/\(name)
                  $kinhin_sudo dscl . -create /Groups/\(name) PrimaryGroupID \(id)
                  $kinhin_sudo dscl . -create /Groups/\(name) RealName \(shellQuote("kinhin runner \(user.index)"))
                fi
                if [ -n "$(dscl . -search /Users UniqueID \(id))" ]; then
                  echo "kinhin: user id \(id) is already taken; cannot create the \(name) user" >&2
                  exit 1
                fi
                $kinhin_sudo dscl . -create /Users/\(name)
                $kinhin_sudo dscl . -create /Users/\(name) UserShell /bin/bash
                $kinhin_sudo dscl . -create /Users/\(name) RealName \(shellQuote("kinhin runner \(user.index)"))
                $kinhin_sudo dscl . -create /Users/\(name) UniqueID \(id)
                $kinhin_sudo dscl . -create /Users/\(name) PrimaryGroupID \(id)
                $kinhin_sudo dscl . -create /Users/\(name) NFSHomeDirectory /Users/\(name)
                $kinhin_sudo dscl . -create /Users/\(name) IsHidden 1
                $kinhin_sudo mkdir -p /Users/\(name)
                $kinhin_sudo chown \(name):\(name) /Users/\(name)
              fi
            fi
            $kinhin_sudo chmod 0700 "$(kinhin_home_of \(name))"
            if [ "$(uname -s)" = Linux ]; then
              if getent group docker >/dev/null 2>&1; then
                $kinhin_sudo usermod -aG docker \(name)
              fi
              if [ -S /var/run/docker.sock ]; then
                kinhin_sock_group="$(getent group "$(stat -c %g /var/run/docker.sock)" | cut -d: -f1 || true)"
                if [ -n "$kinhin_sock_group" ] && [ "$kinhin_sock_group" != root ]; then
                  $kinhin_sudo usermod -aG "$kinhin_sock_group" \(name)
                fi
              fi
            fi
            \(runnerUserSudoersScript(user, sudo: sudo))
            """
    }

    /// `runner_user_sudo`. When `sudo` is true, writes `/etc/sudoers.d/kinhin-rN` granting runner N's user
    /// passwordless sudo: the entry is written under umask 077 to a staging file in the SSH user's home, made
    /// `root`-owned and 0440, checked with `visudo -cf`, and only then moved into place, so a bad or writable file
    /// never lands in `sudoers.d` (where it would break sudo for everyone). A guest without `visudo` (no sudo
    /// installed) gets a warning and no entry. When `sudo` is false, any earlier entry for that user is removed.
    static func runnerUserSudoersScript(_ user: RunnerUser, sudo: Bool) -> String {
        let name = user.name
        let target = "/etc/sudoers.d/\(name)"
        guard sudo else { return "$kinhin_sudo rm -f \(target)" }
        let stage = "\"$kinhin_template_home/.kinhin-sudoers-\(user.index)\""
        return """
            kinhin_visudo=""
            if command -v visudo >/dev/null 2>&1; then
              kinhin_visudo="$(command -v visudo)"
            elif [ -x /usr/sbin/visudo ]; then
              kinhin_visudo=/usr/sbin/visudo
            fi
            if [ -z "$kinhin_visudo" ]; then
              echo "kinhin: warning: sudo is not installed in this guest; runner_user_sudo has no effect for \(name)" >&2
            else
              (umask 077; printf '%s ALL=(ALL) NOPASSWD: ALL\\n' \(name) > \(stage))
              $kinhin_sudo chown 0:0 \(stage)
              $kinhin_sudo chmod 0440 \(stage)
              if ! $kinhin_sudo "$kinhin_visudo" -cf \(stage) >/dev/null; then
                $kinhin_sudo rm -f \(stage)
                echo "kinhin: the sudoers entry for \(name) failed visudo -c" >&2
                exit 1
              fi
              $kinhin_sudo mkdir -p /etc/sudoers.d
              $kinhin_sudo mv -f \(stage) \(target)
            fi
            """
    }

    /// Gives runner N's user its own copy of each `toolchainHomePaths` entry the template home has, unless the user
    /// already has one (idempotent). The copy runs as root or through sudo, so the template only has to be readable
    /// by its owner; the copy is handed to the runner user. Parent directories are made as the runner user, inside its
    /// own home. A missing source is skipped, so a guest with no toolchains bakes nothing and fails nothing. The
    /// existing-copy check runs through `$kinhin_sudo`, because the runner's home is 0700 and the SSH user cannot
    /// look inside it.
    /// Expects `runnerUserPrelude` (for `kinhin_home_of`, `kinhin_copy_tree` and `kinhin_template_home`) and
    /// `runner_group` to be set.
    static func toolchainHomeCopyScript(user: RunnerUser) -> String {
        """
        kinhin_user_home="$(kinhin_home_of \(user.name))"
        for kinhin_rel in \(toolchainHomePaths.joined(separator: " ")); do
          if [ -e "$kinhin_template_home/$kinhin_rel" ] && ! $kinhin_sudo test -e "$kinhin_user_home/$kinhin_rel"; then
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
    /// `guestPathWord`). `templateFallback`, when set, is a shell snippet that runs when the template copy fails
    /// (`runnerDownloadFallbackScript`); without it a missing template stops the script. `sudo` is
    /// `runner_user_sudo`.
    ///
    /// `runner_group`, the group of the agent and work directories, is the SSH user's primary group on Linux (no
    /// runner user is in it) and the runner's own group on macOS, where the SSH user's group is the shared `staff`.
    /// On macOS the SSH user (when not root) gets an ACL entry on each directory instead, so it can still `cd` in and
    /// read logs; the entries inside are created by the runner under umask 022 and so are readable once the top
    /// directory can be searched.
    static func runnerDirectorySetupScript(
        user: RunnerUser, directory: String, template: String?, workDirectory: String? = nil,
        templateFallback: String? = nil, sudo: Bool = false
    ) -> String {
        let dir = guestPathWord(directory)
        let owner = "\(user.name):\"$runner_group\""
        var lines = [
            createRunnerUserScript(user, sudo: sudo),
            """
            if [ "$(uname -s)" = Linux ]; then runner_group="$(id -gn)"; else runner_group=\(user.name); fi
            """,
            toolchainHomeCopyScript(user: user),
        ]
        if let template {
            let copy = "$kinhin_sudo cp -a \(guestPathWord(template + "/.")) \(dir)/"
            let copyLine: String
            if let templateFallback {
                copyLine = """
                    \(copy) 2>/dev/null || {
                    \(templateFallback)
                    }
                    """
            } else {
                copyLine = copy
            }
            let copyTemplate = """
                if [ ! -x \(guestPathWord(directory + "/config.sh")) ]; then
                $kinhin_sudo mkdir -p \(dir)
                \(copyLine)
                $kinhin_sudo rm -f \(dir)/.runner \(dir)/.runner_migrated \(dir)/.credentials \
                \(dir)/.credentials_migrated \(dir)/.credentials_rsaparams
                fi
                """
            lines.append(copyTemplate)
        }
        var directories = [dir]
        if let work = workDirectory { directories.append(guestPathWord(work)) }
        for path in directories {
            lines.append("$kinhin_sudo mkdir -p \(path)")
            lines.append("$kinhin_sudo chown -R \(owner) \(path)")
            lines.append("$kinhin_sudo chmod 0750 \(path)")
            lines.append(macSSHUserACLScript(path: path))
        }
        return lines.joined(separator: "\n")
    }

    /// On macOS, gives the SSH user (when not root) read and search access to `path` through one ACL entry, replacing
    /// any ACL there (`chmod -N`), so a rerun does not stack entries. No-op on Linux, where the directory's group is
    /// the SSH user's own.
    static func macSSHUserACLScript(path: String) -> String {
        """
        if [ "$(uname -s)" != Linux ] && [ "$(id -u)" -ne 0 ]; then
          $kinhin_sudo chmod -N \(path)
          $kinhin_sudo chmod +a "user:$(id -un) allow list,search,readattr,readextattr,readsecurity" \(path)
        fi
        """
    }

    /// Downloads the GitHub runner `version` into `directory` when the template is missing (the old JIT path's
    /// fallback, for scale-set bases that never baked `~/actions-runner`). The download and unpack run as the SSH
    /// user in a staging directory in its home; `$kinhin_sudo cp` then copies the tree into `directory`. The guest
    /// picks the asset: `osx-arm64` on macOS, `linux-arm64` on Linux. `index` keeps runners' staging apart.
    static func runnerDownloadFallbackScript(version: String, directory: String, index: Int) -> String {
        let stage = "\"$kinhin_template_home/.kinhin-runner-download-\(index)\""
        let mac = githubRunnerDownloadScript(version: version, platform: "osx-arm64", file: "runner.tar.gz")
        let linux = githubRunnerDownloadScript(version: version, platform: "linux-arm64", file: "runner.tar.gz")
        return """
            # No runner template in this guest: download runner v\(version) instead of aborting.
            rm -rf \(stage)
            mkdir -p \(stage)
            cd \(stage)
            if [ "$(uname -s)" = Linux ]; then
            \(linux)
            else
            \(mac)
            fi
            tar xzf runner.tar.gz
            rm -f runner.tar.gz
            cd - >/dev/null
            $kinhin_sudo cp -a \(stage)/. \(guestPathWord(directory))/
            rm -rf \(stage)
            """
    }

    /// Makes the runner's credential files owner-only after `config.sh` or `register` wrote them. Run in the
    /// directory the runner registered from.
    static let credentialLockdownScript = """
        $kinhin_sudo chmod 0600 .credentials .credentials_rsaparams .runner 2>/dev/null || true
        """

    /// Hands one secret to runner N's user through a file, so no argv carries it: `sudo` and `runuser` log their
    /// command lines, and `kinhin_as` must only ever see a path. `printf` is a shell builtin, so it runs no process.
    /// It writes under umask 077 into a staging file in the SSH user's own home, because the agent directory already
    /// belongs to the runner user and the SSH user cannot create files there. The file is chowned to the runner user
    /// and made 0600 while it is still in that staging spot, which no runner user can write, and only then moved to
    /// `path`: a process running as the runner cannot swap a symlink in between and have root change the owner of
    /// something else. The runner command reads it and removes it (see the `sh -c` bodies below). Expects `runnerUserPrelude` (for `kinhin_template_home`) and `runner_group`, which
    /// `runnerDirectorySetupScript` sets.
    static func secretFileScript(value: String, path: String, user: RunnerUser) -> String {
        let stage = "\"$kinhin_template_home/.kinhin-stage-\(user.index)\""
        return """
            (umask 077; printf '%s' \(shellQuote(value)) > \(stage))
            $kinhin_sudo chown \(user.name):"$runner_group" \(stage)
            $kinhin_sudo chmod 0600 \(stage)
            $kinhin_sudo mv -f \(stage) \(path) || { $kinhin_sudo rm -f \(stage); exit 1; }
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
}
