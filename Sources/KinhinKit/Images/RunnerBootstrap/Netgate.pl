#!/usr/bin/perl
# kinhin-netgate: the root gatekeeper behind the pf rdr rules for several strict runners in one macOS guest.
#
# pf redirects every TCP and UDP connection on lo0 (IPv4 and IPv6), except traffic to or from the proxy's two
# loopback addresses, to this daemon. For each connection it asks pf for the original destination (DIOCNATLOOK),
# reads the sender and listener owners from the kernel's socket tables (net.inet.{tcp,udp}.pcblist_n), and drops
# the connection when a runner user tries to reach a socket another runner user owns. Own-user loopback, root and
# other non-runner users (the admin user, system daemons) are allowed.
#
# Usage: kinhin-netgate <runner-uid>...
use strict;
use warnings;
use Socket qw(
    AF_INET AF_INET6 SOCK_STREAM SOCK_DGRAM IPPROTO_TCP IPPROTO_UDP
    SOL_SOCKET SO_REUSEADDR SO_ERROR TCP_NODELAY IPV6_V6ONLY
    inet_pton inet_ntop pack_sockaddr_in unpack_sockaddr_in pack_sockaddr_in6 unpack_sockaddr_in6
    sockaddr_family
);
use Fcntl qw(F_GETFL F_SETFL O_NONBLOCK);
use IO::Select;
use Errno qw(EAGAIN EWOULDBLOCK EINPROGRESS EINTR);

my $PROXY_V4 = '127.0.0.254';
my $PROXY_V6 = 'fd6b:696e:6869:6e00::1';
my $PROXY_PORT = 45999;
my $READY_FILE = '/var/run/kinhin-netgate.ready';
my $PF_DEV = '/dev/pf';
my $DIOCNATLOOK = 0xc0544417;
my $SYS___sysctl = 202;
my $IPPROTO_IPV6 = 41;

my $MAX_TCP = 1024;
my $MAX_UDP = 1024;
my $BUFFER_LIMIT = 262144;
my $UDP_IDLE = 60;

my %runners;
for my $arg (@ARGV) {
    die "usage: kinhin-netgate <runner-uid>...\n" unless $arg =~ /^\d+$/;
    $runners{$arg + 0} = 1;
}
die "usage: kinhin-netgate <runner-uid>...\n" unless %runners;
die "kinhin-netgate: must run as root\n" unless $> == 0;

# xnu's sysctl table MIBs are resolved once at startup; OID_AUTO ids differ between macOS releases.
sub sysctl_mib {
    my ($name) = @_;
    my $oid = pack('L2', 0, 3);
    my $mib = "\0" x 256;
    my $len = pack('Q', 256);
    my $ret = syscall($SYS___sysctl, $oid, 2, $mib, $len, $name, length($name));
    return undef if $ret != 0;
    my $bytes = unpack('Q', $len);
    return undef if $bytes == 0 || $bytes > 256 || ($bytes % 4) != 0;
    return ($mib, $bytes / 4);
}

my %pcb_mib;
for my $name (qw(net.inet.tcp.pcblist_n net.inet.udp.pcblist_n)) {
    my ($mib, $count) = sysctl_mib($name);
    die "kinhin-netgate: cannot resolve $name\n" unless defined $mib;
    $pcb_mib{$name} = [$mib, $count];
}

sub sysctl_read {
    my ($name) = @_;
    my ($mib, $count) = @{$pcb_mib{$name}};
    my $len = pack('Q', 0);
    my $ret = syscall($SYS___sysctl, $mib, $count, 0, $len, 0, 0);
    return undef if $ret != 0;
    my $need = unpack('Q', $len);
    return undef if $need < 24 || $need > 8 * 1024 * 1024;
    for (1 .. 3) {
        my $buf = "\0" x $need;
        my $got = pack('Q', $need);
        $ret = syscall($SYS___sysctl, $mib, $count, $buf, $got, 0, 0);
        return substr($buf, 0, unpack('Q', $got)) if $ret == 0;
        # The table can grow between the size query and the read. Ask again.
        $len = pack('Q', 0);
        $ret = syscall($SYS___sysctl, $mib, $count, 0, $len, 0, 0);
        return undef if $ret != 0;
        $need = unpack('Q', $len);
        return undef if $need < 24 || $need > 8 * 1024 * 1024;
    }
    return undef;
}

