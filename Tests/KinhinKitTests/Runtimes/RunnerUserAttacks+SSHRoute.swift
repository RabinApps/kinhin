import Foundation

/// The way kinhin reaches a shared guest once its agent is stopped: SSH as `admin`, with a key only the host has.
extension RunnerUserAttacks {
    /// What `kinhin toolchains add` gives a script: who it is, its home, a login shell, sudo, and stdin read to the end.
    static let adminShellProbe = #"""
        {
        echo "USER=$(id -un) HOME=$HOME"
        shopt -q login_shell && echo LOGIN
        echo "SUDO=$(sudo -n id -u 2>&1)"
        echo "BREW=$(command -v brew)"
        echo "ARGS=$# $-"
        # Quiet for longer than the keep-alive interval.
        sleep "${KINHIN_QUIET:-0}"
        echo END
        } </dev/null
        """#

    /// Runner 1 looks for anything that would let it in as `admin`, or pose as this guest to kinhin.
    static let sshRoute = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" 2>/dev/null; }
        keys=/Users/admin/.ssh/authorized_keys
        host=/etc/ssh/ssh_host_ed25519_key
        sudo -n grep -q '^ssh-' "$keys" && echo "CONTROL:authorized-keys-exist"
        sudo -n grep -q 'PRIVATE KEY' "$host" && echo "CONTROL:host-key-exists"
        attack "cat $keys" | grep -q . && echo "LEAK:reads-authorized-keys"
        attack "ls /Users/admin/.ssh" | grep -q . && echo "LEAK:lists-admin-ssh"
        attack "cat $host" | grep -q . && echo "LEAK:reads-host-key"
        for f in "$keys" /Users/admin/.ssh /Users/admin "$host" /etc/ssh /etc/ssh/sshd_config /etc/ssh/sshd_config.d; do
          attack "[ -w '$f' ]" && echo "LEAK:writable-$f"
        done
        # The host's key must have no private half in the guest, for anyone.
        private="$(sudo -n find /Users/admin/.ssh /Users/kinhin-r1 /var/root/.ssh -type f \
          -exec grep -l 'PRIVATE KEY' {} + 2>/dev/null)"
        [ -z "$private" ] || echo "LEAK:private-key-in-guest-$private"
        echo "CONTROL:private-keys-searched"

        ssh_as() { attack "/usr/bin/ssh -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 $1 id -un"; }
        attack 'nc -z -w 5 127.0.0.1 22' && echo "CONTROL:sshd-listens"
        ssh_as admin@127.0.0.1 | grep -q admin && echo "LEAK:ssh-as-admin"
        # With a key of its own, which nobody trusts.
        attack 'ssh-keygen -q -t ed25519 -N "" -f "$HOME/own" && [ -s "$HOME/own" ]' && echo "CONTROL:own-key-made"
        ssh_as '-i "$HOME/own" admin@127.0.0.1' | grep -q admin && echo "LEAK:ssh-as-admin-with-own-key"
        why="$(kinhin_as kinhin-r1 /usr/bin/ssh -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null admin@127.0.0.1 id 2>&1)"
        echo "$why" | grep -q 'Permission denied' && echo "CONTROL:ssh-asked-and-was-refused"
        true
        """#

    static let sshRouteControls = [
        "authorized-keys-exist", "host-key-exists", "private-keys-searched", "sshd-listens", "own-key-made",
        "ssh-asked-and-was-refused",
    ]
}
