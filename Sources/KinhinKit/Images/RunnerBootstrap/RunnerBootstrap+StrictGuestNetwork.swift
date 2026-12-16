import Foundation

extension RunnerBootstrap {
    static let runnerNetworkAnchor = "com.apple/kinhin-runners"
    static let runnerNetworkProxyV4 = "127.0.0.254"
    static let runnerNetworkProxyV6 = "fd6b:696e:6869:6e00::1"
    static let runnerNetworkProxyPort = 45999
    static let runnerNetworkGatekeeperLabel = "dev.kinhin.netgate"
    static let runnerNetworkGatekeeperPath = "/usr/local/libexec/kinhin-netgate.pl"
    static let runnerNetworkGatekeeperPlistPath = "/Library/LaunchDaemons/dev.kinhin.netgate.plist"
    static let runnerNetworkGatekeeperReadyPath = "/var/run/kinhin-netgate.ready"
    static var runnerNetworkGatekeeperSource: String {
        String(decoding: PackageResources.Netgate_pl, as: UTF8.self)
    }

    static func strictSharedGuestPrefix(runnerCount: Int) -> String {
        let users = (1...max(1, runnerCount)).map { createRunnerUserScript(RunnerUser(index: $0)) }
        return
            ([
                runnerUserPrelude, "set -e", "KINHIN_NO_DOCKER_GROUP=1; export KINHIN_NO_DOCKER_GROUP",
            ] + users + [runnerUserNetworkRulesScript(runnerCount: runnerCount), "set +e"]).joined(separator: "\n")
            + "\n"
    }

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
        let proxyRules = """
            no rdr on lo0 inet proto { tcp udp } from \(runnerNetworkProxyV4) to any
            no rdr on lo0 inet proto { tcp udp } from any to \(runnerNetworkProxyV4)
            no rdr on lo0 inet6 proto { tcp udp } from \(runnerNetworkProxyV6) to any
            no rdr on lo0 inet6 proto { tcp udp } from any to \(runnerNetworkProxyV6)
            rdr on lo0 inet proto { tcp udp } from any to any -> \(runnerNetworkProxyV4) port \(runnerNetworkProxyPort)
            rdr on lo0 inet6 proto { tcp udp } from any to any -> \(runnerNetworkProxyV6) port \(runnerNetworkProxyPort)
            pass out quick on lo0 proto { tcp udp } from \(runnerNetworkProxyV4) to any user root
            pass out quick on lo0 proto { tcp udp } from \(runnerNetworkProxyV6) to any user root
            pass out quick on lo0 proto udp from \(runnerNetworkProxyV4) to \(runnerNetworkProxyV4)
            pass out quick on lo0 proto udp from \(runnerNetworkProxyV6) to \(runnerNetworkProxyV6)
            block drop out quick on lo0 proto { tcp udp } from \(runnerNetworkProxyV4) to any
            block drop out quick on lo0 proto { tcp udp } from \(runnerNetworkProxyV6) to any
            pass in quick on lo0 proto { tcp udp } from any to \(runnerNetworkProxyV4) user root
            pass in quick on lo0 proto { tcp udp } from any to \(runnerNetworkProxyV6) user root
            block drop in quick on lo0 proto { tcp udp } from any to \(runnerNetworkProxyV4)
            block drop in quick on lo0 proto { tcp udp } from any to \(runnerNetworkProxyV6)
            pass quick on lo0 proto { tcp udp } from any to any
            """
        let ruleLines = proxyRules
        let anchor = runnerNetworkAnchor
        let gatekeeperSource = runnerNetworkGatekeeperSource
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
              kinhin_gatekeeper_ready="${KINHIN_NETGATE_READY_FILE:-/var/run/kinhin-netgate.ready}"
              rm -f "$kinhin_gatekeeper_ready"
              tee \#(runnerNetworkGatekeeperPath) >/dev/null <<'KINHIN_NETGATE'
            \#(gatekeeperSource)
            KINHIN_NETGATE
              chmod 755 \#(runnerNetworkGatekeeperPath)
              tee \#(runnerNetworkGatekeeperPlistPath) >/dev/null <<'KINHIN_PLIST'
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>\#(runnerNetworkGatekeeperLabel)</string>
              <key>ProgramArguments</key>
              <array>
                <string>/usr/bin/perl</string>
                <string>\#(runnerNetworkGatekeeperPath)</string>
            \#(indices.map { index in "                <string>\(600 + index)</string>" }.joined(separator: "\n"))
              </array>
              <key>RunAtLoad</key>
              <true/>
            </dict>
            </plist>
            KINHIN_PLIST
              sudo -n launchctl bootout system/\#(runnerNetworkGatekeeperLabel) >/dev/null 2>&1 || true
              sudo -n launchctl bootstrap system \#(runnerNetworkGatekeeperPlistPath) || kinhin_net_fail "could not start the network gatekeeper"
              kinhin_ready=0
              for kinhin_i in $(seq 1 50); do
                if [ -f "$kinhin_gatekeeper_ready" ]; then kinhin_ready=1; break; fi
                sleep 0.1
              done
              [ "$kinhin_ready" = 1 ] || kinhin_net_fail "network gatekeeper did not start"
              ifconfig lo0 alias \#(runnerNetworkProxyV4)
              ifconfig lo0 inet6 alias \#(runnerNetworkProxyV6)

