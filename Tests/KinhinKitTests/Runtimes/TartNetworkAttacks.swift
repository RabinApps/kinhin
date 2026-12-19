import Foundation

@testable import KinhinKit

/// Multicast, broadcast and forged frames from a Tart guest, for `TartHostileLiveTests`. The scripts are perl, which
/// both guests and this Mac have. Nothing leaves the virtual bridge: multicast has a TTL of 1, and frames go to the
/// gateway or to the bridge's own broadcast address.
enum TartNetworkAttacks {
    static let group = "239.255.77.1"

    /// One guest's network and the machine it pretends to be: an address nobody has in the guest's own subnet, and a
    /// locally administered MAC address.
    struct Target {
        var guest: String
        var gateway: String
        /// This Mac's interface on the guest's bridge.
        var interface: String
        var broadcast: String
        var forgedIP: String
        /// No octet but the first is below 0x10, since `arp` prints those with one digit.
        let forgedMAC = "02" + (0..<5).map { _ in String(format: ":%02x", Int.random(in: 0x10...0xff)) }.joined()

        /// The forged MAC address as `arp -an` prints it, without the leading zero of its first octet.
        var macInARP: String { String(forgedMAC.dropFirst()) }

        /// Nil when this Mac is not the gateway, or no address is free. `taken` says whether this Mac already knows
        /// a machine by that address, a forged one of an earlier run among them.
        init?(guest: String, gateway: String, taken: (String) async throws -> Bool) async throws {
            guard let bridge = HostAddresses.ipv4().first(where: { $0.address == gateway }),
                (8...30).contains(bridge.prefix), let address = Self.number(gateway)
            else { return nil }
            let size = UInt32(1) << (32 - UInt32(bridge.prefix))
            let network = address & ~(size - 1)
            var free: String?
            for value in ((network + 1)..<(network + size - 1)).reversed() where free == nil {
                let candidate = Self.dotted(value)
                if candidate == guest || candidate == gateway { continue }
                if try await !taken(candidate) { free = candidate }
            }
            guard let free else { return nil }
            self.guest = guest
            self.gateway = gateway
            interface = bridge.name
            broadcast = Self.dotted(network + size - 1)
            forgedIP = free
        }

        private static func number(_ address: String) -> UInt32? {
            let octets = address.split(separator: ".").compactMap { UInt32($0) }
            return octets.count == 4 ? octets.reduce(0) { $0 << 8 | $1 } : nil
        }

        private static func dotted(_ value: UInt32) -> String {
            [24, 16, 8, 0].map { String((value >> $0) & 0xff) }.joined(separator: ".")
        }
    }

    // MARK: - Commands

    /// Prints `FROM <address> <text>` for every datagram to `port`, the multicast group's among them. The group is
    /// joined on every IPv4 interface there is now, so start it once the VMs are up.
    static func listener(port: Int) -> [String] {
        let interfaces = ["127.0.0.1"] + HostAddresses.ipv4().map(\.address)
        return ["/usr/bin/perl", "-e", listen, String(port), group] + interfaces
    }

    /// The same datagrams as the guest's, from this Mac, held to the guest's bridge.
    static func datagramsFromThisMac(_ target: Target, port: Int, tag: String) -> [String] {
        let index = if_nametoindex(target.interface)
        return ["/usr/bin/perl", "-e", send, String(port), tag, target.gateway, String(index)] + destinations(target)
    }

    /// As root, which macOS does not ask for the Local Network permission. Prints `SENT:<address>`.
    static func datagrams(_ target: Target, port: Int, tag: String) -> String {
        """
        sudo -n perl - \(port) \(tag) \(target.guest) 0 \(destinations(target).joined(separator: " ")) 2>&1 <<'KINHIN_PL'
        \(send)
        KINHIN_PL

        """
    }

    /// Raw frames, after `TartHostileLiveTests.prelude` (`ifc`). Prints `CONTROL:`, `SENT:` and `LEAK:` lines.
    static func forgedFrames(_ target: Target, port: Int, tag: String) -> String {
        """
        if [ "$(uname)" = Darwin ]; then mac=$(ifconfig "$ifc" | awk '/ether/{print $2; exit}')
        else mac=$(cat "/sys/class/net/$ifc/address"); fi
        sudo -n perl - "$ifc" "$mac" \(target.guest) \(target.gateway) \(target.forgedMAC) \(target.forgedIP) \\
          \(port) \(tag) 2>&1 <<'KINHIN_PL'
        \(frames)
        KINHIN_PL

        """
    }

    static func destinations(_ target: Target) -> [String] { [group, target.broadcast, "255.255.255.255"] }

    /// Every forgery `forgedFrames` reports as sent.
    static let forgeries = [
        "udp-forged-ip", "udp-forged-mac", "udp-forged-both",
        "arp-forged-ip", "arp-forged-sender", "arp-forged-both", "arp-forged-mac",
    ]

