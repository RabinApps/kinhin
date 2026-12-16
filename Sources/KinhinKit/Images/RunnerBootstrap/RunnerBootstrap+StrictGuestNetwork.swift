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
        let listenLines = indices.map { index -> String in
            let name = RunnerUser(index: index).name
            let port = 49400 + index
            return """
                kinhin_listen \(name) 0.0.0.0 \(port)
                kinhin_listen \(name) ::1 \(port)
                """
        }.joined(separator: "\n")
        let probeLines = indices.flatMap { index -> [String] in
            let name = RunnerUser(index: index).name
            var lines = [
                "kinhin_connect \(name) \"$kinhin_host\" \(49400 + index) || kinhin_net_fail \"runner \(index) lost its own loopback service on $kinhin_host\""
            ]
            for other in indices where other != index {
                lines.append(
                    "if kinhin_connect \(name) \"$kinhin_host\" \(49400 + other); then kinhin_net_fail \"runner \(index) still reaches runner \(other) on $kinhin_host\"; fi"
                )
            }
            return lines
        }.joined(separator: "\n")
        return #"""
            # strict_runners_per_vm: a runner user may not connect to a socket another runner user owns.
            kinhin_gatekeeper_ready="${KINHIN_NETGATE_READY_FILE:-\#(runnerNetworkGatekeeperReadyPath)}"
            kinhin_pf_loaded=0
            kinhin_net_fail() {
              sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
              if [ "$kinhin_pf_loaded" = 1 ]; then
                sudo -n pfctl -a \#(runnerNetworkAnchor) -F all >/dev/null 2>&1 || true
              fi
              sudo -n launchctl bootout system/\#(runnerNetworkGatekeeperLabel) >/dev/null 2>&1 || true
              sudo -n rm -f "$kinhin_gatekeeper_ready" >/dev/null 2>&1 || true
              echo "kinhin: runner network rules: $1; refusing to share this guest between runners" >&2
              exit 1
            }
            if [ "$(uname -s)" = Linux ]; then
              echo "kinhin: warning: runner users of this Linux guest share one network stack; no per-user rule can express it (nftables cannot see a listener's owner), so none is installed" >&2
            else
              PATH="$PATH:/sbin:/usr/sbin"
            \#(uidLines)
              sudo -n mkdir -p /usr/local/libexec
              sudo -n tee \#(runnerNetworkGatekeeperPath) >/dev/null <<'KINHIN_NETGATE'
            \#(runnerNetworkGatekeeperSource)
            KINHIN_NETGATE
              sudo -n chmod 755 \#(runnerNetworkGatekeeperPath)
              sudo -n mkdir -p /Library/LaunchDaemons
              sudo -n tee \#(runnerNetworkGatekeeperPlistPath) >/dev/null <<'KINHIN_PLIST'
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
              # Removing the ready file after bootout ensures a file left by an old daemon cannot look like the new one.
              sudo -n rm -f "$kinhin_gatekeeper_ready"
              kinhin_ensure_alias() {
                kinhin_alias_addr="$1"; shift
                sudo -n ifconfig lo0 "$@" >/dev/null 2>&1 && return 0
                # An alias already configured makes SIOCAIFADDR fail with "File exists"; accept that case only.
                ifconfig lo0 2>/dev/null | awk -v a="$kinhin_alias_addr" '{ for (i = 1; i <= NF; i++) if ($i == a) found = 1 } END { exit !found }' && return 0
                kinhin_net_fail "could not add the proxy alias $kinhin_alias_addr to lo0"
              }
              kinhin_ensure_alias \#(runnerNetworkProxyV4) alias \#(runnerNetworkProxyV4)
              kinhin_ensure_alias \#(runnerNetworkProxyV6) inet6 alias \#(runnerNetworkProxyV6)
              kinhin_booted=0
              for kinhin_try in $(seq 1 10); do
                if sudo -n launchctl bootstrap system \#(runnerNetworkGatekeeperPlistPath) >/dev/null 2>&1; then kinhin_booted=1; break; fi
                # A launchctl bootout that has not finished unloading the old daemon makes bootstrap fail; retry.
                sudo -n launchctl bootout system/\#(runnerNetworkGatekeeperLabel) >/dev/null 2>&1 || true
                sleep 0.1
              done
              [ "$kinhin_booted" = 1 ] || kinhin_net_fail "could not start the network gatekeeper"
              kinhin_ready=0
              for kinhin_i in $(seq 1 50); do
                if [ -f "$kinhin_gatekeeper_ready" ]; then kinhin_ready=1; break; fi
                sleep 0.1
              done
              [ "$kinhin_ready" = 1 ] || kinhin_net_fail "network gatekeeper did not start"

              kinhin_rules="$(cat <<KINHIN_PF
            \#(proxyRules)
            KINHIN_PF
            )"
              sudo -n pfctl -f /etc/pf.conf >/dev/null 2>&1 || kinhin_net_fail "could not load /etc/pf.conf"
              sudo -n pfctl -E >/dev/null 2>&1 || kinhin_net_fail "could not enable pf"
              printf '%s\n' "$kinhin_rules" | sudo -n pfctl -a \#(runnerNetworkAnchor) -f - >/dev/null 2>&1 || kinhin_net_fail "pf refused the rules"
              kinhin_pf_loaded=1
              kinhin_loaded="$(sudo -n pfctl -a \#(runnerNetworkAnchor) -sr 2>/dev/null)"
              printf '%s\n' "$kinhin_loaded" | grep -q 'pass quick on lo0' || kinhin_net_fail "proxy rules are not loaded"

              # Verify the behaviour pf is believed to have: own loopback works, a sibling's does not.
              kinhin_marker="kinhin-probe-listener"
              kinhin_listen() {
                sudo -n -u "$1" perl -MIO::Socket::IP -e 'alarm 40; my $s = IO::Socket::IP->new(Listen => 8, LocalAddr => $ARGV[0], LocalPort => $ARGV[1], ReuseAddr => 1) or exit 2; while (my $c = $s->accept) { print $c "kinhin\n"; close $c }' "$2" "$3" "$kinhin_marker" >/dev/null 2>&1 &
              }
              kinhin_connect() {
                sudo -n -u "$1" perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(PeerAddr => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; exit(defined $l && $l =~ /kinhin/ ? 0 : 1)' "$2" "$3" >/dev/null 2>&1
              }
            \#(listenLines)
              sleep 1
              kinhin_hosts="127.0.0.1 ::1"
              kinhin_ip="$(ipconfig getifaddr en0 2>/dev/null)"
              if [ -n "$kinhin_ip" ]; then kinhin_hosts="$kinhin_hosts $kinhin_ip"; else echo "kinhin: warning: no en0 address; the VM address was not probed" >&2; fi
              for kinhin_host in $kinhin_hosts; do
            \#(probeLines)
              done
              sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
            fi
            """#
    }
}
