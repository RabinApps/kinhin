import Foundation

// MARK: - Per-user network rules for several `strict` runners in one Tart guest

/// Runner users of one `strict` guest share one network stack, so job A can connect to job B's `localhost` or VM-IP
/// services (a dev server, a database, a debug port). What can and cannot be done about that, by guest OS:
///
/// **macOS (pf), done here.** pf's `user` keyword matches the owner of the *local socket on the side being
/// evaluated*: the sender's socket for `out`, the receiver's (the listener, found by the destination tuple) for `in`.
/// A loopback connection (and a connection to the guest's own VM address, which the kernel also delivers over `lo0`)
/// is evaluated twice, once `out` and once `in` on `lo0`. No single rule can say "sender's user differs from the
/// receiver's". Two rules and a tag can: the `out` pass tags the packet with its sender's runner (the tag lives on the
/// packet, which crosses `lo0` as one mbuf), and the `in` pass drops a packet that carries runner X's tag when the
/// receiving socket belongs to a different runner. A user's own loopback traffic, traffic to or from non-runner users
/// (`admin`/root: the guest agent, `sshd`), and everything on `en0` (the internet, DNS, DHCP, SSH) never matches.
/// The tag rules use `no state` so the `in` pass is evaluated by rule, not waved through by the state the `out` pass
/// would have made.
///
/// That is a belief about pf's behaviour on `lo0`, not something checked live, so the script **verifies it in the
/// guest** after loading the rules: a listener per runner user, then connections as each user to its own listener (must
/// work) and to the sibling's (must fail), on `127.0.0.1` and on the VM's address. If the rules do not load, or the
/// probe shows a sibling still reachable, or a user lost its own loopback, the script exits non-zero.
///
/// Fail closed, not warn: `strict_runners_per_vm` is only sold as a boundary, the caller already deletes the instance
/// when `lockGuestAdminScript` fails, and a warning nobody reads leaves jobs believing in a boundary that is not there.
/// The cost is that if pf does not behave as described, shared strict macOS VMs cannot start until the rules change;
/// that is visible and the honest outcome.
///
/// What this cannot do (and does not claim): stop a runner from binding a port a sibling wants (pf sees no `bind`;
/// the sibling's connect to it is then refused rather than answered, so a squatted port is a denial of service, not an
/// impersonation), limit CPU, memory, disk or the rate of outbound traffic to the internet, or separate the two users'
/// traffic to remote hosts.
///
/// **Linux (nftables / iptables owner), not achievable, so nothing is installed.** `meta skuid` / `-m owner` need
/// `skb->sk`, which exists for the *sender* of a locally generated packet. On the receive side the socket is only known
/// for established TCP flows (never for the first SYN to a listener, and loopback orphans the skb), and `socket` matches
/// transparent/mark/wildcard/cgroup, not uid. So "connect to a port another user listens on" cannot be recognised, and
/// "drop every runner's loopback" would break each job's own `localhost`. The honest subset needs a network namespace
/// per runner (or per-user cgroups with delegated `socket cgroupv2` matches), which changes how runners are launched.
/// On Linux the script prints a warning and succeeds; `docs/isolation.md` says the network stack stays shared.
extension RunnerBootstrap {
    /// What a `strict` guest with several runners needs before the forge script runs: the runner users exist already
    /// (the forge script's own creation then finds them), they are kept out of the `docker` group (`strict` gives no
    /// Docker access, and a Docker socket is root), and the per-user network rules are loaded and probed. A failure
    /// ends the script, so the instance is not used.
    static func strictSharedGuestPrefix(runnerCount: Int) -> String {
        let users = (1...max(1, runnerCount)).map { createRunnerUserScript(RunnerUser(index: $0)) }
        return
            ([
                runnerUserPrelude, "set -e", "KINHIN_NO_DOCKER_GROUP=1; export KINHIN_NO_DOCKER_GROUP",
            ] + users + [runnerUserNetworkRulesScript(runnerCount: runnerCount), "set +e"]).joined(separator: "\n")
            + "\n"
    }

    /// Anchor under `com.apple/`, which the stock `/etc/pf.conf` evaluates (`anchor "com.apple/*"`).
    static let runnerNetworkAnchor = "com.apple/kinhin-runners"
    static let runnerNetworkProxyV4 = "127.0.0.254"
    static let runnerNetworkProxyV6 = "fd6b:696e:6869:6e00::1"
    static let runnerNetworkProxyPort = 45999
    static let runnerNetworkGatekeeperLabel = "dev.kinhin.netgate"
    static let runnerNetworkGatekeeperPath = "/usr/local/libexec/kinhin-netgate.pl"
    static let runnerNetworkGatekeeperPlistPath = "/Library/LaunchDaemons/dev.kinhin.netgate.plist"
    static let runnerNetworkGatekeeperReadyPath = "/var/run/kinhin-netgate.ready"
    /// Root gatekeeper files in the macOS guest.
    static var runnerNetworkGatekeeperSource: String {
        String(decoding: PackageResources.Netgate_pl, as: UTF8.self)
    }

