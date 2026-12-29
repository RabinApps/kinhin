import Foundation

// MARK: - `runner_sandbox`: runners walled off inside a shared Linux guest

/// With `runner_sandbox: true`, each long-lived runner process of a Linux guest runs as its own Unix user in its own
/// PID, mount and IPC namespaces (util-linux `unshare`), with a private `/tmp`, `/var/tmp`, `/dev/shm` and
/// `/run/lock`, no supplementary groups, no capabilities, `no_new_privs` (so `sudo` cannot work) and the Docker,
/// containerd and Podman sockets masked. The guest's kernel and network are shared, so this is weaker than one VM per
/// job. A guest that cannot create the sandbox fails registration; there is no unsandboxed fallback.
///
/// Services that start processes for a user would put them outside all of this. `sshd` refuses the runner users
/// (`denyRunnerSSHScript`); the system bus and `/run/user` are hidden, so no `systemd --user` manager can be reached
/// or started; `crontab` and `at` rely on set-user-ID or set-group-ID bits, which `no_new_privs` ignores.
///
/// It needs `CAP_SYS_ADMIN` where the script runs: a Tart Linux VM has it through `sudo`, an Apple container gets it
/// from `AppleContainerRuntime`, and a Docker container does not.
extension RunnerBootstrap {
    /// PID 1 of a runner's namespaces, still root: `$1` is the runner user, the rest its command. It stays as PID 1
    /// (rather than `exec`ing) so that orphaned job processes are reaped.
    static let sandboxInitScript = """
        set -e
        for d in /tmp /var/tmp /dev/shm /run/lock /run/user; do
          if [ -d "$d" ]; then mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs "$d"; fi
        done
        if grep -qs ' /dev/mqueue ' /proc/mounts; then mount -t mqueue mqueue /dev/mqueue; fi
        for s in /run/docker.sock /var/run/docker.sock /run/containerd/containerd.sock /run/podman/podman.sock \\
            /run/dbus/system_bus_socket /var/run/dbus/system_bus_socket; do
          if [ -S "$s" ]; then mount --bind /dev/null "$s"; fi
        done
        u="$1"
        shift
        g="$(id -g "$u")"
        set +e
        setpriv --reuid="$u" --regid="$g" --clear-groups --no-new-privs --inh-caps=-all --bounding-set=-all -- "$@"
        exit $?
        """

    /// A runner user owns its home, so a job can add a key to `authorized_keys` and `ssh` back in as itself, outside
    /// the sandbox. Where the guest has `sshd`, this denies every `kinhin-r*` user, reloads a listening daemon and
    /// checks the effective config, stopping the script if either cannot be done. `DenyUsers` lines accumulate, so
    /// the guest's own stay in force. A guest without `sshd` is left alone. Expects `runnerUserPrelude`.
    static let denyRunnerSSHScript = """
        kinhin_sshd="$(PATH="$PATH:/usr/local/sbin:/usr/sbin" command -v sshd || true)"
        if [ -n "$kinhin_sshd" ]; then
          $kinhin_sudo mkdir -p /etc/ssh/sshd_config.d
          printf '%s\\n' '# Written by kinhin: sandboxed runner users must not log in.' 'DenyUsers kinhin-r*' \\
            | $kinhin_sudo tee /etc/ssh/sshd_config.d/001-kinhin-runners.conf >/dev/null
          $kinhin_sudo chmod 0644 /etc/ssh/sshd_config.d/001-kinhin-runners.conf
          # `sshd -T` needs the privilege-separation directory (see `sshHardeningScript`).
          $kinhin_sudo mkdir -p -m 0755 /run/sshd
          if ! $kinhin_sudo systemctl reload ssh >/dev/null 2>&1 \\
            && ! $kinhin_sudo systemctl reload sshd >/dev/null 2>&1 \\
            && ! $kinhin_sudo sh -c 'kill -HUP "$(cat /run/sshd.pid)"' >/dev/null 2>&1 \\
            && grep -qsx sshd /proc/[0-9]*/comm; then
            echo "kinhin: runner_sandbox: cannot reload sshd, so runner users could still log in over SSH" >&2
            exit 1
          fi
          kinhin_sshd_says="$($kinhin_sudo "$kinhin_sshd" -T -C user=kinhin-r1,host=localhost,addr=127.0.0.1 2>&1 || true)"
          case "$kinhin_sshd_says" in
            *"denyusers kinhin-r*"*) ;;
            *)
              echo "kinhin: runner_sandbox: sshd does not deny SSH to the runner users (is" \\
                "/etc/ssh/sshd_config.d included from sshd_config?)" >&2
              exit 1
              ;;
          esac
        fi
        """

    /// Defines `kinhin_start USER CMD…` (`kinhin_as` inside a new sandbox) and stops the script unless this guest can
    /// build one and keep its users out of `sshd`. Follows `runnerUserPrelude`.
    static let sandboxPrelude = """
        if [ "$(uname -s)" != Linux ]; then
          echo "kinhin: runner_sandbox needs a Linux guest" >&2
          exit 1
        fi
        kinhin_sandbox_init=\(ShellWord.singleQuoted(sandboxInitScript))
        kinhin_start() {
          local kinhin_sandboxed=1
          kinhin_as "$@"
        }
        if ! $kinhin_sudo unshare --mount --pid --ipc --fork --kill-child --mount-proc -- \\
          sh -c "$kinhin_sandbox_init" kinhin-sandbox nobody true; then
          echo "kinhin: runner_sandbox: this guest cannot create the sandbox (it needs util-linux and CAP_SYS_ADMIN)" >&2
          exit 1
        fi
        \(denyRunnerSSHScript)
        """

    /// The function that starts a runner process.
    static func startCommand(_ sandbox: Bool) -> String { sandbox ? "kinhin_start" : "kinhin_as" }
}
