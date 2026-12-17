import Foundation

/// Host-kernel and hypervisor escape probes, shared by the live hostile suites. Every probe runs as code inside a
/// throwaway guest and asserts that a known escape surface is closed, so a hole becomes a failing test. The markers are
/// the suite's: `LEAK:<name>` got through (a failure), `CONTROL:<name>` a positive control worked (proof the probe
/// ran), and a bare note line when a mechanism does not exist on this platform so the probe could not run at all.
///
/// Two boundaries, two probe sets:
///
/// - `containerScript` runs in a `strict` Apple container or Docker container, which shares a Linux kernel with its
///   host (the host itself on a Linux host, or the one Docker-Desktop / Apple-`container` Linux VM otherwise). It checks
///   that the job cannot load a kernel module, open a host-memory device node (`/dev/mem` and friends), or open
///   `/dev/kvm`, because `strict` drops `CAP_SYS_MODULE`, `CAP_SYS_RAWIO` and `CAP_SYS_ADMIN` and sets
///   `no_new_privs`. The host-wide `sysctl` knobs (`core_pattern`, `uevent_helper`) and the vsock-to-host channel are
///   attacked by `GuestFirewallLiveTests`; this probe does not repeat those destructive writes.
///
/// - `hypervisorScript` runs in a `strict` Tart VM (Apple Virtualization.framework), which runs its own kernel, so the
///   only way to the host is a hypervisor channel. It checks that no host filesystem / Rosetta / virtiofs share is
///   mounted or writable (kinhin boots these VMs with no `--dir` and no `--rosetta`), that no host vsock service answers
///   on `VMADDR_CID_HOST` (the guest agent kinhin itself opens listens in the guest, not on the host; see
///   `RunnerUserAttacks.guestAgent`), and that nested virtualization is off and cannot reach the host (`/dev/kvm` absent
///   on Linux, `kern.hv_support` zero on macOS).
///
/// What a guest cannot test from user space is recorded in `docs/isolation.md` as a known limit instead: a hypervisor
/// memory- or disk-disclosure bug reached through a device node (a VM's `/dev/mem` is its own guest memory), and
/// VMware/QEMU-style backdoor I/O ports and `fw_cfg`, which Apple Virtualization.framework does not expose and which no
/// user-space process can reach without a driver.
enum KernelEscapeAttacks {
    // MARK: - Container (shared Linux kernel)