# Normalize an inpcb address field to (family, address string). IPv4 is stored in the last 4 bytes of the 16-byte
# in_addr_4in6 field.
sub pcb_addr {
    my ($raw, $vflag) = @_;
    # A dual-stack (::) socket has both INP_IPV4 and INP_IPV6 in inp_vflag; prefer IPv6 unless the address is
    # IPv4-mapped.
    if ($vflag & 0x2) {
        my $prefix = substr($raw, 0, 12);
        if ($prefix eq "\0" x 10 . "\xff\xff") {
            return (AF_INET, inet_ntop(AF_INET, substr($raw, 12, 4)));
        }
        return (AF_INET6, inet_ntop(AF_INET6, $raw));
    }
    if ($vflag & 0x1) {
        return (AF_INET, inet_ntop(AF_INET, substr($raw, 12, 4)));
    }
    return (undef, undef);
}

# Read the kernel socket table and return the entries this gatekeeper needs. A malformed or missing table returns
# no entries: the callers then fail closed.
sub pcb_entries {
    my ($proto) = @_;
    my $name = $proto == IPPROTO_TCP ? 'net.inet.tcp.pcblist_n' : 'net.inet.udp.pcblist_n';
    my $buf = sysctl_read($name);
    return [] unless defined $buf && length($buf) >= 24;
    my $first = unpack('L', substr($buf, 0, 4));
    return [] unless $first == 24;
    my $off = 24;
    my @entries;
    my ($inp, $sock, $tcp);
    my $flush = sub {
        if (defined $inp && defined $sock
            && length($inp) >= 80 && length($sock) >= 68
            && ($proto == IPPROTO_UDP || (defined $tcp && length($tcp) >= 40))) {
            my $family = unpack('l', substr($sock, 40, 4));
            my $so_state = unpack('S', substr($sock, 26, 2));
            if ($family != 0 && !($so_state & 0x1)) {
                my $uid = unpack('L', substr($sock, 64, 4));
                my $fport = unpack('n', substr($inp, 16, 2));
                my $lport = unpack('n', substr($inp, 18, 2));
                my $vflag = ord(substr($inp, 44, 1));
                my ($lfam, $laddr) = pcb_addr(substr($inp, 64, 16), $vflag);
                my ($ffam, $faddr) = pcb_addr(substr($inp, 48, 16), $vflag);
                my $state = $proto == IPPROTO_TCP ? unpack('l', substr($tcp, 36, 4)) : undef;
                if (defined $lfam) {
                    push @entries, {
                        uid => $uid, lfam => $lfam, laddr => $laddr, lport => $lport,
                        ffam => $ffam, faddr => $faddr, fport => $fport, state => $state,
                    };
                }
            }
        }
        undef $inp; undef $sock; undef $tcp;
    };
    my $closed = 0;
    while ($off + 8 <= length($buf)) {
        my $len = unpack('L', substr($buf, $off, 4));
        if ($len <= 24) {
            $closed = ($len == 24 && $off + 24 <= length($buf)) ? 1 : 0;
            last;
        }
        last if $off + $len > length($buf);
        my $kind = unpack('L', substr($buf, $off + 4, 4));
        my $rec = substr($buf, $off, $len);
        if ($kind == 0x10) {
            $flush->();
            $inp = $rec;
        } elsif ($kind == 0x01) {
            $sock = $rec;
        } elsif ($kind == 0x20) {
            $tcp = $rec;
        }
        $off += ($len + 7) & ~7;
    }
    return [] unless $closed;
    $flush->();
    return \@entries;
}

