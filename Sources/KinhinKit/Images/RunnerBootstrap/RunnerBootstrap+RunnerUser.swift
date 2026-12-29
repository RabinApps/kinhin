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
///   `launchctl asuser <uid> sudo -H -u` (macOS; `asuser` gives the process the runner user's launchd context, which
///   `nohup` in a job needs). `kinhin_as` rewrites the caller's PATH from the template home to the runner user's home,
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
    /// The dedicated user of runner `index` (1-based). Its name is unique within one guest, which is the only scope
    /// that matters: each guest is its own OS.
    struct RunnerUser: Equatable {
        let index: Int

        var name: String { "kinhin-r\(index)" }
    }

    /// Creates runner N's user, idempotently: `useradd -U` on Linux, `dscl` on macOS. `dscl` is used rather than
    /// `sysadminctl`, which wants a password and prints GUI-oriented warnings on a headless guest. Each user gets its
    /// own primary group (macOS: a `kinhin-rN` group with GID 600+N, the same number as the UID; the script stops,
    /// before it creates anything, if another account already holds that UID, since `dscl` does not enforce unique
    /// UIDs and a shared UID would run the runner as that account; it also stops if another group already holds that
    /// GID) and a home of mode 0700, so siblings cannot read each other's files.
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
                if [ -n "$(dscl . -search /Users UniqueID \(id))" ]; then
                  echo "kinhin: user id \(id) is already taken; cannot create the \(name) user" >&2
                  exit 1
                fi
                if ! dscl . -read /Groups/\(name) >/dev/null 2>&1; then
                  if [ -n "$(dscl . -search /Groups PrimaryGroupID \(id))" ]; then
                    echo "kinhin: group id \(id) is already taken; cannot create the \(name) group" >&2
                    exit 1
                  fi
                  $kinhin_sudo dscl . -create /Groups/\(name)
                  $kinhin_sudo dscl . -create /Groups/\(name) PrimaryGroupID \(id)
                  $kinhin_sudo dscl . -create /Groups/\(name) RealName \(ShellWord.singleQuoted("kinhin runner \(user.index)"))
                fi
                $kinhin_sudo dscl . -create /Users/\(name)
                $kinhin_sudo dscl . -create /Users/\(name) UserShell /bin/bash
                $kinhin_sudo dscl . -create /Users/\(name) RealName \(ShellWord.singleQuoted("kinhin runner \(user.index)"))
                $kinhin_sudo dscl . -create /Users/\(name) UniqueID \(id)
                $kinhin_sudo dscl . -create /Users/\(name) PrimaryGroupID \(id)
                $kinhin_sudo dscl . -create /Users/\(name) NFSHomeDirectory /Users/\(name)
                $kinhin_sudo dscl . -create /Users/\(name) IsHidden 1
                $kinhin_sudo mkdir -p /Users/\(name)
                $kinhin_sudo chown \(name):\(name) /Users/\(name)
              fi
            fi
            $kinhin_sudo chmod 0700 "$(kinhin_home_of \(name))"
            \(runnerUserKeychainScript(user))
            \(runnerUserPasteboardScript(user))
            if [ "$(uname -s)" = Linux ] && [ -z "${KINHIN_NO_DOCKER_GROUP:-}" ]; then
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

    /// The keychain file kinhin makes for a macOS runner user, relative to its home.
    static let runnerUserKeychain = "Library/Keychains/kinhin.keychain-db"

    /// Gives runner N's user (macOS only) an unlocked default keychain. A `dscl`-made user never logs in, so it has
    /// no login keychain, and with no default keychain every Keychain write (`security add-generic-password`,
    /// `SecItemAdd`, code signing that imports a certificate) blocks forever instead of failing. When the user has no
    /// default keychain, this creates `runnerUserKeychain` with an empty password and no auto-lock (reusing the file a
    /// run that stopped part way left), and makes it the user's default and only search-list entry; a user that
    /// already has a default keychain keeps it. `security` saves that choice in `~/Library/Preferences`, which a
    /// `dscl`-made home does not have, and without it exits 0 having saved nothing: the directory is made first, and
    /// the default is read back. The keychain is unlocked on every run, so it is unlocked before the
    /// runner starts. `security` runs as the runner user through
    /// `kinhin_as`, so the preferences it writes are the user's own. A failure only warns: a job that never uses the
    /// Keychain still works. Linux guests have no Keychain and skip this.
    static func runnerUserKeychainScript(_ user: RunnerUser) -> String {
        let name = user.name
        let warning = "kinhin: warning: could not give \(name) a keychain; a job that uses the Keychain will hang"
        return """
            if [ "$(uname -s)" != Linux ]; then
              kinhin_keychain="$(kinhin_home_of \(name))/\(runnerUserKeychain)"
              if ! kinhin_as \(name) security default-keychain -d user >/dev/null 2>&1; then
                if ! { kinhin_as \(name) mkdir -p "$(dirname "$kinhin_keychain")" \\
                    "$(kinhin_home_of \(name))/Library/Preferences" \\
                  && { $kinhin_sudo test -f "$kinhin_keychain" \\
                    || kinhin_as \(name) security create-keychain -p "" "$kinhin_keychain"; } \\
                  && kinhin_as \(name) security set-keychain-settings "$kinhin_keychain" \\
                  && kinhin_as \(name) security list-keychains -d user -s "$kinhin_keychain" \\
                  && kinhin_as \(name) security default-keychain -d user -s "$kinhin_keychain" \\
                  && kinhin_as \(name) security default-keychain -d user >/dev/null 2>&1; }; then
                  echo \(ShellWord.singleQuoted(warning)) >&2
                fi
              fi
              if $kinhin_sudo test -f "$kinhin_keychain" \\
                && ! kinhin_as \(name) security unlock-keychain -p "" "$kinhin_keychain"; then
                echo \(ShellWord.singleQuoted(warning)) >&2
              fi
            fi
            """
    }

    /// The launchd job definition of a macOS runner user's pasteboard server. Root-owned and outside every
    /// LaunchAgents folder, so only the user domains kinhin loads it into run it.
    static let runnerUserPasteboardPlist = "/private/var/db/dev.kinhin.pboard.plist"

    /// Gives runner N's user (macOS only) a pasteboard. `launchctl asuser` puts a job in the user's own launchd
    /// domain, which `nohup` needs, but a user that never logs in has no pasteboard server there, so `pbcopy` exits 1
    /// and `NSPasteboard` reads back nil. This loads `/usr/libexec/pboard` into that domain under kinhin's own label:
    /// the system's `com.apple.pboard.plist` does not name the Background session such a domain has, and
    /// `launchctl bootstrap` refuses it. A server already loaded is left alone. A failure only warns: a job that
    /// never uses the clipboard still works.
    static func runnerUserPasteboardScript(_ user: RunnerUser) -> String {
        let name = user.name
        let label = "dev.kinhin.pboard"
        let plist = runnerUserPasteboardPlist
        let definition =
            "<plist version=\"1.0\"><dict><key>Label</key><string>\(label)</string>"
            + "<key>ProgramArguments</key><array><string>/usr/libexec/pboard</string></array>"
            + "<key>MachServices</key><dict><key>com.apple.pasteboard.1</key><true/></dict>"
            + "<key>LimitLoadToSessionType</key><string>Background</string></dict></plist>"
        let warning = "kinhin: warning: could not give \(name) a pasteboard; a job that uses the clipboard will fail"
        return """
            if [ "$(uname -s)" != Linux ]; then
              kinhin_uid="$(id -u \(name))"
              if ! $kinhin_sudo launchctl print "user/$kinhin_uid/\(label)" >/dev/null 2>&1; then
                if ! { $kinhin_sudo sh -c 'printf "%s" "$1" > "$2"' sh \(ShellWord.singleQuoted(definition)) \(plist) \\
                  && $kinhin_sudo chmod 0644 \(plist) \\
                  && $kinhin_sudo launchctl bootstrap "user/$kinhin_uid" \(plist); }; then
                  echo \(ShellWord.singleQuoted(warning)) >&2
                fi
              fi
            fi
            """
    }

    /// `runner_user_sudo`. When `sudo` is true, writes `/etc/sudoers.d/kinhin-rN` granting runner N's user
    /// passwordless sudo: any staging file an interrupted run left (root-owned and 0440, which the SSH user could not
    /// overwrite) is removed first, then the entry is written under umask 077 to a staging file in the SSH user's home, made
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
              $kinhin_sudo rm -f \(stage)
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

    /// Creates runner N's user, copies its toolchain state, gives it its shared-cache directories
    /// (`kinhin_cache_dirs`), then its agent directory (copied from `template` when the directory has no `config.sh`
    /// yet, or whatever `templateMarker` names for an agent without one; whatever was there is removed first, so root's copy never writes through a link the runner user left) and, when `workDirectory` is absolute, its work directory, and hands both to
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
        templateFallback: String? = nil, sudo: Bool = false, templateMarker: String = "config.sh"
    ) -> String {
        let dir = guestPathWord(directory)
        let owner = "\(user.name):\"$runner_group\""
        var lines = [
            createRunnerUserScript(user, sudo: sudo),
            """
            if [ "$(uname -s)" = Linux ]; then runner_group="$(id -gn)"; else runner_group=\(user.name); fi
            """,
            toolchainHomeCopyScript(user: user),
            // Not every caller runs under `set -e`: a cache directory another user made must stop the script.
            "kinhin_cache_dirs \(user.name) || exit 1",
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
                if [ ! -x \(guestPathWord(directory + "/" + templateMarker)) ]; then
                $kinhin_sudo rm -rf \(dir)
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
    /// directory the runner registered from. The `chmod` runs as the runner user, which owns those files: run as
    /// root it would follow a symlink the runner user put there and change the mode of any file in the guest.
    static func credentialLockdownScript(user: RunnerUser) -> String {
        "kinhin_as \(user.name) chmod 0600 .credentials .credentials_rsaparams .runner 2>/dev/null || true"
    }

    /// Hands one secret to runner N's user through a file, so no argv carries it: `sudo` and `runuser` log their
    /// command lines, and `kinhin_as` must only ever see a path. `printf` is a shell builtin, so it runs no process.
    /// It writes under umask 077 into a staging file in the SSH user's own home, which no runner user can write; a
    /// staging file an interrupted run left (one an older build handed to the runner user, which `>` cannot truncate)
    /// is removed first. The runner user then creates `path` itself, under umask 077 (mode 0600), from the staging file on its standard
    /// input, and the staging file is removed. Nothing privileged touches `path`: it lies in a directory the runner
    /// user owns, where a root `mv`, `chown` or `chmod` could be sent through a symlink to any file in the guest.
    /// The runner command reads the file and removes it (see the `sh -c` bodies). Expects `runnerUserPrelude`.
    static func secretFileScript(value: String, path: String, user: RunnerUser) -> String {
        let stage = "\"$kinhin_template_home/.kinhin-stage-\(user.index)\""
        let write = "umask 077; rm -f \"$1\" && cat > \"$1\""
        return """
            rm -f \(stage)
            (umask 077; printf '%s' \(ShellWord.singleQuoted(value)) > \(stage))
            if ! kinhin_as \(user.name) sh -c \(ShellWord.singleQuoted(write)) sh \(path) < \(stage); then rm -f \(stage); exit 1; fi
            rm -f \(stage)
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
