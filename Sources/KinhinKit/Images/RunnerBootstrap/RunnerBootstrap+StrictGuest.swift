import Foundation

// MARK: - Several `strict` runners in one Tart guest (`runners_per_vm` above 1)

/// A `strict` guest normally holds one runner, so the VM is the boundary around its job. With `runners_per_vm` above 1
/// above 1, each runner is its own guest user (`kinhin-rN`, see `RunnerBootstrap+RunnerUser.swift`) and the boundary
/// between jobs is that user. Two things make the user boundary mean something, and both live here:
///
/// - `lockGuestAdminScript`: the guest's SSH user keeps passwordless `sudo`, and the stock Tart images give it a known
///   password, so any runner user could `su` to it and be root. The password is replaced before any runner starts.
/// - `reapRunnerUserScript`: a runner takes one job, ever. When it is done, everything of its user is removed while its
///   siblings keep running, so nothing a job left behind (a process, a listener, a file in a shared directory) is
///   there for the next one. No user is reused.
extension RunnerBootstrap {
    /// Replaces the SSH user's password with a random one nothing keeps, and fails (so the instance is deleted) unless
    /// that is verified. Runs as the SSH user, before the runner scripts. The new password never appears in an
    /// argument of the logged `sudo` command: it is made and used inside one `sh -c`.
    ///
    /// - macOS: `dscl . -passwd` (with the default as the old password, a SecureToken user being refused otherwise), then `dscl . -authonly` must accept the new password and refuse the image's default
    ///   (`admin`).
    /// - Linux: `chpasswd` (stdin), then the shadow hash must differ from what it was. The account is not locked
    ///   (`passwd -l`): `sshd` with PAM can refuse a locked account even for a key.
    ///
    /// `sshd` allows keys only (`sshHardeningScript`), and kinhin reaches the guest through its key and the guest
    /// agent, so neither needs the password.
    static func lockGuestAdminScript() -> String {
        let randomPassword = "head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \\n'"
        let mac = """
            pw="$(\(randomPassword))" || exit 1
            [ "${#pw}" -ge 32 ] || exit 1
            # The stock images' admin user holds a SecureToken, and macOS refuses a root reset of such a user's password
            # without the old one (`eDSAuthFailed`), so the image's default is given as the old password first. A user
            # without a token (or a password that is not the default) takes the plain root reset instead.
            dscl . -passwd "/Users/$1" admin "$pw" >/dev/null 2>&1 || dscl . -passwd "/Users/$1" "$pw" || exit 1
            dscl . -authonly "$1" "$pw" >/dev/null 2>&1 || exit 1
            if dscl . -authonly "$1" admin >/dev/null 2>&1; then exit 1; fi
            # Screen Sharing is on in the stock images and `launchd` holds its port (5900) on every address, so a runner
            # user can open the VNC handshake. Nothing here needs it (kinhin boots the guest headless), so it goes.
            # Not verified as a failure: the password lock above already keeps the account out.
            launchctl disable system/com.apple.screensharing >/dev/null 2>&1 || true
            launchctl bootout system/com.apple.screensharing >/dev/null 2>&1 || true
            """
        let linux = """
            before="$(getent shadow "$1" | cut -d: -f2)"
            pw="$(\(randomPassword))" || exit 1
            [ "${#pw}" -ge 32 ] || exit 1
            printf '%s:%s\\n' "$1" "$pw" | chpasswd || exit 1
            after="$(getent shadow "$1" | cut -d: -f2)"
            [ -n "$after" ] && [ "$after" != "$before" ] || exit 1
            """
        let inner = """
            if [ "$(uname -s)" = Linux ]; then
            \(linux)
            else
            \(mac)
            fi
            """
        return """
            # runners_per_vm: no runner user may become the guest's admin user with a known password.
            kinhin_admin="$(id -un)"
            if ! sudo -n sh -c \(ShellWord.singleQuoted(inner)) sh "$kinhin_admin"; then
              echo "kinhin: could not replace the password of $kinhin_admin; refusing to share this guest between runners" >&2
              exit 1
            fi
            """
    }