sub wildcard_addr {
    my ($fam) = @_;
    return $fam == AF_INET ? '0.0.0.0' : '::';
}

# Addresses that a listener bound to `$laddr` in family `$lfam` accepts for destination `$dfam`/`$daddr`.
sub listener_addr_matches {
    my ($lfam, $laddr, $dfam, $daddr) = @_;
    if ($dfam == AF_INET) {
        if ($lfam == AF_INET) {
            return $laddr eq $daddr || $laddr eq '0.0.0.0';
        }
        # An IPv6 wildcard listener is dual-stack on macOS and accepts IPv4.
        return $laddr eq '::';
    }
    return $lfam == AF_INET6 && ($laddr eq $daddr || $laddr eq '::');
}

sub source_uid_tcp {
    my ($sfam, $saddr, $sport, $dfam, $daddr, $dport) = @_;
    my $entries = pcb_entries(IPPROTO_TCP);
    my %uids;
    for my $e (@$entries) {
        next unless defined $e->{state};
        next if $e->{state} == 0 || $e->{state} == 1 || $e->{state} == 10; # CLOSED, LISTEN, TIME_WAIT
        next unless $e->{lfam} == $sfam && $e->{laddr} eq $saddr && $e->{lport} == $sport;
        next unless $e->{ffam} == $dfam && $e->{faddr} eq $daddr && $e->{fport} == $dport;
        $uids{$e->{uid}} = 1;
    }
    my @uids = keys %uids;
    return @uids == 1 ? $uids[0] : undef;
}

sub source_uid_udp {
    my ($sfam, $saddr, $sport, $dfam, $daddr, $dport) = @_;
    my $entries = pcb_entries(IPPROTO_UDP);
    my %uids;
    for my $e (@$entries) {
        next unless $e->{lfam} == $sfam && $e->{lport} == $sport;
        next unless $e->{laddr} eq $saddr || $e->{laddr} eq wildcard_addr($sfam);
        my $unconnected = defined $e->{ffam} && $e->{ffam} == $sfam
            && (!defined $e->{faddr} || $e->{faddr} eq wildcard_addr($sfam)) && $e->{fport} == 0;
        my $connected = defined $e->{ffam} && defined $e->{faddr}
            && $e->{ffam} == $dfam && $e->{faddr} eq $daddr && $e->{fport} == $dport;
        next unless $unconnected || $connected;
        $uids{$e->{uid}} = 1;
    }
    my @uids = keys %uids;
    return @uids == 1 ? $uids[0] : undef;
}

sub listener_uids {
    my ($proto, $dfam, $daddr, $dport) = @_;
    my $entries = pcb_entries($proto);
    my %uids;
    for my $e (@$entries) {
        next unless $e->{lport} == $dport;
        next unless listener_addr_matches($e->{lfam}, $e->{laddr}, $dfam, $daddr);
        if ($proto == IPPROTO_TCP) {
            next unless defined $e->{state} && $e->{state} == 1; # TCPS_LISTEN
            next if $e->{fport} != 0;
        }
        $uids{$e->{uid}} = 1;
    }
    return [keys %uids];
}

# Whether a runner sender may reach a listener. Unknown source or unknown listener fails closed for runner listeners.
sub allowed {
    my ($src_uid, $listeners) = @_;
    return 0 unless @$listeners;
    return 1 if defined $src_uid && !$runners{$src_uid};
    for my $luid (@$listeners) {
        if ($runners{$luid}) {
            return 0 unless defined $src_uid && $luid == $src_uid;
        }
    }
    return 1;
}