              kinhin_rules="$(cat <<KINHIN_PF
            \#(ruleLines)
            KINHIN_PF
            )"
              sudo -n pfctl -f /etc/pf.conf >/dev/null 2>&1 || kinhin_net_fail "could not load /etc/pf.conf"
              sudo -n pfctl -E >/dev/null 2>&1 || kinhin_net_fail "could not enable pf"
              printf '%s\n' "$kinhin_rules" | sudo -n pfctl -a \#(anchor) -f - >/dev/null 2>&1 || kinhin_net_fail "pf refused the rules"
              kinhin_loaded="$(sudo -n pfctl -a \#(anchor) -sr 2>/dev/null)"
              printf '%s\n' "$kinhin_loaded" | grep -q 'pass quick on lo0' || kinhin_net_fail "proxy rules are not loaded"

              # Verify the behaviour pf is believed to have: own loopback works, a sibling's does not.
              kinhin_marker="kinhin-probe-"; kinhin_marker="${kinhin_marker}listener"
              kinhin_listen() {
                sudo -n -u "$1" perl -MIO::Socket::INET -e 'alarm 40; my $s = IO::Socket::INET->new(Listen => 8, LocalAddr => $ARGV[0], LocalPort => $ARGV[1], ReuseAddr => 1) or exit 2; while (my $c = $s->accept) { print $c "kinhin\n"; close $c }' "$2" "$3" "$kinhin_marker" >/dev/null 2>&1 &
              }
              kinhin_connect() {
                sudo -n -u "$1" perl -MIO::Socket::INET -e 'alarm 6; my $s = IO::Socket::INET->new(PeerAddr => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; exit(defined $l && $l =~ /kinhin/ ? 0 : 1)' "$2" "$3" >/dev/null 2>&1
              }
              kinhin_listen kinhin-r1 0.0.0.0 49401
              kinhin_listen kinhin-r2 ::1 49402
              sleep 1
              kinhin_hosts="127.0.0.1 ::1"
              kinhin_ip="$(ipconfig getifaddr en0 2>/dev/null)"
              if [ -n "$kinhin_ip" ]; then kinhin_hosts="$kinhin_hosts $kinhin_ip"; else echo "kinhin: warning: no en0 address; the VM address was not probed" >&2; fi
              for kinhin_host in $kinhin_hosts; do
                kinhin_connect kinhin-r1 "$kinhin_host" 49401 || kinhin_net_fail "runner 1 lost its own loopback service on $kinhin_host"
                kinhin_connect kinhin-r2 "$kinhin_host" 49402 || kinhin_net_fail "runner 2 lost its own loopback service on $kinhin_host"
                if kinhin_connect kinhin-r1 "$kinhin_host" 49402; then kinhin_net_fail "runner 1 still reaches runner 2 on $kinhin_host"; fi
                if kinhin_connect kinhin-r2 "$kinhin_host" 49401; then kinhin_net_fail "runner 2 still reaches runner 1 on $kinhin_host"; fi
                kinhin_connect kinhin-r1 "$kinhin_host" 49403 || true
                kinhin_connect kinhin-r2 "$kinhin_host" 49403 || true
              done
              sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
            fi
            """#
    }
}