    /// Removes runner N's user and everything of it from a guest whose other runners keep working: its launchd domain
    /// (macOS) and crontab go before the kill loop, so a KeepAlive job cannot respawn, and again once nothing of the
    /// user runs, since a process could put them back until it was killed. Every process of the user is
    /// killed (repeatedly, until none is left), its System V IPC and the files it owns in the
    /// shared directories and the agent directories are deleted, and then its account, group and home. Runs as the SSH
    /// user, which has `sudo`. It ends non-zero unless afterwards the user, its processes, its group and its files are
    /// gone, so the caller can delete the guest instead. A user that is already gone is success.
    ///
    /// `kill -9 -1` as the user signals every process it can, in one system call, which a job that keeps forking cannot
    /// outrun the way it can a `pkill` loop; the loop then catches the stragglers.
    static func reapRunnerUserScript(index: Int) -> String {
        let name = RunnerUser(index: index).name
        let inner = """
            u="$1"
            id "$u" >/dev/null 2>&1 || exit 0
            uid="$(id -u "$u")"
            linux=false; [ "$(uname -s)" = Linux ] && linux=true
            # Linux: a killed process whose parent does not reap it stays a zombie, which `pgrep` still lists and
            # which can neither be killed nor do anything. It is not "alive". `ps` failing falls back to `pgrep`.
            alive() {
              if $linux && command -v ps >/dev/null 2>&1; then
                [ -n "$(ps -U "$uid" -u "$uid" -o stat= 2>/dev/null | grep -v '^Z')" ]
              else
                pgrep -U "$uid" >/dev/null 2>&1
              fi
            }
            # System V shared memory, semaphores and queues outlive their creator and are not files. ipcs names each
            # owner, so this lists `KIND ID` of those owned by $1 (a name before the account is gone, the uid after).
            # Linux prints the owner in the third column, macOS in the fifth.
            owner=5; $linux && owner=3
            ipc_ids() {
              command -v ipcs >/dev/null 2>&1 || return 0
              for k in m s q; do
                ipcs "-$k" 2>/dev/null \\
                  | awk -v k="$k" -v o="$1" -v c="$owner" '$c == o && $2 ~ /^[0-9]+$/ { print k, $2 }'
              done
            }
            # What starts a process for the user without one of its own: its launchd domain, its crontab, lingering.
            unschedule() {
              if $linux; then
                loginctl disable-linger "$u" >/dev/null 2>&1 || true
              else
                launchctl bootout "user/$uid" >/dev/null 2>&1 || true
              fi
              crontab -r -u "$u" >/dev/null 2>&1 || true
            }
            unschedule
            n=0
            while [ "$n" -lt 30 ]; do
              if ! alive; then
                # Until it was killed, a process could put a job or a crontab back. Now none is left to do that.
                unschedule
                alive || break
              fi
              sudo -n -u "$u" kill -9 -1 >/dev/null 2>&1 || true
              pkill -9 -U "$uid" >/dev/null 2>&1 || true
              pkill -9 -u "$uid" >/dev/null 2>&1 || true
              n=$((n + 1))
              sleep 1
            done
            alive && exit 1
            if $linux; then
              # Beside the shared temporary directories: `/var/crash`, and the `tmpfs` and `mqueue` mounts a live attack
              # could write to (`/run/lock`, `/dev/mqueue`, `/run/screen`), which `-xdev` from `/` never reaches.
              dirs="/tmp /var/tmp /dev/shm /var/mail /var/spool /opt /var/crash /run/lock /run/screen /dev/mqueue"
            else
              # Every place a runner user could write that a live attack found on macOS 26.6.2, `/private/var/protected`,
              # the asset locks and `OOPJit` (system daemons' own directories) included.
              dirs="/private/tmp /private/var/tmp /private/var/folders /Users/Shared /Library /private/var/at /private/var/db /private/var/protected /private/var/OOPJit /System/Library/AssetsV2 /opt /usr/local"
            fi
            for d in $dirs; do
              [ -d "$d" ] || continue
              # macOS: a user can lock its own files. `find -delete` as root unlocks each one as it gets to it, but that
              # is a directory's contents before the directory, so what is in a locked one would stay.
              $linux || find "$d" -xdev -uid "$uid" -exec chflags -h nouchg,nouappnd {} + >/dev/null 2>&1
              find "$d" -xdev -uid "$uid" -delete >/dev/null 2>&1
            done
            rm -f "/etc/sudoers.d/$u"
            ipc_ids "$u" | while read -r k id; do ipcrm "-$k" "$id" >/dev/null 2>&1; done
            if $linux; then
              userdel -r -f "$u" >/dev/null 2>&1 || true
              getent group "$u" >/dev/null 2>&1 && groupdel "$u" >/dev/null 2>&1
            else
              home="$(dscl . -read "/Users/$u" NFSHomeDirectory 2>/dev/null | sed -n 's/^NFSHomeDirectory: //p')"
              dscl . -delete "/Users/$u" >/dev/null 2>&1 || true
              dscl . -delete "/Groups/$u" >/dev/null 2>&1 || true
              if [ -n "$home" ] && [ "$home" = "/Users/$u" ]; then
                chflags -R -P nouchg,nouappnd "$home" >/dev/null 2>&1
                rm -rf "$home"
              fi
            fi
            id "$u" >/dev/null 2>&1 && exit 1
            alive && exit 1
            # Its IPC, which the files check below cannot see.
            [ -z "$(ipc_ids "$uid")" ] || exit 1
            if $linux; then
              # The same places the deletion covered, and the user's group.
              getent group "$u" >/dev/null 2>&1 && exit 1
              # shellcheck disable=SC2086
              [ -z "$(find /home $dirs -xdev -uid "$uid" -print -quit 2>/dev/null)" ] || exit 1
            else
              dscl . -read "/Groups/$u" >/dev/null 2>&1 && exit 1
              # The same places the deletion covered, so what it sweeps and what it checks cannot drift apart.
              # shellcheck disable=SC2086
              [ -z "$(find /Users /home $dirs -xdev -uid "$uid" -print -quit 2>/dev/null)" ] || exit 1
            fi
            exit 0
            """
        return """
            # runners_per_vm: \(name)'s job is over; nothing of it stays beside its siblings.
            sudo -n sh -c \(ShellWord.singleQuoted(inner)) sh \(name)
            """
    }
}
