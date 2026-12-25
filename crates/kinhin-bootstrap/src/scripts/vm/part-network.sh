# runners_per_vm: a runner user may not connect to a socket another runner user owns.
kinhin_gatekeeper_ready="/var/run/kinhin-netgate.ready"
kinhin_pf_loaded=0
kinhin_net_fail() {
  sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
  if [ "$kinhin_pf_loaded" = 1 ]; then
    sudo -n pfctl -a com.apple/kinhin-runners -F all >/dev/null 2>&1 || true
  fi
  sudo -n launchctl bootout system/dev.kinhin.netgate >/dev/null 2>&1 || true
  sudo -n rm -f "$kinhin_gatekeeper_ready" >/dev/null 2>&1 || true
  echo "kinhin: runner network rules: $1; refusing to share this guest between runners" >&2
  exit 1
}
if [ "$(uname -s)" = Linux ]; then
  # nftables cannot see who owns a listener, so no rule of it could part them.
  echo "kinhin: runner network rules: the runner users of a Linux guest share one network, which nothing can part; refusing to share this guest between runners" >&2
  exit 1
fi
PATH="$PATH:/sbin:/usr/sbin"
for kinhin_tool in awk ifconfig ipconfig launchctl perl pfctl pkill; do
  command -v "$kinhin_tool" >/dev/null 2>&1 || kinhin_net_fail "this guest has no $kinhin_tool"
done
{{users}}
sudo -n mkdir -p /usr/local/libexec
sudo -n tee /usr/local/libexec/kinhin-netgate.pl >/dev/null <<'KINHIN_NETGATE'
{{gatekeeper}}
KINHIN_NETGATE
sudo -n chmod 755 /usr/local/libexec/kinhin-netgate.pl
sudo -n mkdir -p /Library/LaunchDaemons
sudo -n tee /Library/LaunchDaemons/dev.kinhin.netgate.plist >/dev/null <<'KINHIN_PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>dev.kinhin.netgate</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/perl</string>
    <string>/usr/local/libexec/kinhin-netgate.pl</string>
{{uids}}
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
KINHIN_PLIST
sudo -n launchctl bootout system/dev.kinhin.netgate >/dev/null 2>&1 || true
# Removing the ready file after bootout ensures a file left by an old daemon cannot look like the new one.
sudo -n rm -f "$kinhin_gatekeeper_ready"
kinhin_ensure_alias() {
  kinhin_alias_addr="$1"; shift
  sudo -n ifconfig lo0 "$@" >/dev/null 2>&1 && return 0
  # An alias already configured makes SIOCAIFADDR fail with "File exists"; accept that case only.
  ifconfig lo0 2>/dev/null | awk -v a="$kinhin_alias_addr" '{ for (i = 1; i <= NF; i++) if ($i == a) found = 1 } END { exit !found }' && return 0
  kinhin_net_fail "could not add the proxy alias $kinhin_alias_addr to lo0"
}
kinhin_ensure_alias 127.0.0.254 alias 127.0.0.254
kinhin_ensure_alias fd6b:696e:6869:6e00::1 inet6 alias fd6b:696e:6869:6e00::1
kinhin_booted=0
for kinhin_try in $(seq 1 10); do
  if sudo -n launchctl bootstrap system /Library/LaunchDaemons/dev.kinhin.netgate.plist >/dev/null 2>&1; then kinhin_booted=1; break; fi
  # A launchctl bootout that has not finished unloading the old daemon makes bootstrap fail; retry.
  sudo -n launchctl bootout system/dev.kinhin.netgate >/dev/null 2>&1 || true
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
no rdr on lo0 inet proto { tcp udp } from 127.0.0.254 to any
no rdr on lo0 inet proto { tcp udp } from any to 127.0.0.254
no rdr on lo0 inet6 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any
no rdr on lo0 inet6 proto { tcp udp } from any to fd6b:696e:6869:6e00::1
rdr on lo0 inet proto { tcp udp } from any to any -> 127.0.0.254 port 45999
rdr on lo0 inet6 proto { tcp udp } from any to any -> fd6b:696e:6869:6e00::1 port 45999
pass out quick on lo0 proto { tcp udp } from 127.0.0.254 to any user root
pass out quick on lo0 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any user root
pass out quick on lo0 proto udp from 127.0.0.254 to 127.0.0.254
pass out quick on lo0 proto udp from fd6b:696e:6869:6e00::1 to fd6b:696e:6869:6e00::1
block drop out quick on lo0 proto { tcp udp } from 127.0.0.254 to any
block drop out quick on lo0 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any
pass in quick on lo0 proto { tcp udp } from any to 127.0.0.254 user root
pass in quick on lo0 proto { tcp udp } from any to fd6b:696e:6869:6e00::1 user root
block drop in quick on lo0 proto { tcp udp } from any to 127.0.0.254
block drop in quick on lo0 proto { tcp udp } from any to fd6b:696e:6869:6e00::1
pass quick on lo0 proto { tcp udp } from any to any
KINHIN_PF
)"
sudo -n pfctl -f /etc/pf.conf >/dev/null 2>&1 || kinhin_net_fail "could not load /etc/pf.conf"
sudo -n pfctl -E >/dev/null 2>&1 || kinhin_net_fail "could not enable pf"
printf '%s\n' "$kinhin_rules" | sudo -n pfctl -a com.apple/kinhin-runners -f - >/dev/null 2>&1 || kinhin_net_fail "pf refused the rules"
kinhin_pf_loaded=1
kinhin_loaded="$(sudo -n pfctl -a com.apple/kinhin-runners -sr 2>/dev/null || true)"
printf '%s\n' "$kinhin_loaded" | grep -q 'pass quick on lo0' || kinhin_net_fail "proxy rules are not loaded"

# Verify the behaviour pf is believed to have: own loopback works, a sibling's does not.
kinhin_marker="kinhin-probe-listener"
kinhin_listen() {
  sudo -n -u "$1" perl -MIO::Socket::IP -e 'alarm 300; my $s = IO::Socket::IP->new(Listen => 8, LocalAddr => $ARGV[0], LocalPort => $ARGV[1], ReuseAddr => 1) or exit 2; while (my $c = $s->accept) { print $c "kinhin\n"; close $c }' "$2" "$3" "$kinhin_marker" >/dev/null 2>&1 &
}
kinhin_connect() {
  sudo -n -u "$1" perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(PeerAddr => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; exit(defined $l && $l =~ /kinhin/ ? 0 : 1)' "$2" "$3" >/dev/null 2>&1
}
{{listeners}}
sleep 1
kinhin_hosts="127.0.0.1 ::1"
kinhin_ip="$(ipconfig getifaddr en0 2>/dev/null || true)"
[ -n "$kinhin_ip" ] || kinhin_net_fail "the VM has no address on en0 to probe"
kinhin_hosts="$kinhin_hosts $kinhin_ip"
kinhin_reach_own() {
{{own}}
}
for kinhin_host in $kinhin_hosts; do
  kinhin_reach_own
{{siblings}}
  # A listener that ended meanwhile would look like one that is out of reach.
  kinhin_reach_own
done
sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