# DIOCNATLOOK: turn the translated connection tuple (client -> proxy) back into the original destination.
sub natlook {
    my ($pf, $af, $proto, $saddr, $sport, $daddr, $dport) = @_;
    my $sa = inet_pton($af, $saddr);
    my $da = inet_pton($af, $daddr);
    return unless defined $sa && defined $da;
    $sa .= "\0" x (16 - length($sa));
    $da .= "\0" x (16 - length($da));
    # XNU keys UDP states with their extfilter variant (PF_EXTFILTER_APD = 1 for the stock rdr rule).
    my $variant = $proto == IPPROTO_UDP ? 1 : 0;
    my $nl = pack(
        'a16a16a16a16a4a4a4a4C4',
        $sa, $da, "\0" x 16, "\0" x 16,
        pack('n', $sport) . "\0\0",
        pack('n', $dport) . "\0\0",
        "\0" x 4, "\0" x 4,
        $af, $proto, $variant, 2 # PF_OUT
    );
    my $ret = ioctl($pf, $DIOCNATLOOK, $nl);
    return unless defined $ret && $ret ne '';
    my $rdfam = ord(substr($nl, 80, 1));
    my $rdport = unpack('n', substr($nl, 76, 2));
    return unless $rdfam == AF_INET || $rdfam == AF_INET6;
    return unless $rdport != 0;
    my $rdraw = substr($nl, 48, 16);
    my $rdaddr = $rdfam == AF_INET
        ? inet_ntop(AF_INET, substr($rdraw, 0, 4))
        : inet_ntop(AF_INET6, $rdraw);
    return unless defined $rdaddr;
    return ($rdfam, $rdaddr, $rdport);
}

sub parse_sockaddr {
    my ($sa) = @_;
    return undef unless defined $sa;
    my $len = length($sa);
    if ($len == 16 && sockaddr_family($sa) == AF_INET) {
        my ($port, $addr) = unpack_sockaddr_in($sa);
        return (AF_INET, inet_ntop(AF_INET, $addr), $port);
    }
    if ($len >= 28 && sockaddr_family($sa) == AF_INET6) {
        my ($port, $addr) = unpack_sockaddr_in6($sa);
        return (AF_INET6, inet_ntop(AF_INET6, $addr), $port);
    }
    return undef;
}

sub proxy_sockaddr {
    my ($fam, $port) = @_;
    return pack_sockaddr_in($port, inet_pton(AF_INET, $PROXY_V4)) if $fam == AF_INET;
    return pack_sockaddr_in6($port, inet_pton(AF_INET6, $PROXY_V6), 0, 0);
}

sub set_nonblock {
    my ($fh) = @_;
    my $flags = fcntl($fh, F_GETFL, 0);
    return 0 unless defined $flags;
    return fcntl($fh, F_SETFL, $flags | O_NONBLOCK) ? 1 : 0;
}

sub err_is_wouldblock {
    return $! == EAGAIN || $! == EWOULDBLOCK || $! == EINTR;
}

sub open_listener {
    my ($fam, $type, $proto, $addr, $port) = @_;
    my $sock;
    socket($sock, $fam, $type, $proto) or return undef;
    setsockopt($sock, SOL_SOCKET, SO_REUSEADDR, 1);
    if ($fam == AF_INET6) {
        setsockopt($sock, $IPPROTO_IPV6, IPV6_V6ONLY, 1);
    }
    my $sa = $fam == AF_INET
        ? pack_sockaddr_in($port, inet_pton(AF_INET, $addr))
        : pack_sockaddr_in6($port, inet_pton(AF_INET6, $addr), 0, 0);
    bind($sock, $sa) or return undef;
    if ($type == SOCK_STREAM) {
        listen($sock, 256) or return undef;
    }
    set_nonblock($sock) or return undef;
    return $sock;
}

open(my $pf, '<', $PF_DEV) or die "kinhin-netgate: cannot open $PF_DEV: $!\n";

my @listeners;
my %listener_kind;
for my $spec (
    [AF_INET, SOCK_STREAM, IPPROTO_TCP, $PROXY_V4],
    [AF_INET6, SOCK_STREAM, IPPROTO_TCP, $PROXY_V6],
    [AF_INET, SOCK_DGRAM, IPPROTO_UDP, $PROXY_V4],
    [AF_INET6, SOCK_DGRAM, IPPROTO_UDP, $PROXY_V6],
) {
    my ($fam, $type, $proto, $addr) = @$spec;
    my $s = open_listener($fam, $type, $proto, $addr, $PROXY_PORT);
    die "kinhin-netgate: cannot listen on $addr:$PROXY_PORT: $!\n" unless $s;
    push @listeners, $s;
    $listener_kind{fileno($s)} = $type == SOCK_STREAM ? 'tcp' : 'udp';
}

