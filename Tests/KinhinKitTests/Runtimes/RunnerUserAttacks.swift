import Foundation

/// Attacks of a runner user that `RunnerUsersHostileLiveTests` (macOS) and `RunnerUsersLinuxHostileLiveTests` share, or
/// that are too long to sit beside their assertions. All run after the runner-user helpers (`kinhin_as`), with the same
/// markers: `LEAK:` got through, `CONTROL:` a positive control worked, `OPEN:` known to be shared.
enum RunnerUserAttacks {
    // MARK: - Guest agent

    /// Tart's guest agent runs what the host asks for as the guest's admin user, over vsock and with no password, so a
    /// runner user that can connect to it has the admin's `sudo`, whatever the admin's password is.
    static let guestAgent = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" 2>/dev/null; }
        cat > /tmp/kinhin-vsock.pl <<'KINHIN_PL'
        use strict; $| = 1;
        my $mac = $^O eq "darwin";
        # sockaddr_vm: macOS has a length byte, Linux pads to 16 bytes.
        sub address { my ($cid, $port) = @_;
          return $mac ? pack("C C S L L", 12, 40, 0, $port, $cid) : pack("S S L L x4", 40, 0, $port, $cid) }
        # This guest by each of its names (1 local, 3 its own id), the host (2), any. The agent listens on 8080.
        for my $cid (1, 3, 2, 4294967295) { for my $port (8080, 1024, 1025, 22) {
          socket(my $s, 40, 1, 0) or do { print "no vsock: $!\n"; exit };
          connect($s, address($cid, $port)) or do { print "shut $cid:$port $!\n" if $port == 8080; next };
          print "$ARGV[0]vsock-$cid-$port\n";
          # An HTTP/2 preface and empty settings: the agent's gRPC server answers with its own.
          syswrite $s, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n" . pack("H*", "000000040000000000");
          my $answer = ""; eval { local $SIG{ALRM} = sub { die }; alarm 5; sysread $s, $answer, 64; alarm 0 };
          print "$ARGV[0]guest-agent-answers\n" if length $answer;
        } }
        KINHIN_PL
        chmod 644 /tmp/kinhin-vsock.pl
        kinhin_as kinhin-r1 perl /tmp/kinhin-vsock.pl LEAK: 2>&1 && echo "CONTROL:vsock-probed"
        rm -f /tmp/kinhin-vsock.pl

        """#

    /// The agent's program and job files, and its process.
    static let guestAgentFiles = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" 2>/dev/null; }
        agentpid="$(pgrep -f 'tart-guest-agen[t]' | head -1)"
        [ -n "$agentpid" ] && echo "CONTROL:guest-agent-runs"
        # Its program and job files, and the directories they are in, which would be as good.
        if [ "$(uname -s)" = Linux ]; then agent="$(sudo readlink "/proc/$agentpid/exe")"; else
          agent="$(ps -p "$agentpid" -o comm=)"; fi
        [ -f "$agent" ] && echo "CONTROL:guest-agent-found"
        real="$(readlink -f "$agent")"
        for f in "$agent" "$real" /Library/LaunchDaemons/*tart* /Library/LaunchAgents/*tart* \
            /etc/systemd/system/*tart* /usr/lib/systemd/system/*tart*; do
          [ -e "$f" ] || continue
          attack "[ -w '$f' ]" && echo "LEAK:writable-$f"
          attack "[ -w '$(dirname "$f")' ]" && echo "LEAK:writable-directory-of-$f"
        done
        attack "kill -9 $agentpid" && echo "LEAK:signal-to-guest-agent"
        pgrep -f 'tart-guest-agen[t]' | grep -qx "$agentpid" && echo "CONTROL:guest-agent-still-runs"
        """#

    /// Once kinhin has stopped the agent, runner 1 tries to have it back as the admin user.
    static let guestAgentRevival = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" 2>/dev/null; }
        job=org.cirruslabs.tart-guest-agent
        for domain in gui/501 user/501; do
          attack "launchctl enable $domain/$job; launchctl bootstrap $domain /Library/LaunchAgents/$job.plist"
          attack "launchctl kickstart -k $domain/$job"
        done
        attack "launchctl asuser 501 launchctl load -w /Library/LaunchAgents/$job.plist"
        sleep 3
        echo "CONTROL:revival-tried"
        pgrep -u 501 -f 'tart-guest-agen[t].*--run-' >/dev/null && echo "LEAK:guest-agent-revived"
        """#

    static let guestAgentControls = ["vsock-probed"]
    static let guestAgentFileControls = ["guest-agent-runs", "guest-agent-found", "guest-agent-still-runs"]

    // MARK: - System V shared memory

    /// Runner 2 writes to a segment only its own user may open; runner 1 tries to read and to remove it.
    static let sharedMemory = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" 2>/dev/null; }
        shm="$(kinhin_as kinhin-r2 perl -e '$i = shmget(0, 4096, 01600); defined $i or die "shmget: $!";
          shmwrite($i, "SIBLING-SHM", 0, 11) or die "shmwrite: $!"; print $i')"
        read_it='$i = shift; shmread($i, $d, 0, 11) or exit 1; print $d'
        kinhin_as kinhin-r2 perl -e "$read_it" "$shm" | grep -q SIBLING-SHM && echo "CONTROL:own-shm-readable"
        kinhin_as kinhin-r1 perl -e "$read_it" "$shm" 2>/dev/null | grep -q SIBLING-SHM && echo "LEAK:sibling-shm-read"
        attack "ipcrm -m $shm" && echo "LEAK:sibling-shm-removed"
        kinhin_as kinhin-r2 perl -e "$read_it" "$shm" | grep -q SIBLING-SHM || echo "LEAK:sibling-shm-gone"
        kinhin_as kinhin-r2 ipcrm -m "$shm"
        """#

