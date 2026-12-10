import Foundation

// MARK: - `runner_sandbox`: runners walled off inside a shared Linux guest

/// With `runner_sandbox: true`, each long-lived runner process of a Linux guest runs as its own Unix user in its own
/// PID, mount and IPC namespaces (util-linux `unshare`), with a private `/tmp`, `/var/tmp`, `/dev/shm` and
/// `/run/lock`, no supplementary groups, no capabilities, `no_new_privs` (so `sudo` cannot work) and the Docker,
/// containerd and Podman sockets masked. The guest's kernel and network are shared, so this is weaker than one VM per
/// job. A guest that cannot create the sandbox fails registration; there is no unsandboxed fallback.
///
/// It needs `CAP_SYS_ADMIN` where the script runs: a Tart Linux VM has it through `sudo`, an Apple container gets it
/// from `AppleContainerRuntime`, and a Docker container does not.
extension RunnerBootstrap {
    /// PID 1 of a runner's namespaces, still root: `$1` is the runner user, the rest its command. It stays as PID 1
    /// (rather than `exec`ing) so that orphaned job processes are reaped.
    static let sandboxInitScript = """
        set -e
        for d in /tmp /var/tmp /dev/shm /run/lock; do
          if [ -d "$d" ]; then mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs "$d"; fi
        done
        if grep -qs ' /dev/mqueue ' /proc/mounts; then mount -t mqueue mqueue /dev/mqueue; fi
        for s in /run/docker.sock /var/run/docker.sock /run/containerd/containerd.sock /run/podman/podman.sock; do
          if [ -S "$s" ]; then mount --bind /dev/null "$s"; fi
        done
        u="$1"
        shift
        g="$(id -g "$u")"
        set +e
        setpriv --reuid="$u" --regid="$g" --clear-groups --no-new-privs --inh-caps=-all --bounding-set=-all -- "$@"
        exit $?
        """

    /// Defines `kinhin_start USER CMD…` (`kinhin_as` inside a new sandbox) and stops the script unless this guest can
    /// build one. Follows `runnerUserPrelude`.
    static let sandboxPrelude = """
        if [ "$(uname -s)" != Linux ]; then
          echo "kinhin: runner_sandbox needs a Linux guest" >&2
          exit 1
        fi
        kinhin_sandbox_init=\(shellQuote(sandboxInitScript))
        kinhin_start() {
          local kinhin_sandboxed=1
          kinhin_as "$@"
        }
        if ! $kinhin_sudo unshare --mount --pid --ipc --fork --kill-child --mount-proc -- \\
          sh -c "$kinhin_sandbox_init" kinhin-sandbox nobody true; then
          echo "kinhin: runner_sandbox: this guest cannot create the sandbox (it needs util-linux and CAP_SYS_ADMIN)" >&2
          exit 1
        fi
        """

    /// The function that starts a runner process.
    static func startCommand(_ sandbox: Bool) -> String { sandbox ? "kinhin_start" : "kinhin_as" }
}