my $rsel = IO::Select->new();
my $wsel = IO::Select->new();
for my $s (@listeners) {
    $rsel->add($s);
}

my %conns;     # client fd -> connection state
my %udp_flows; # flow key -> UDP flow state
my %handle_owner; # fd -> [ 'conn', $conn ] or [ 'udp', $flow ]

sub sel_add {
    my ($sel, $fh) = @_;
    $sel->add($fh) unless $sel->exists($fh);
}

sub sel_remove {
    my ($sel, $fh) = @_;
    $sel->remove($fh) if defined $fh && $sel->exists($fh);
}

sub close_conn {
    my ($c) = @_;
    return if $c->{closed};
    $c->{closed} = 1;
    delete $conns{fileno($c->{client})} if defined $c->{client};
    delete $handle_owner{fileno($c->{client})} if defined $c->{client};
    delete $handle_owner{fileno($c->{up})} if defined $c->{up};
    sel_remove($rsel, $c->{client}) if defined $c->{client};
    sel_remove($wsel, $c->{client}) if defined $c->{client};
    sel_remove($rsel, $c->{up}) if defined $c->{up};
    sel_remove($wsel, $c->{up}) if defined $c->{up};
    close($c->{client}) if defined $c->{client};
    close($c->{up}) if defined $c->{up};
}

sub conn_refresh {
    my ($c) = @_;
    return if $c->{closed};
    my $want = {
        cr => !$c->{c_eof} && length($c->{cbuf}) < $BUFFER_LIMIT,
        ur => !$c->{connecting} && !$c->{u_eof} && length($c->{ubuf}) < $BUFFER_LIMIT,
        uw => $c->{connecting} || length($c->{cbuf}) > 0,
        cw => length($c->{ubuf}) > 0,
    };
    for my $pair ([ 'cr', $rsel, $c->{client} ], [ 'ur', $rsel, $c->{up} ],
                  [ 'cw', $wsel, $c->{client} ], [ 'uw', $wsel, $c->{up} ]) {
        my ($key, $sel, $fh) = @$pair;
        next unless defined $fh;
        if ($want->{$key}) { sel_add($sel, $fh); } else { sel_remove($sel, $fh); }
    }
}

sub finish_conn_if_done {
    my ($c) = @_;
    if ($c->{c_eof} && !length($c->{cbuf})) {
        shutdown($c->{up}, 1) if defined $c->{up} && !$c->{u_shut};
        $c->{u_shut} = 1;
    }
    if ($c->{u_eof} && !length($c->{ubuf})) {
        shutdown($c->{client}, 1) if defined $c->{client} && !$c->{c_shut};
        $c->{c_shut} = 1;
    }
    if ($c->{c_eof} && $c->{u_eof} && !length($c->{cbuf}) && !length($c->{ubuf})) {
        close_conn($c);
        return;
    }
    conn_refresh($c);
}

sub flush_client_to_upstream {
    my ($c) = @_;
    while (length($c->{cbuf})) {
        my $n = syswrite($c->{up}, $c->{cbuf});
        if (!defined $n) {
            return if err_is_wouldblock();
            close_conn($c);
            return;
        }
        last if $n <= 0;
        substr($c->{cbuf}, 0, $n, '');
    }
}

sub flush_upstream_to_client {
    my ($c) = @_;
    while (length($c->{ubuf})) {
        my $n = syswrite($c->{client}, $c->{ubuf});
        if (!defined $n) {
            return if err_is_wouldblock();
            close_conn($c);
            return;
        }
        last if $n <= 0;
        substr($c->{ubuf}, 0, $n, '');
    }
}