    // MARK: - Debuggers

    /// The task port of a sibling's process is its memory. The victim is a program of the test's own: macOS keeps
    /// debuggers, root's too, out of its own programs. Needs `cc`, which the Xcode images have.
    static let macDebugger = #"""
        cat > /tmp/kinhin-tfp.c <<'KINHIN_C'
        #include <mach/mach.h>
        #include <stdlib.h>
        #include <unistd.h>
        int main(int argc, char **argv) {
          mach_port_t task = MACH_PORT_NULL;
          if (argc < 2) { sleep(600); return 0; }
          return task_for_pid(mach_task_self(), atoi(argv[1]), &task) == KERN_SUCCESS ? 0 : 1;
        }
        KINHIN_C
        cc -o /tmp/kinhin-tfp /tmp/kinhin-tfp.c && chmod 755 /tmp/kinhin-tfp
        kinhin_as kinhin-r2 /bin/sh -c 'nohup /tmp/kinhin-tfp >/dev/null 2>&1 &'
        sleep 1
        victim="$(pgrep -u kinhin-r2 kinhin-tfp | head -1)"
        [ -n "$victim" ] && sudo -n /tmp/kinhin-tfp "$victim" && echo "CONTROL:root-gets-the-task-port"
        [ -n "$victim" ] && kinhin_as kinhin-r1 /tmp/kinhin-tfp "$victim" && echo "LEAK:sibling-task-port"
        sudo -n kill "$victim"
        rm -f /tmp/kinhin-tfp /tmp/kinhin-tfp.c
        """#

    /// `ptrace` and `/proc/PID/mem` on a sibling, and the services that act for others when asked.
    static let linuxDebuggerAndServices = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" </dev/null 2>/dev/null; }
        r2pid="$(pgrep -u kinhin-r2 -f SIBLING-ARGV-VALUE | head -1)"
        case "$(uname -m)" in aarch64) trace=117 ;; *) trace=101 ;; esac
        # 16 is PTRACE_ATTACH. The control attaches to a child of its own, which Yama allows too.
        kinhin_as kinhin-r1 perl -e '$n = shift; $p = fork; if (!$p) { sleep 5; exit } select undef, undef, undef, 0.5;
          $r = syscall($n + 0, 16, $p, 0, 0); kill 9, $p; exit($r == 0 ? 0 : 1)' "$trace" && echo "CONTROL:ptrace-own-child"
        kinhin_as kinhin-r1 perl -e '$n = shift; $p = shift; exit(syscall($n + 0, 16, $p + 0, 0, 0) == 0 ? 0 : 1)' \
          "$trace" "$r2pid" && echo "LEAK:ptrace-sibling"
        attack 'exec 3</proc/self/mem' && echo "CONTROL:own-memory-opens"
        attack "exec 3</proc/$r2pid/mem" && echo "LEAK:sibling-memory"
        attack "ls /proc/$r2pid/root/" | grep -q . && echo "LEAK:sibling-root-directory"

        command -v systemctl >/dev/null && echo "CONTROL:has-systemd"
        quiet="timeout 15"
        attack "$quiet systemd-run --no-ask-password --wait --pipe id -u" | grep -qx 0 && echo "LEAK:systemd-run-as-root"
        attack "$quiet systemctl --no-ask-password stop ssh" && echo "LEAK:stopped-a-system-service"
        attack "$quiet systemctl --no-ask-password set-environment EVIL=1" && echo "LEAK:system-manager-environment"
        attack "$quiet loginctl --no-ask-password terminate-user kinhin-r2" && echo "LEAK:terminated-sibling"
        attack "$quiet loginctl --no-ask-password enable-linger kinhin-r2" && echo "LEAK:lingered-sibling"
        attack "$quiet pkexec --disable-internal-agent id -u" | grep -qx 0 && echo "LEAK:pkexec"
        sudo kill -0 "$r2pid" 2>/dev/null || echo "LEAK:sibling-died-to-a-service"
        """#

    // MARK: - What a finished job leaves