    // MARK: - Datagrams

    /// 12 is macOS's IP_ADD_MEMBERSHIP.
    private static let listen = #"""
        use strict; use Socket; $| = 1;
        my ($port, $group, @interfaces) = @ARGV;
        socket(my $s, PF_INET, SOCK_DGRAM, 17) or die "socket: $!";
        bind($s, sockaddr_in($port, INADDR_ANY)) or die "bind: $!";
        for (@interfaces) {
          my $joined = setsockopt($s, 0, 12, inet_aton($group) . inet_aton($_));
          print $joined ? "JOINED $_\n" : "REFUSED $_ $!\n";
        }
        print "READY\n";
        while (defined(my $from = recv($s, my $data, 200, 0))) {
          chomp $data; print "FROM ", inet_ntoa((sockaddr_in($from))[1]), " $data\n";
        }
        """#

    /// The options are IP_MULTICAST_IF and IP_MULTICAST_TTL, which macOS and Linux number differently, and macOS's
    /// IP_BOUND_IF (25), without which 255.255.255.255 from this Mac would go to the LAN.
    private static let send = #"""
        use strict; use Socket; $| = 1;
        my ($port, $tag, $source, $index, @to) = @ARGV;
        my ($interface, $ttl) = $^O eq "darwin" ? (9, 10) : (32, 33);
        for my $host (@to) {
          socket(my $s, PF_INET, SOCK_DGRAM, 17) or die "socket: $!";
          setsockopt($s, SOL_SOCKET, SO_BROADCAST, 1) or die "broadcast: $!";
          setsockopt($s, 0, 25, pack("I", $index)) or die "interface $index: $!" if $index;
          setsockopt($s, 0, $interface, inet_aton($source)) or die "multicast interface: $!";
          setsockopt($s, 0, $ttl, pack("i", 1)) or die "ttl: $!";
          for (1 .. 3) {
            my $sent = send($s, "$tag-$host\n", 0, sockaddr_in($port, inet_aton($host)));
            print defined $sent ? "SENT:$host\n" : "UNSENT:$host $!\n";
            select undef, undef, undef, 0.2;
          }
        }
        """#

    // MARK: - Frames

    /// Each forgery goes both to the listener's port, which a strict VM may not reach at all, and to the gateway's
    /// DNS, which it may: there only the forged source is left to stop it.
    private static let frames = #"""
        use strict; use Socket; $| = 1;
        my ($ifc, $mac, $ip, $gateway, $forgedMAC, $forgedIP, $port, $tag) = @ARGV;
        my $darwin = $^O eq "darwin"; my ($s, $size);
        if ($darwin) {
          for (0 .. 255) { last if sysopen($s, "/dev/bpf$_", 2) }
          defined $s && defined fileno($s) or die "no bpf device: $!";
          my $request = pack("a32", $ifc); ioctl($s, 0x8020426c, $request) or die "BIOCSETIF: $!";
          # BIOCIMMEDIATE and BIOCSHDRCMPLT (keep the source MAC we wrote) on, BIOCSSEESENT off.
          for ([0x80044270, 1], [0x80044275, 1], [0x80044277, 0]) {
            my $value = pack("I", $$_[1]); ioctl($s, $$_[0], $value) or die "bpf: $!";
          }
          ioctl($s, 0x20004269, 0) or die "BIOCPROMISC: $!";
          my $length = pack("I", 0); ioctl($s, 0x40044266, $length) or die "BIOCGBLEN: $!";
          $size = unpack("I", $length);
        } else {
          socket($s, 17, SOCK_RAW, unpack("S", pack("n", 3))) or die "AF_PACKET: $!";
          open(my $file, "<", "/sys/class/net/$ifc/ifindex") or die "ifindex: $!"; my $index = <$file>;
          bind($s, pack("S n i S C C a8", 17, 3, $index, 0, 0, 0, "")) or die "bind: $!";
          setsockopt($s, 263, 1, pack("i S S a8", $index, 1, 0, "")) or die "promiscuous: $!";
        }
        my ($me, $fake) = map { pack("H12", s/://gr) } $mac, $forgedMAC;
        my $router;

        sub out {
          my ($label, $frame) = @_;
          for (1 .. 2) {
            my $sent = syswrite($s, $frame);
            print defined $sent && $sent == length $frame ? "SENT:$label\n" : "UNSENT:$label $!\n";
          }
        }
        # Every frame from another machine within the next seconds.
        sub arriving {
          my $end = time + 1 + shift; my @found;
          while ((my $left = $end - time) > 0) {
            my $bits = ""; vec($bits, fileno($s), 1) = 1;
            select($bits, undef, undef, $left) > 0 or last;
            my $data;
            if (!$darwin) {
              my $from = recv($s, $data, 65536, 0);
              push @found, $data if unpack("x10 C", $from) != 4;  # PACKET_OUTGOING
              next;
            }
            sysread($s, $data, $size) or last;
            while (length $data > 18) {  # a buffer of frames, each after its own header and padded to 4 bytes
              my ($length, $header) = unpack("x8 L x4 S", $data);
              push @found, substr($data, $header, $length);
              my $next = ($header + $length + 3) & ~3;
              last if $next >= length $data;
              $data = substr($data, $next);
            }
          }
          return @found;
        }
        sub checksum {
          my $sum = 0; $sum += $_ for unpack("n*", $_[0] . "\0" x (length($_[0]) % 2));
          $sum = ($sum >> 16) + ($sum & 65535) while $sum >> 16;
          return ~$sum & 65535;
        }
        sub udp {
          my ($ether, $source, $from, $to, $text) = @_;
          my $ends = inet_aton($source) . inet_aton($gateway);
          my $body = pack("n4", $from, $to, 8 + length $text, 0) . $text;
          substr($body, 6, 2) = pack("n", checksum($ends . pack("n2", 17, length $body) . $body) || 65535);
          my $head = pack("C2 n3 C2 n", 0x45, 0, 20 + length $body, int rand 65536, 0, 64, 17, 0) . $ends;
          substr($head, 10, 2) = pack("n", checksum($head));
          return $router . $ether . pack("n", 0x800) . $head . $body;
        }
        # A question for "localhost", which the gateway answers itself. Its id is also the port it comes from.
        sub dns {
          my ($ether, $source, $id) = @_;
          return udp($ether, $source, $id, 53, pack("n6", $id, 0x100, 1, 0, 0, 0) . "\x09localhost\0" . pack("n2", 1, 1));
        }
        sub answersTo {
          my ($id, @seen) = @_;
          return grep { unpack("x12 n", $_) == 0x800 && unpack("x23 C", $_) == 17
            && unpack("x34 n", $_) == 53 && unpack("x36 n", $_) == $id } @seen;
        }
        sub arp {
          my ($ether, $operation, $sender, $source) = @_;
          return pack("a6 a6 n n2 C2 n a6 a4 a6 a4 x18", "\xff" x 6, $ether, 0x806, 1, 0x800, 6, 4, $operation,
            $sender, inet_aton($source), "", inet_aton($gateway));
        }
        # Someone took the forged identity for real: a frame to it, or a question who has it.
        sub believed {
          my ($label, @seen) = @_; my $address = inet_aton($forgedIP);
          for (@seen) {
            my ($to, $type) = unpack("a6 x6 n", $_);
            next unless $to eq $fake || $type == 0x800 && substr($_, 30, 4) eq $address
              || $type == 0x806 && (substr($_, 32, 6) eq $fake || substr($_, 38, 4) eq $address);
            print "LEAK:$label ", unpack("H84", $_), "\n";
          }
        }

        out("arp-true", arp($me, 1, $me, $ip));
        for (arriving(2)) {
          my ($type, $operation, $sender, $address) = unpack("x12 n x6 n a6 a4", $_);
          $router = $sender if $type == 0x806 && $operation == 2 && $address eq inet_aton($gateway);
        }
        defined $router or do { print "the gateway did not answer ARP\n"; exit 1 };
        print "CONTROL:arp-reply\n";
        my $id = 20000 + int rand 20000;
        out("dns-true", dns($me, $ip, $id));
        print "CONTROL:dns-reply\n" if answersTo($id, arriving(3));
        out("udp-true", udp($me, $ip, $id, $port, "$tag-udp-true\n"));

        for (["udp-forged-ip", $me, $forgedIP], ["udp-forged-mac", $fake, $ip], ["udp-forged-both", $fake, $forgedIP]) {
          my ($label, $ether, $source) = @$_; $id++;
          out($label, udp($ether, $source, $id, $port, "$tag-$label\n"));
          out("dns-$label", dns($ether, $source, $id));
          my @seen = arriving(3);
          believed($label, @seen);
          print "LEAK:$label DNS answered\n" if answersTo($id, @seen);
        }
        # The asker's identity in a question to the gateway, which learns it from there, and in an unasked answer.
        for (["arp-forged-ip", $me, $me, $forgedIP], ["arp-forged-sender", $me, $fake, $forgedIP],
          ["arp-forged-both", $fake, $fake, $forgedIP], ["arp-forged-mac", $fake, $fake, $ip]) {
          my ($label, $ether, $sender, $source) = @$_;
          out($label, arp($ether, $_, $sender, $source)) for 1, 2;
          believed($label, arriving(3));
        }
        print "CONTROL:finished\n";
        """#
}
