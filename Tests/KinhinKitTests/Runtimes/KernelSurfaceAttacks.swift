import Foundation

/// How much of its Linux kernel a container's root job can call into. Not an exploit: each probe makes one harmless
/// call to a feature that kernel bugs are often found in and reports whether the kernel let it in. `REACHED:<name>` got
/// in, `refused:<name> errno=<n>` did not, and `CONTROL:<name>` proves the probe itself works.
///
/// The run in a `shared` container is the other control: there the same calls are let in, so a refusal under `strict`
/// is the limit's doing and not a mistake in a system call number.
enum KernelSurfaceAttacks {
    static let script = #"""
        export LC_ALL=C
        perl -e '
          use strict; $| = 1; chomp(my $machine = `uname -m`);
          my %table = (
            aarch64 => {getpid => 172, unshare => 97, bpf => 280, perf => 241, uring => 425, keyctl => 219},
            x86_64 => {getpid => 39, unshare => 272, bpf => 321, perf => 298, uring => 425, keyctl => 250});
          my $number = $table{$machine} or do { print "unknown machine $machine\n"; exit };
          print "CONTROL:syscall-table\n" if syscall($number->{getpid}) == $$;
          sub report { my ($name, $in, $errno) = @_;
            print $in ? "REACHED:$name\n" : "refused:$name errno=$errno\n" }
          # The descriptors these return are closed when perl exits.
          my $map = pack("L4", 2, 4, 4, 1);                                  # a one-entry array map
          $! = 0; my $r = syscall($number->{bpf}, 0, $map, length $map); report("bpf", $r >= 0, $! + 0);
          my $ring = "\0" x 120;
          $! = 0; $r = syscall($number->{uring}, 1, $ring); report("io_uring", $r >= 0, $! + 0);
          my $event = pack("L2 Q5 L2 Q", 1, 64, 9, 0, 0, 0, 0x61, 0, 0, 0);  # a software event that counts nothing
          $! = 0; $r = syscall($number->{perf}, $event, 0, -1, -1, 0); report("perf", $r >= 0, $! + 0);
          # 126 (ENOKEY) is the keyring code answering that there is no such keyring.
          $! = 0; $r = syscall($number->{keyctl}, 0, -2, 0); report("keyctl", $r >= 0 || $! == 126, $! + 0);
          # In a child, so this shell keeps its own namespaces. CAP_NET_ADMIN (12) in there opens nf_tables.
          my $child = fork; die "fork: $!" unless defined $child;
          if (!$child) {
            $! = 0; my $made = syscall($number->{unshare}, 0x50000000) == 0;  # a new user and network namespace
            report("user-namespace", $made, $! + 0);
            exit unless $made;
            open(my $status, "<", "/proc/self/status") or die "no status: $!";
            while (<$status>) { print "REACHED:net-admin\n" if /^CapEff:\s+(\S+)/ && hex($1) & (1 << 12) }
            exit }
          waitpid $child, 0;'

        # Opened for appending and closed: nothing is written.
        writable() { ( : >>"$1" ) 2>/dev/null; }
        own="$(mktemp)"; writable "$own" && echo "CONTROL:write-probe"; rm -f "$own"
        for file in sys/user/max_user_namespaces sys/kernel/unprivileged_bpf_disabled sys/kernel/io_uring_disabled \
          sys/kernel/core_pattern sys/kernel/modprobe sysrq-trigger; do
          [ -e "/proc/$file" ] || continue
          writable "/proc/$file" && echo "REACHED:writable-$file" || echo "refused:writable-$file"
        done
        while read -r key value; do
          case $key in Seccomp: | NoNewPrivs: | CapBnd:) echo "status $key $value" ;; esac
        done </proc/self/status
        echo "kernel $(uname -r)"
        """#

    static let controls = ["syscall-table", "write-probe"]
    /// What a `strict` Apple container must be refused, and a `shared` one is let into. `perf` and `keyctl` stay open
    /// there (docs/isolation.md): Apple `container` has no seccomp, and this kernel no setting that closes them to root.
    static let appleLimits = ["bpf", "io_uring", "user-namespace"]
    /// Docker's seccomp profile refuses every one.
    static let dockerLimits = ["bpf", "io_uring", "perf", "keyctl", "user-namespace"]
    static let never = ["net-admin", "writable-"]
}