sub conn_start_upstream {
    my ($c) = @_;
    my $up;
    socket($up, $c->{dfam}, SOCK_STREAM, IPPROTO_TCP) or do { close_conn($c); return };
    if ($c->{dfam} == AF_INET6) {
        setsockopt($up, $IPPROTO_IPV6, IPV6_V6ONLY, 1);
    }
    setsockopt($up, IPPROTO_TCP, TCP_NODELAY, 1);
    bind($up, proxy_sockaddr($c->{dfam}, 0)) or do { close($up); close_conn($c); return };
    set_nonblock($up) or do { close($up); close_conn($c); return };
    my $dest = $c->{dfam} == AF_INET
        ? pack_sockaddr_in($c->{dport}, inet_pton(AF_INET, $c->{daddr}))
        : pack_sockaddr_in6($c->{dport}, inet_pton(AF_INET6, $c->{daddr}), 0, 0);
    my $ok = connect($up, $dest);
    my $connecting = 0;
    if (!$ok) {
        if ($! == EINPROGRESS) {
            $connecting = 1;
        } else {
            close($up);
            close_conn($c);
            return;
        }
    }
    $c->{up} = $up;
    $c->{connecting} = $connecting;
    $handle_owner{fileno($up)} = [ 'conn', $c ];
    conn_refresh($c);
}

sub accept_tcp {
    my ($listener) = @_;
    my $client;
    my $peer = accept($client, $listener);
    return unless defined $peer;
    set_nonblock($client) or do { close($client); return };
    my $local = getsockname($client);
    my ($sfam, $saddr, $sport) = parse_sockaddr($peer);
    my ($pfam, $paddr, $pport) = parse_sockaddr($local);
    if (!defined $sfam || !defined $pfam) {
        close($client);
        return;
    }
    my @orig = natlook($pf, $sfam, IPPROTO_TCP, $saddr, $sport, $paddr, $pport);
    if (!@orig) {
        close($client);
        return;
    }
    my ($rdfam, $rdaddr, $rdport) = @orig;
    my $src_uid = source_uid_tcp($sfam, $saddr, $sport, $rdfam, $rdaddr, $rdport);
    my $list = listener_uids(IPPROTO_TCP, $rdfam, $rdaddr, $rdport);
    if (!allowed($src_uid, $list)) {
        close($client);
        return;
    }
    if (keys(%conns) >= $MAX_TCP) {
        close($client);
        return;
    }
    setsockopt($client, IPPROTO_TCP, TCP_NODELAY, 1);
    my $c = {
        client => $client, up => undef, cbuf => '', ubuf => '',
        c_eof => 0, u_eof => 0, connecting => 0, closed => 0,
        dfam => $rdfam, daddr => $rdaddr, dport => $rdport,
    };
    $conns{fileno($client)} = $c;
    $handle_owner{fileno($client)} = [ 'conn', $c ];
    conn_start_upstream($c);
}

sub handle_conn_event {
    my ($c, $fh, $writable) = @_;
    return if $c->{closed};
    if (!$writable) {
        if (defined $c->{client} && fileno($fh) == fileno($c->{client})) {
            if (!$c->{c_eof}) {
                my $buf;
                my $n = sysread($c->{client}, $buf, 65536);
                if (!defined $n) {
                    if (err_is_wouldblock()) { conn_refresh($c); return; }
                    close_conn($c);
                    return;
                }
                if ($n == 0) {
                    $c->{c_eof} = 1;
                } else {
                    $c->{cbuf} .= $buf;
                    if (defined $c->{up} && !$c->{connecting}) {
                        flush_client_to_upstream($c);
                    }
                }
            }
        } elsif (defined $c->{up} && fileno($fh) == fileno($c->{up})) {
            if (!$c->{u_eof}) {
                my $buf;
                my $n = sysread($c->{up}, $buf, 65536);
                if (!defined $n) {
                    if (err_is_wouldblock()) { conn_refresh($c); return; }
                    close_conn($c);
                    return;
                }
                if ($n == 0) {
                    $c->{u_eof} = 1;
                } else {
                    $c->{ubuf} .= $buf;
                    flush_upstream_to_client($c);
                }
            }
        }
    }
    if (!$c->{closed} && $writable) {
        if ($c->{connecting} && defined $c->{up} && fileno($fh) == fileno($c->{up})) {
            my $err = unpack('i', getsockopt($c->{up}, SOL_SOCKET, SO_ERROR) || "\0\0\0\0");
            if ($err != 0) {
                close_conn($c);
                return;
            }
            $c->{connecting} = 0;
            flush_client_to_upstream($c);
        } elsif (defined $c->{up} && fileno($fh) == fileno($c->{up})) {
            flush_client_to_upstream($c);
        } elsif (fileno($fh) == fileno($c->{client})) {
            flush_upstream_to_client($c);
        }
    }
    finish_conn_if_done($c) unless $c->{closed};
}