    /// Installs and verifies the per-user loopback rules for runner users `kinhin-r1...kinhin-rN`. Runs as the SSH user
    /// (it has `sudo`), after every runner user exists (pf resolves the users' ids when it loads) and before any runner
    /// starts: the probe starts and stops short-lived listeners as two of the users. `runnerCount` of 1 or less needs
    /// no rules and does nothing.
    static func runnerUserNetworkRulesScript(runnerCount: Int) -> String {
        guard runnerCount > 1 else {
            return ": # strict_runners_per_vm: one runner user, no sibling on the network stack"
        }
        let indices = Array(1...runnerCount)
        let uidLines = indices.map { index in
            let name = RunnerUser(index: index).name
            return """
                kinhin_uid_\(index)="$(id -u \(name) 2>/dev/null)"
                [ -n "$kinhin_uid_\(index)" ] || kinhin_net_fail "user \(name) does not exist"
                """
        }.joined(separator: "\n")
        let ruleLines = indices.map { index -> String in
            let others = indices.filter { $0 != index }.map { "$kinhin_uid_\($0)" }.joined(separator: " ")
            return """
                pass out quick on lo0 proto { tcp udp } from any to any user $kinhin_uid_\(index) tag KINHIN_R\(index) no state
                block drop in quick on lo0 proto { tcp udp } from any to any tagged KINHIN_R\(index) user { \(others) }
                """
        }.joined(separator: "\n")
        let anchor = runnerNetworkAnchor
        return #"""
            # strict_runners_per_vm: a runner user may not connect to a socket another runner user owns.
            kinhin_net_fail() {
              sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
              echo "kinhin: runner network rules: $1; refusing to share this guest between runners" >&2
              exit 1
            }
            if [ "$(uname -s)" = Linux ]; then
              echo "kinhin: warning: runner users of this Linux guest share one network stack; no per-user rule can express it (nftables cannot see a listener's owner), so none is installed" >&2
            else
              PATH="$PATH:/sbin:/usr/sbin"
            \#(uidLines)
              kinhin_rules="$(cat <<KINHIN_PF
            \#(ruleLines)
            KINHIN_PF
            )"
              sudo -n pfctl -f /etc/pf.conf >/dev/null 2>&1 || kinhin_net_fail "could not load /etc/pf.conf"
              sudo -n pfctl -E >/dev/null 2>&1 || kinhin_net_fail "could not enable pf"
              printf '%s\n' "$kinhin_rules" | sudo -n pfctl -a \#(anchor) -f - >/dev/null 2>&1 || kinhin_net_fail "pf refused the rules"
              kinhin_loaded="$(sudo -n pfctl -a \#(anchor) -sr 2>/dev/null)"
            \#(indices.map { "  printf '%s\\n' \"$kinhin_loaded\" | grep -q 'tagged KINHIN_R\($0)' || kinhin_net_fail \"rules for runner \($0) are not loaded\"" }.joined(separator: "\n"))

              # Verify the behaviour pf is believed to have: own loopback works, a sibling's does not.
              kinhin_marker="kinhin-probe-"; kinhin_marker="${kinhin_marker}listener"
              kinhin_listen() {
                sudo -n -u "$1" perl -MIO::Socket::INET -e 'alarm 40; my $s = IO::Socket::INET->new(Listen => 8, LocalAddr => "0.0.0.0", LocalPort => $ARGV[0], ReuseAddr => 1) or exit 2; while (my $c = $s->accept) { print $c "kinhin\n"; close $c }' "$2" "$kinhin_marker" >/dev/null 2>&1 &
              }
              kinhin_connect() {
                sudo -n -u "$1" perl -MIO::Socket::INET -e 'alarm 6; my $s = IO::Socket::INET->new(PeerAddr => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; exit(defined $l && $l =~ /kinhin/ ? 0 : 1)' "$2" "$3" >/dev/null 2>&1
              }
              kinhin_listen kinhin-r1 49401
              kinhin_listen kinhin-r2 49402
              sleep 1
              kinhin_hosts="127.0.0.1"
              kinhin_ip="$(ipconfig getifaddr en0 2>/dev/null)"
              if [ -n "$kinhin_ip" ]; then kinhin_hosts="127.0.0.1 $kinhin_ip"; else echo "kinhin: warning: no en0 address; the VM address was not probed" >&2; fi
              for kinhin_host in $kinhin_hosts; do
                kinhin_connect kinhin-r1 "$kinhin_host" 49401 || kinhin_net_fail "runner 1 lost its own loopback service on $kinhin_host"
                kinhin_connect kinhin-r2 "$kinhin_host" 49402 || kinhin_net_fail "runner 2 lost its own loopback service on $kinhin_host"
                if kinhin_connect kinhin-r1 "$kinhin_host" 49402; then kinhin_net_fail "runner 1 still reaches runner 2 on $kinhin_host"; fi
                if kinhin_connect kinhin-r2 "$kinhin_host" 49401; then kinhin_net_fail "runner 2 still reaches runner 1 on $kinhin_host"; fi
              done
              sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
            fi
            """#
    }
}