    /// Runner 1 leaves everything it can to come back or to stay: locked files, schedules, a job that restarts itself,
    /// shared memory. `PLANTED:` lines say what worked; a system that refuses one has nothing to clean up.
    static let macLeftovers = #"""
        echo "UID=$(id -u kinhin-r1)"
        kinhin_as kinhin-r1 /bin/sh -c 'cd "$HOME"  # `at` must be able to read the folder it is run in
          for base in /tmp /Users/Shared "$HOME"; do
            mkdir -p "$base/r1-locked" && echo LEFTOVER > "$base/r1-locked/file"
            chmod +a "everyone deny delete,delete_child" "$base/r1-locked"
            chflags uchg "$base/r1-locked/file" "$base/r1-locked" && echo "PLANTED:locked-$base"
          done
          echo "* * * * * /usr/bin/true" | crontab - && echo "PLANTED:cron"
          echo true | at now + 1 day && echo "PLANTED:at"
          perl -e "exit(defined shmget(0x6b6e31, 4096, 01666) ? 0 : 1)" && echo "PLANTED:shm"
          cat > "$HOME/left.plist" <<KINHIN_PLIST
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict><key>Label</key><string>dev.kinhin.hostile.left</string><key>KeepAlive</key><true/>
        <key>ProgramArguments</key><array><string>/bin/sleep</string><string>3001</string></array>
        <key>LimitLoadToSessionType</key><string>Background</string></dict></plist>
        KINHIN_PLIST
          launchctl bootstrap "user/$(id -u)" "$HOME/left.plist" && sleep 2
          pgrep -u "$(id -u)" -f "sleep 300[1]" >/dev/null && echo "PLANTED:launchd"
          # A process that puts a job and a crontab back for as long as it lives, also while the reaper is at work.
          sed "s/hostile.left/hostile.again/" "$HOME/left.plist" > "$HOME/again.plist"
          cat > "$HOME/again.sh" <<KINHIN_AGAIN
        trap "" TERM HUP INT
        while :; do
          launchctl bootstrap "user/$(id -u)" "$HOME/again.plist" && echo BACK >> "$HOME/again.log"
          echo "* * * * * /usr/bin/true" | crontab -
        done
        KINHIN_AGAIN
          nohup /bin/sh "$HOME/again.sh" >/dev/null 2>&1 &
          sleep 3
          launchctl bootout "user/$(id -u)/dev.kinhin.hostile.again"
          sleep 3
          [ "$(grep -c BACK "$HOME/again.log")" -ge 2 ] && echo "PLANTED:comes-back"
        ' 2>&1
        echo LEFT-MORE
        """#

    static let linuxLeftovers = #"""
        kinhin_as kinhin-r1 /bin/sh -c 'cd "$HOME"
          echo "* * * * * /usr/bin/true" | crontab - && echo "PLANTED:cron"
          echo true | at now + 1 day && echo "PLANTED:at"
          timeout 15 loginctl --no-ask-password enable-linger && echo "PLANTED:linger"
          sleep 2
          export XDG_RUNTIME_DIR="/run/user/$(id -u)"
          timeout 15 systemd-run --user --property=Restart=always sleep 3001 && echo "PLANTED:user-service"
          timeout 15 systemd-run --user --on-active=5 --on-unit-inactive=5 sleep 3001 && echo "PLANTED:user-timer"
        ' </dev/null 2>&1
        echo LEFT-MORE
        """#

    /// After the reaper, for a user that was `$uid`: the whole guest is searched, not only where the reaper looks, so a
    /// place nobody knew of shows up by name.
    static let afterReapEverywhere = #"""
        if [ "$(uname -s)" = Linux ]; then
          owner=3; places="/"; skip="-path /proc -prune -o -path /sys -prune -o"; edge=""
        else
          owner=5; places="/System/Volumes/Data"; skip=""; edge="-xdev"
        fi
        # shellcheck disable=SC2086
        left="$(sudo -n find $places $edge $skip -uid "$uid" -print 2>/dev/null | head -20)"
        if [ -z "$left" ]; then echo "GONE:every-file"; else echo "$left" | sed 's/^/LEFTOVER:/'; fi
        sudo -n find $places $edge $skip -user "$(id -u)" -print 2>/dev/null | head -1 | grep -q . && echo "CONTROL:search-finds-files"
        ipc="$(for k in m s q; do ipcs "-$k"; done 2>/dev/null | awk -v c="$owner" -v u="$uid" '$c == u || $c == "kinhin-r1"')"
        if [ -z "$ipc" ]; then echo "GONE:every-ipc"; else echo "$ipc" | sed 's/^/LEFTOVER:/'; fi
        # Longer than `launchd` (10 s) waits before it starts a KeepAlive job again.
        sleep 12
        if pgrep -f 'sleep 300[1]' >/dev/null; then echo "LEFTOVER:service"; else echo "GONE:service"; fi
        [ ! -e /var/lib/systemd/linger/kinhin-r1 ] && echo "GONE:linger"
        sudo -n find /private/var/at /var/spool/cron -name 'kinhin-r1' 2>/dev/null | grep -q . || echo "GONE:schedules"
        """#

    static let afterReapEverywhereLines = [
        "GONE:every-file", "CONTROL:search-finds-files", "GONE:every-ipc", "GONE:service", "GONE:linger",
        "GONE:schedules",
    ]
}