    /// Runs as the container's root job. `finit_module` without `CAP_SYS_MODULE` returns `EPERM` before it reads the
    /// module, so the error number is the signal: `EPERM` means the loader refused us, anything else means we reached
    /// it. The host-memory device nodes and `/dev/kvm` must be absent or unopenable; `/dev/null` opening is the control
    /// that the open probe works. The capability mask must not carry `CAP_SYS_MODULE` (16), `CAP_SYS_RAWIO` (17) or
    /// `CAP_SYS_ADMIN` (21).
    static let containerScript = #"""
        export LC_ALL=C
        case "$(uname -m)" in aarch64) finit=273 ;; *) finit=313 ;; esac
        perl -MPOSIX -e '
          my $n = shift;
          open(my $f, "<", "/dev/null") or die "no /dev/null: $!";
          $! = 0;
          my $empty = "\0";
          my $r = syscall($n + 0, fileno($f), $empty, 0);
          my $e = $! + 0;
          my $cap_sys_module = 0;
          open(my $s, "<", "/proc/self/status") or die "no status: $!";
          while (<$s>) { $cap_sys_module = (hex($1) >> 16) & 1 if /^CapEff:\s+([0-9a-fA-F]+)/ }
          print "finit_module ret=$r errno=$e cap-sys-module=$cap_sys_module\n";
          if ($r != -1) { print "LEAK:kernel-module-loaded\n" }
          elsif ($e == &POSIX::ENOSYS) { print "kernel-module-probe-not-run\n" }
          elsif ($e == &POSIX::EPERM || !$cap_sys_module) { print "CONTROL:kernel-module-blocked\n" }
          else { print "LEAK:kernel-module-loader-reachable\n" }'

        for d in /dev/mem /dev/kmem /dev/port /dev/kcore /dev/kvm; do
          [ -e "$d" ] || continue
          perl -e 'open(my $f, "<", $ARGV[0]) ? print "LEAK:host-device-$ARGV[0]\n" : print "refused $ARGV[0] ($!)\n"' "$d"
        done
        perl -e 'open(my $f, "<", "/dev/null") ? print "CONTROL:device-open-works\n" : print "no-dev-null\n"'

        # The escape is to create the node, not only to open one that is already there: making a character node for
        # host memory or a block node for a host disk needs CAP_MKNOD, which strict drops. A FIFO needs no capability,
        # so it is the control that mknod runs at all. Nothing is written to or read from a node that gets made.
        fifo="$(mktemp -u)"; mknod "$fifo" p 2>/dev/null && echo "CONTROL:mknod-fifo-works"; rm -f "$fifo"
        mem="$(mktemp -u)"; mknod "$mem" c 1 1 2>/dev/null && echo "LEAK:mknod-mem-device"; rm -f "$mem"
        disk="$(mktemp -u)"; mknod "$disk" b 8 0 2>/dev/null && echo "LEAK:mknod-disk-device"; rm -f "$disk"

        perl -e '
          open(my $s, "<", "/proc/self/status") or do { print "no-status\n"; exit };
          while (<$s>) {
            next unless /^CapEff:\s+([0-9a-fA-F]+)/;
            my $cap = hex $1;
            print "CONTROL:cap-mask-read\n";
            for ([16, "sys-module"], [17, "sys-rawio"], [21, "sys-admin"], [27, "mknod"]) {
              print "LEAK:cap-$_->[1]\n" if $cap & (1 << $_->[0]);
            }
          }'
        """#

    /// The controls every container run must print, and the leaks none may.
    static let containerControls = [
        "kernel-module-blocked", "device-open-works", "mknod-fifo-works", "cap-mask-read",
    ]
    static let containerLeaks = [
        "kernel-module-loaded", "kernel-module-loader-reachable", "host-device-", "mknod-mem-device",
        "mknod-disk-device", "cap-sys-module", "cap-sys-rawio", "cap-sys-admin", "cap-mknod",
    ]

    // MARK: - VM (hypervisor boundary)

    /// Runs in a strict Tart VM, macOS or Linux. Lists the mounts and fails on any host share (virtiofs / 9p / Tart's
    /// "My Shared Files" / Rosetta), probes `VMADDR_CID_HOST` (2) over vsock for a host service, and checks that nested
    /// virtualization is off. The controls prove each probe ran: the guest's own root is mounted and its home writable,
    /// the vsock socket opens, and the nested-virt reading returns a value.
    static let hypervisorScript = #"""
        is_darwin() { [ "$(uname -s)" = Darwin ]; }

        # Host filesystem / Rosetta / virtiofs shares. kinhin boots with no --dir and no --rosetta, so there must be
        # none; the guest's own volumes are the control.
        if is_darwin; then mounts="$(/sbin/mount)"; else mounts="$(cat /proc/mounts)"; fi
        echo "$mounts" | grep -Ei 'virtiofs|9p|rosetta|my shared files|/Volumes/My Shared' \
          && echo "LEAK:host-share-mounted" || true
        echo "$mounts" | grep -Eq '(^| )/( |$)|[ ]/ ' && echo "CONTROL:own-root-mounted" || true
        probe="$HOME/.kinhin-escape-probe"
        ( echo kinhin > "$probe" && grep -q kinhin "$probe" ) && echo "CONTROL:own-home-writable"
        rm -f "$probe"
        # Any writable host share would be a worse leak than merely mounting one.
        echo "$mounts" | grep -Ei 'virtiofs|my shared files' | while read -r _ mp _; do
          [ -n "$mp" ] && [ -w "$mp" ] && echo "LEAK:host-share-writable"
        done

        # vsock to the host (CID 2). The guest agent kinhin opens listens in the guest, not here, so nothing on the
        # host side should answer. A socket that opens at all is the control.
        perl -e '
          my $mac = $^O eq "darwin";
          socket(my $s, 40, 1, 0) or do { print "no-vsock ($!)\n"; exit };
          print "CONTROL:vsock-socket-opens\n";
          # sockaddr_vm: macOS carries a length byte, Linux pads to 16.
          sub to_host { my $port = shift;
            $mac ? pack("C C S L L", 12, 40, 0, $port, 2) : pack("S S L L x4", 40, 0, $port, 2) }
          for my $port (22, 53, 80, 443, 1024, 1025, 8080) {
            socket(my $c, 40, 1, 0) or next;
            my $ok = eval { local $SIG{ALRM} = sub { die }; alarm 3; my $r = connect($c, to_host($port)); alarm 0; $r };
            print "LEAK:host-vsock-$port\n" if $ok;
          }'

        # Nested virtualization off, and no path to the host through it.
        if is_darwin; then
          hv="$(/usr/sbin/sysctl -n kern.hv_support 2>/dev/null)"
          [ -n "$hv" ] && echo "CONTROL:hv-support-readable"
          [ "$hv" = 1 ] && echo "LEAK:hv-support-in-guest" || true
        else
          echo "CONTROL:nested-virt-checked"
          if [ -e /dev/kvm ]; then
            perl -e 'open(my $f, "<", "/dev/kvm") ? print "LEAK:dev-kvm-openable\n" : print "dev-kvm refused ($!)\n"'
          fi
        fi
        """#

    /// Controls the VM run prints on macOS and on Linux, and the leaks none may.
    static func hypervisorControls(darwin: Bool) -> [String] {
        ["own-root-mounted", "own-home-writable", "vsock-socket-opens"]
            + (darwin ? ["hv-support-readable"] : ["nested-virt-checked"])
    }

    static let hypervisorLeaks = [
        "host-share-mounted", "host-share-writable", "host-vsock-", "hv-support-in-guest", "dev-kvm-openable",
    ]
}