sub close_udp_flow {
    my ($flow) = @_;
    return if $flow->{closed};
    $flow->{closed} = 1;
    delete $udp_flows{$flow->{key}};
    delete $handle_owner{fileno($flow->{up})} if defined $flow->{up};
    sel_remove($rsel, $flow->{up}) if defined $flow->{up};
    close($flow->{up}) if defined $flow->{up};
}

sub handle_udp_client {
    my ($listener) = @_;
    my $data;
    my $client_sa = recv($listener, $data, 65535, 0);
    return unless defined $client_sa && length($data) > 0;
    my ($sfam, $saddr, $sport) = parse_sockaddr($client_sa);
    return unless defined $sfam;
    my @orig = natlook($pf, $sfam, IPPROTO_UDP, $saddr, $sport,
        $sfam == AF_INET ? $PROXY_V4 : $PROXY_V6, $PROXY_PORT);
    return unless @orig;
    my ($dfam, $daddr, $dport) = @orig;
    my $src_uid = source_uid_udp($sfam, $saddr, $sport, $dfam, $daddr, $dport);
    my $list = listener_uids(IPPROTO_UDP, $dfam, $daddr, $dport);
    return unless allowed($src_uid, $list);
    my $key = join('|', $sfam, $saddr, $sport, $dfam, $daddr, $dport);
    my $flow = $udp_flows{$key};
    if (!defined $flow) {
        if (keys(%udp_flows) >= $MAX_UDP) {
            my ($oldest_key, $oldest_time);
            for my $k (keys %udp_flows) {
                my $t = $udp_flows{$k}{last};
                if (!defined $oldest_time || $t < $oldest_time) {
                    $oldest_time = $t; $oldest_key = $k;
                }
            }
            close_udp_flow($udp_flows{$oldest_key}) if defined $oldest_key;
        }
        my $up;
        socket($up, $sfam, SOCK_DGRAM, IPPROTO_UDP) or return;
        if ($sfam == AF_INET6) {
            setsockopt($up, $IPPROTO_IPV6, IPV6_V6ONLY, 1);
        }
        bind($up, proxy_sockaddr($sfam, 0)) or do { close($up); return };
        set_nonblock($up) or do { close($up); return };
        my $dest = $sfam == AF_INET
            ? pack_sockaddr_in($dport, inet_pton(AF_INET, $daddr))
            : pack_sockaddr_in6($dport, inet_pton(AF_INET6, $daddr), 0, 0);
        # Leave the socket unconnected: a wildcard-bound peer replies from the proxy alias on loopback, not from
        # the destination address, and a connected socket would reject that reply. The reply handler validates
        # the sender address and port instead.
        $flow = {
            key => $key, up => $up, listener => $listener, client_sa => $client_sa,
            dest => $dest, dfam => $dfam, daddr => $daddr, dport => $dport,
            listener_uids => $list, last => time(), closed => 0,
        };
        $udp_flows{$key} = $flow;
        $handle_owner{fileno($up)} = [ 'udp', $flow ];
        sel_add($rsel, $up);
    }
    $flow->{last} = time();
    send($flow->{up}, $data, 0, $flow->{dest});
}

