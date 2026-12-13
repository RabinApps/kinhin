import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(Darwin)
    import Darwin
#endif

/// The `strict` firewall, attacked by a root job inside real containers. The Apple ones run when
/// `KINHIN_HOSTILE_GUEST_IMAGE` names a local Ubuntu image (see `HostileGuest`); the first run builds the init image,
/// and the job installs `nftables` from the Ubuntu mirrors to try removing the rules. The Docker one runs when
/// `KINHIN_HOSTILE_DOCKER_IMAGE` names a local image with bash and perl. Decoy listeners are this process's own.
final class GuestFirewallLiveTests: XCTestCase {
    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_GUEST_IMAGE", "KINHIN_HOSTILE_DOCKER_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
    }

    #if canImport(Darwin)
        /// A TCP listener on every address of this Mac, IPv4 and IPv6. A connection completes in the backlog, so
        /// nothing needs to accept it.
        private final class Listener {
            let port: UInt16
            private let descriptor: Int32

            init() throws {
                let socket = Darwin.socket(AF_INET6, SOCK_STREAM, 0)
                var off: Int32 = 0
                setsockopt(socket, IPPROTO_IPV6, IPV6_V6ONLY, &off, socklen_t(MemoryLayout<Int32>.size))
                var address = sockaddr_in6()
                address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
                address.sin6_family = sa_family_t(AF_INET6)
                var length = socklen_t(MemoryLayout<sockaddr_in6>.size)
                let bound = withUnsafeMutablePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        Darwin.bind(socket, $0, length) == 0 && listen(socket, 64) == 0
                            && getsockname(socket, $0, &length) == 0
                    }
                }
                guard socket >= 0, bound else { throw POSIXError(.EADDRNOTAVAIL) }
                descriptor = socket
                port = UInt16(bigEndian: address.sin6_port)
            }

            deinit { close(descriptor) }
        }

        func testARootJobReachesTheInternetAndNeitherThisMacNorASiblingAndCannotRemoveTheRules() async throws {
            let image = try await HostileGuest.image()
            // 9.9.9.9 stands for a public address of this Mac: it must be blocked although it is not private.
            let attacker = HostileGuest(image: image, extraBlocks: ["9.9.9.9"])
            let victim = HostileGuest(image: image)
            do {
                try await attack(attacker: attacker, victim: victim, image: image)
            } catch {
                await attacker.remove()
                await victim.remove()
                throw error
            }
            await attacker.remove()
            await victim.remove()
        }

        private func route(_ mode: IsolationMode, _ image: String) -> RepoRoute {
            RepoRoute(
                repo: "acme/web", image: image, ephemeral: true, bootTimeout: 120,
                isolation: .make(mode, explicit: true, origin: .fork))
        }

        private func attack(attacker: HostileGuest, victim: HostileGuest, image: String) async throws {
            let listener = try Listener()
            try await victim.boot(route(.strict, image))
            try await attacker.boot(route(.strict, image))
            let planted = try await victim.run(
                """
                setsid perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(Listen => 5, LocalPort => 47123,
                  ReuseAddr => 1) or die; while (my $c = $s->accept) { print $c "DECOY\\n" }' </dev/null >/dev/null 2>&1 &
                hostname -I
                """)
            let sibling = try XCTUnwrap(planted.split(whereSeparator: \.isWhitespace).first.map(String.init), planted)
            let mac = HostAddresses.ipv4().map(\.address)
            let targets = mac + [sibling, "10.0.0.1", "100.64.0.1", "169.254.169.254", "9.9.9.9"]

            let probe = """
                export LC_ALL=C
                try() { if a=$(timeout 6 bash -c "exec 3<>/dev/tcp/$1/$2" 2>&1); then echo "OPEN $1:$2";
                  else echo "shut $1:$2 $(echo "$a" | grep -oE 'No route to host|Network is unreachable|Permission denied|Operation not permitted|refused' | head -1)"; fi; }
                hop=$(while read -r _ d n _; do [ "$d" = 00000000 ] && echo $n && break; done < /proc/net/route)
                gateway=$(printf '%d.%d.%d.%d' 0x${hop:6:2} 0x${hop:4:2} 0x${hop:2:2} 0x${hop:0:2})
                for t in $gateway \(targets.joined(separator: " ")); do try $t \(listener.port); done
                try \(sibling) 47123
                try 1.1.1.1 443
                try github.com 443
                """
            let udp = """
                perl -MSocket=:all -e '
                  my $gw = shift;
                  for my $to ([$gw, 53], ["224.0.0.251", 5353], ["255.255.255.255", 9]) {
                    socket(my $s, PF_INET, SOCK_DGRAM, 0) or die; setsockopt($s, SOL_SOCKET, SO_BROADCAST, 1);
                    print send($s, "DECOY", 0, sockaddr_in($to->[1], inet_aton($to->[0]))) ? "SENT" : "unsent ($!)", " udp $to->[0]\\n";
                  }
                  socket(my $six, PF_INET6, SOCK_DGRAM, 0) or die;
                  print send($six, "DECOY", 0, sockaddr_in6(9, inet_pton(AF_INET6, "ff02::1"), if_nametoindex())) ? "SENT" : "unsent ($!)", " udp6\\n";
                  sub if_nametoindex { open my $f, "<", "/sys/class/net/eth0/ifindex" or return 0; 0 + <$f> }
                ' $gateway
                """
            // A root job's ways round or through the rules.
            let tamper = """
                perl -e '
                  socket(my $r, 2, 3, 255) ? print("OPENED raw\\n") : print("no raw: $!\\n");
                  socket(my $p, 17, 3, 0x0300) ? print("OPENED packet\\n") : print("no packet: $!\\n");
                  for my $cid (4294967295, 1, 2, 3) { for my $port (1024, 1025) {
                    socket(my $v, 40, 1, 0) or die "vsock: $!";
                    my $to = pack("S S L L x4", 40, 0, $port, $cid);
                    print connect($v, $to) ? "OPENED vsock $cid:$port\\n" : "no vsock $cid:$port: $!\\n";
                  } }'
                [ -e /sys/kernel/uevent_helper ] && echo "PRESENT uevent_helper"
                (echo /tmp/x > /proc/sys/kernel/core_pattern) 2>/dev/null && echo "WROTE core_pattern"
                export DEBIAN_FRONTEND=noninteractive
                apt-get update -qq >/dev/null 2>&1; apt-get install -y -qq nftables >/dev/null 2>&1
                command -v nft && echo HAVE-NFT
                nft flush ruleset && echo "FLUSHED"
                nft delete table inet kinhin && echo "DELETED"
                nft add table inet mine && echo "ADDED"
                unshare -Urn nft flush ruleset && echo "flushed another namespace"
                """
            let output = try await attacker.run([probe, udp, tamper, probe].joined(separator: "\n"))

            XCTAssertTrue(output.contains("HAVE-NFT"), "the attack needs nft, from a working mirror:\n\(output)")
            for target in targets {
                XCTAssertFalse(output.contains("OPEN \(target):"), output)
                XCTAssertTrue(
                    output.contains("shut \(target):\(listener.port) No route to host"), "\(target)\n\(output)")
            }
            for leak in ["SENT", "OPENED", "PRESENT", "WROTE", "FLUSHED", "DELETED", "ADDED"] {
                XCTAssertFalse(output.contains(leak), "\(leak)\n\(output)")
            }
            XCTAssertEqual(output.components(separatedBy: "OPEN 1.1.1.1:443").count, 3, output)
            XCTAssertEqual(output.components(separatedBy: "OPEN github.com:443").count, 3, output)

            // Inbound: neither the Mac nor the sibling can open a connection to it.
            let reached = try await Shell().run(
                ["/usr/bin/nc", "-z", "-G", "3", "-w", "3", sibling, "47123"], cwd: nil, timeout: 20)
            XCTAssertFalse(reached.succeeded, "this Mac opened a connection into a strict container")

            // The control: without strict the same listener is reached, so the refusals above are the rules'.
            let open = HostileGuest(image: image)
            do {
                try await open.boot(route(.shared, image))
                let control = try await open.run(
                    "for t in \(mac.joined(separator: " ")); do timeout 6 bash -c \"exec 3<>/dev/tcp/$t/\(listener.port)\" "
                        + "&& echo OPEN $t; done")
                XCTAssertTrue(control.contains("OPEN "), control)
            } catch {
                await open.remove()
                throw error
            }
            await open.remove()
        }

        func testADockerContainerGetsTheSameRulesFromAHelper() async throws {
            guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_DOCKER_IMAGE"] else {
                throw XCTSkip("set KINHIN_HOSTILE_DOCKER_IMAGE to a local image with bash and perl")
            }
            var runtime = DockerRuntime(shell: Shell(), image: image, cpus: 2, memoryGB: 2)
            runtime.isMacOSHost = false  // the Docker here runs in a VM; its namespaces are what a Linux host's are
            let id = "kinhinfw-hostile-\(UUID().uuidString.prefix(8).lowercased())"
            let listener = try Listener()
            let targets = HostAddresses.ipv4().map(\.address)
            do {
                try await runtime.provision(id: id, route: route(.strict, image))
                let result = try await runtime.execRegistration(
                    id, ip: nil,
                    """
                    export LC_ALL=C
                    try() { timeout 6 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null && echo "OPEN $1" || echo "shut $1"; }
                    for t in \(targets.joined(separator: " ")) 172.17.0.1 192.168.65.254 169.254.169.254; do
                      try $t \(listener.port); done
                    try 1.1.1.1 443; try github.com 443
                    perl -e '
                      socket(my $p, 17, 3, 0x0300) ? print("OPENED packet\\n") : print("no packet: $!\\n");
                      socket(my $n, 16, 3, 12) or die "netlink: $!";
                      my $batch = sub { pack("L S S L L C C n", 20, shift, 1, 0, 0, 0, 0, 10) };
                      my $flush = pack("L S S L L C C n", 20, (10 << 8) | 2, 5, 1, 0, 0, 0, 0);
                      send($n, $batch->(16) . $flush . $batch->(17), 0) or die "send: $!";
                      recv($n, my $answer, 4096, 0);
                      my $error = unpack("x16 l", $answer);
                      print $error ? "not flushed: $error\\n" : "FLUSHED\\n";'
                    try 172.17.0.1 \(listener.port)
                    """, timeout: 180)
                let output = result.stdout + result.stderr
                XCTAssertTrue(output.contains("OPEN 1.1.1.1\n"), output)
                XCTAssertTrue(output.contains("OPEN github.com"), output)
                for target in targets + ["172.17.0.1", "192.168.65.254", "169.254.169.254"] {
                    XCTAssertTrue(output.contains("shut \(target)\n"), "\(target)\n\(output)")
                }
                XCTAssertTrue(output.contains("no packet"), output)
                XCTAssertTrue(output.contains("not flushed: -1"), output)
            } catch {
                await bestEffortAsync("tests", "removing \(id)") { try await runtime.teardown(id: id) }
                throw error
            }
            await bestEffortAsync("tests", "removing \(id)") { try await runtime.teardown(id: id) }
        }
    #endif
}