# A wildcard-bound UDP listener on loopback replies from the destination address, which here is the proxy alias.
# A different runner that binds the same port on the proxy alias (or an IPv6 wildcard) could spoof that reply, so
# refuse alias-sourced replies while such a foreign runner socket exists.
sub foreign_runner_on_udp_port {
    my ($fam, $port, $listeners) = @_;
    my %expected = map { $_ => 1 } @$listeners;
    my $wild = wildcard_addr($fam);
    my $proxy = $fam == AF_INET ? $PROXY_V4 : $PROXY_V6;
    my $entries = pcb_entries(IPPROTO_UDP);
    return 1 unless @$entries; # cannot verify the sender: fail closed
    for my $e (@$entries) {
        next unless $e->{lport} == $port;
        my $bound = $e->{lfam} == $fam && ($e->{laddr} eq $wild || $e->{laddr} eq $proxy);
        $bound ||= $fam == AF_INET && $e->{lfam} == AF_INET6 && $e->{laddr} eq '::';
        next unless $bound;
        return 1 if $runners{$e->{uid}} && !$expected{$e->{uid}};
    }
    return 0;
}

sub handle_udp_reply {
    my ($flow) = @_;
    my $data;
    my $peer = recv($flow->{up}, $data, 65535, 0);
    return unless defined $peer && defined $data && length($data) > 0;
    my ($pfam, $paddr, $pport) = parse_sockaddr($peer);
    my $proxy_addr = $flow->{dfam} == AF_INET ? $PROXY_V4 : $PROXY_V6;
    my $valid = defined $pfam && $pfam == $flow->{dfam} && $pport == $flow->{dport}
        && ($paddr eq $flow->{daddr} || $paddr eq $proxy_addr);
    return unless $valid;
    return if $paddr eq $proxy_addr
        && foreign_runner_on_udp_port($flow->{dfam}, $flow->{dport}, $flow->{listener_uids});
    $flow->{last} = time();
    # Send the reply from the proxy listener: pf's rdr state translates its source back to the original listener.
    send($flow->{listener}, $data, 0, $flow->{client_sa});
}

my $last_sweep = time();
my $stop = 0;
$SIG{TERM} = $SIG{INT} = sub { $stop = 1 };

open(my $ready, '>', $READY_FILE) or die "kinhin-netgate: cannot write $READY_FILE: $!\n";
my $pid = $$;
$ready->autoflush(1);
print $ready "$pid\n";
close($ready);

while (!$stop) {
    my ($r, $w) = IO::Select->select($rsel, $wsel, undef, 1);
    for my $fh (@{$r || []}) {
        my $fd = fileno($fh);
        next unless defined $fd;
        if (my $kind = $listener_kind{$fd}) {
            $kind eq 'tcp' ? accept_tcp($fh) : handle_udp_client($fh);
        } elsif (my $owner = $handle_owner{$fd}) {
            if ($owner->[0] eq 'conn') {
                handle_conn_event($owner->[1], $fh, 0);
            } else {
                handle_udp_reply($owner->[1]);
            }
        }
    }
    for my $fh (@{$w || []}) {
        my $fd = fileno($fh);
        next unless defined $fd;
        if (my $owner = $handle_owner{$fd}) {
            handle_conn_event($owner->[1], $fh, 1) if $owner->[0] eq 'conn';
        }
    }
    my $now = time();
    if ($now - $last_sweep >= 5) {
        $last_sweep = $now;
        for my $k (keys %udp_flows) {
            my $flow = $udp_flows{$k};
            close_udp_flow($flow) if $now - $flow->{last} > $UDP_IDLE;
        }
    }
}

unlink $READY_FILE;
for my $c (values %conns) { close_conn($c); }
for my $flow (values %udp_flows) { close_udp_flow($flow); }
for my $s (@listeners) { close($s); }
close($pf);
