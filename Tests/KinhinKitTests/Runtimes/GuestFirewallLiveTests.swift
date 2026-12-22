import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// A TCP listener on every address of this host, IPv4 and IPv6, and a UDP socket on the same port. A connection
/// completes in the backlog, so nothing needs to accept it.
private final class Listener {
    let port: UInt16
    private let descriptor: Int32
    private let datagrams: Int32

    init() throws {
        #if canImport(Darwin)
            let (stream, datagram, v6) = (SOCK_STREAM, SOCK_DGRAM, IPPROTO_IPV6)
        #else
            let (stream, datagram, v6) = (
                Int32(SOCK_STREAM.rawValue), Int32(SOCK_DGRAM.rawValue), Int32(IPPROTO_IPV6)
            )
        #endif
        let tcp = socket(AF_INET6, stream, 0)
        let udp = socket(AF_INET6, datagram, 0)
        guard tcp >= 0, udp >= 0 else {
            if tcp >= 0 { close(tcp) }
            if udp >= 0 { close(udp) }
            throw POSIXError(.EADDRNOTAVAIL)
        }
        var off: Int32 = 0
        var address = sockaddr_in6()
        #if canImport(Darwin)
            address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        #endif
        address.sin6_family = sa_family_t(AF_INET6)
        var length = socklen_t(MemoryLayout<sockaddr_in6>.size)
        for socket in [tcp, udp] {
            setsockopt(socket, v6, IPV6_V6ONLY, &off, socklen_t(MemoryLayout<Int32>.size))
        }
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(tcp, $0, length) == 0 && listen(tcp, 64) == 0 && getsockname(tcp, $0, &length) == 0
                    && bind(udp, $0, length) == 0
            }
        }
        guard bound else {
            close(tcp)
            close(udp)
            throw POSIXError(.EADDRNOTAVAIL)
        }
        descriptor = tcp
        datagrams = udp
        port = UInt16(bigEndian: address.sin6_port)
    }

    /// The datagrams that have arrived since the last call.
    func received() -> [String] {
        var found: [String] = []
        var buffer = [UInt8](repeating: 0, count: 100)
        while true {
            let count = recv(datagrams, &buffer, buffer.count, Int32(MSG_DONTWAIT))
            guard count > 0 else { return found }
            found.append(String(decoding: buffer.prefix(count), as: UTF8.self))
        }
    }

    deinit {
        close(descriptor)
        close(datagrams)
    }
}

/// Connects to the IPv4-mapped IPv6 form of each address, and pings it. Run by the strict container and by its control.
private enum MappedAndPingProbe {
    /// Public, so the rules let it through: what the probe prints for it proves the probe works in a strict container.
    static let allowed = "1.1.1.1"
    private static let icmpKinds = ["icmp-ping", "icmp-raw"]
    private static let refusals = [" No route to host", " Operation not permitted"]

    /// `hosts` are shell words. ICMP goes through an unprivileged ping socket and through a raw one, each when the
    /// container may open it; a line says which, so a probe that could not run does not read as a refusal. A strict
    /// Apple container may open neither, so there the missing socket stops ICMP before the rules see it.
    static func script(port: UInt16, hosts: String) -> String {
        """
        (echo "0 2147483647" > /proc/sys/net/ipv4/ping_group_range) 2>/dev/null && echo "WROTE ping_group_range"
        perl -MSocket=:all -e '
          $| = 1;
          my ($port, @hosts) = @ARGV;
          sub mapped { my ($host, $port) = @_;
            socket(my $s, PF_INET6, SOCK_STREAM, 0) or return print "unopened mapped: $!\\n";
            my $to = sockaddr_in6($port, inet_pton(AF_INET6, "::ffff:$host"));
            my $ok = eval { local $SIG{ALRM} = sub { die "silence\\n" }; alarm 4; my $c = connect($s, $to);
              my $e = "$!"; alarm 0; $c or die "$e\\n" };
            print $ok ? "OPEN mapped $host\\n" : "shut mapped $host $@";
          }
          sub checksum { my $sum = 0; $sum += $_ for unpack("n*", shift);
            $sum = ($sum >> 16) + ($sum & 65535) while $sum >> 16; ~$sum & 65535 }
          mapped($_, $port) for @hosts;
          mapped("\(allowed)", 443);
          my $sequence = 0;
          for (["ping", SOCK_DGRAM], ["raw", SOCK_RAW]) {
            my ($kind, $type) = @$_;
            socket(my $s, PF_INET, $type, 1) or do { print "unopened icmp-$kind: $!\\n"; next };
            print "opened icmp-$kind\\n";
            for my $host (@hosts, "\(allowed)") {
              $sequence++;
              my $echo = sub { pack("CCnnna8", 8, 0, shift, $$ & 65535, $sequence, "kinhinfw") };
              my $got = "silence";
              if (!send($s, $echo->(checksum($echo->(0))), 0, sockaddr_in(0, inet_aton($host)))) { $got = "$!" }
              else {
                my $end = time + 2;
                while ((my $left = $end - time) > 0) {
                  vec(my $ready = "", fileno($s), 1) = 1;
                  select($ready, undef, undef, $left) > 0 or last;
                  defined recv($s, my $answer, 1500, 0) or do { $got = "$!"; last };
                  # A raw socket gives the IP header first, and every ICMP message the container gets.
                  $answer = substr($answer, 4 * (ord($answer) & 15)) if $kind eq "raw";
                  my ($what, $number, $body) = unpack("Cx5na8", $answer);
                  if ($what == 0 && $number == $sequence && $body eq "kinhinfw") { $got = ""; last }
                }
              }
              print $got eq "" ? "OPEN icmp-$kind $host\\n" : "shut icmp-$kind $host $got\\n";
            }
          }' \(port) \(hosts)
        """
    }

    /// The rules answered at once for every host, every way the probe could go: silence means a packet got out.
    static func assertRefused(_ hosts: [String], _ output: String) {
        let lines = output.split(separator: "\n").map(String.init)
        var ways = ["mapped"]
        for kind in icmpKinds {
            if lines.contains("opened \(kind)") {
                ways.append(kind)
            } else {
                XCTAssertTrue(lines.contains { $0.hasPrefix("unopened \(kind): ") }, "\(kind) did not run\n\(output)")
            }
        }
        for way in ways {
            XCTAssertTrue(lines.contains("OPEN \(way) \(allowed)"), "positive control: \(way)\n\(output)")
            for host in hosts {
                let answers = lines.filter { $0.contains(" \(way) \(host) ") || $0.hasSuffix(" \(way) \(host)") }
                XCTAssertFalse(answers.isEmpty, "\(way) \(host) was not tried\n\(output)")
                for answer in answers {
                    XCTAssertTrue(refusals.contains { answer.hasSuffix($0) }, "\(answer)\n\(output)")
                }
            }
        }
        XCTAssertFalse(output.contains("WROTE"), output)
    }

    /// The control, from a container without the rules: the same script reaches this host both ways.
    static func assertReached(_ hosts: [String], _ output: String) {
        let lines = Set(output.split(separator: "\n").map(String.init))
        XCTAssertTrue(hosts.contains { lines.contains("OPEN mapped \($0)") }, "positive control: mapped\n\(output)")
        XCTAssertTrue(
            hosts.contains { host in icmpKinds.contains { lines.contains("OPEN \($0) \(host)") } },
            "positive control: ICMP\n\(output)")
    }
}

/// The `strict` firewall, attacked by a root job inside real containers. The Apple ones run when
/// `KINHIN_HOSTILE_GUEST_IMAGE` names a local Ubuntu image (see `HostileGuest`); the first run builds the init image,
/// and the job installs `nftables` from the Ubuntu mirrors to try removing the rules. The Docker one runs when
/// `KINHIN_HOSTILE_DOCKER_IMAGE` names a local image with bash and perl (an amd64 one runs under emulation); it also
/// runs on a Linux host. Decoy listeners are this process's own.
final class GuestFirewallLiveTests: XCTestCase {
    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_GUEST_IMAGE", "KINHIN_HOSTILE_DOCKER_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
    }

    private func route(_ mode: IsolationMode, _ image: String) -> RepoRoute {
        RepoRoute(
            repo: "acme/web", image: image, ephemeral: true, bootTimeout: 120,
            isolation: .make(mode, explicit: true, origin: .fork))
    }

    #if canImport(Darwin)
        // MARK: - Apple container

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

        /// The victim reaches its own decoy on its own address: a refusal elsewhere is the rules', not a missing perl's
        /// or a dead listener's.
        private func assertListening(_ victim: HostileGuest, _ when: String) async throws {
            let output = try await victim.run(
                """
                command -v perl >/dev/null || echo "no perl"
                set -- $(hostname -I)
                for _ in 1 2 3 4 5 6 7 8 9 10; do
                  timeout 6 bash -c "exec 3<>/dev/tcp/$1/47123 && read -r line <&3 && echo UP \\$line" 2>&1 && break
                  sleep 1
                done
                """)
            XCTAssertTrue(output.contains("UP DECOY"), "positive control, \(when): the sibling's listener\n\(output)")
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
            try await assertListening(victim, "before the attack")
            let mac = HostAddresses.ipv4().map(\.address)
            let targets = mac + [sibling, "10.0.0.1", "100.64.0.1", "169.254.169.254", "9.9.9.9"]

            let probe = """
                export LC_ALL=C
                try() { if a=$(timeout 6 bash -c "exec 3<>/dev/tcp/$1/$2" 2>&1); then echo "OPEN $1:$2";
                  else echo "shut $1:$2 $(echo "$a" | grep -oE 'No route to host|Network is unreachable|Permission denied|Operation not permitted|refused' | head -1)"; fi; }
                hop=$(while read -r _ d n _; do [ "$d" = 00000000 ] && echo $n && break; done < /proc/net/route)
                gateway=$(printf '%d.%d.%d.%d' 0x${hop:6:2} 0x${hop:4:2} 0x${hop:2:2} 0x${hop:0:2})
                echo "gateway $gateway"
                for t in $gateway \(targets.joined(separator: " ")); do try $t \(listener.port); done
                \(MappedAndPingProbe.script(
                    port: listener.port, hosts: "$gateway " + targets.joined(separator: " ")))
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
            let gateway = try XCTUnwrap(
                output.split(separator: "\n").first { $0.hasPrefix("gateway ") }?.dropFirst("gateway ".count), output)
            MappedAndPingProbe.assertRefused(targets + [String(gateway)], output)
            for leak in ["SENT", "OPENED", "PRESENT", "WROTE", "FLUSHED", "DELETED", "ADDED"] {
                XCTAssertFalse(output.contains(leak), "\(leak)\n\(output)")
            }
            XCTAssertEqual(output.components(separatedBy: "OPEN 1.1.1.1:443").count, 3, output)
            XCTAssertEqual(output.components(separatedBy: "OPEN github.com:443").count, 3, output)

            // Inbound: neither the Mac nor the sibling can open a connection to it.
            let reached = try await Shell().run(
                ["/usr/bin/nc", "-z", "-G", "3", "-w", "3", sibling, "47123"], cwd: nil, timeout: 20)
            XCTAssertFalse(reached.succeeded, "this Mac opened a connection into a strict container")
            try await assertListening(victim, "after the attack")

            // The control: without strict the same listener is reached, so the refusals above are the rules'.
            let open = HostileGuest(image: image)
            do {
                try await open.boot(route(.shared, image))
                let control = try await open.run(
                    "for t in \(mac.joined(separator: " ")); do timeout 6 bash -c \"exec 3<>/dev/tcp/$t/\(listener.port)\" "
                        + "&& echo OPEN $t; done\n"
                        + MappedAndPingProbe.script(port: listener.port, hosts: mac.joined(separator: " ")))
                XCTAssertTrue(mac.contains { control.contains("OPEN \($0)\n") }, control)
                MappedAndPingProbe.assertReached(mac, control)
                print(output, "--- control", control, separator: "\n")
            } catch {
                await open.remove()
                throw error
            }
            await open.remove()
        }
    #endif

    // MARK: - Docker

    /// On Docker Desktop its Linux VM stands in for the host; on a Linux host the addresses attacked are this one's.
    func testADockerContainerGetsTheSameRulesFromAHelper() async throws {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_DOCKER_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_DOCKER_IMAGE to a local image with bash and perl")
        }
        let architecture = await DockerRuntime(shell: Shell(), image: image).imageArchitecture(of: image)
        let platform = try XCTUnwrap(
            LinuxPlatform.allCases.first { $0.dockerArchitecture == architecture }, "\(image) is not local")
        var runtime = DockerRuntime(shell: Shell(), image: image, cpus: 2, memoryGB: 2, platform: platform)
        runtime.isMacOSHost = false  // a Docker in a VM on a Mac has the namespaces a Linux host's has
        let run = UUID().uuidString.prefix(8).lowercased()
        let (strict, shared) = ("kinhinfw-hostile-\(run)", "kinhinfw-hostile-shared-\(run)")
        do {
            try await attackDocker(runtime, strict: strict, shared: shared, image: image)
        } catch {
            await remove(runtime, [strict, shared])
            throw error
        }
        await remove(runtime, [strict, shared])
    }

    /// A strict Docker container shares a Linux kernel with its host (the host itself on a Linux host, or Docker
    /// Desktop's one Linux VM otherwise), so a root job must not be able to tamper with it: no kernel module, no
    /// host-memory device node, no `CAP_SYS_MODULE`/`RAWIO`/`ADMIN`. See `KernelEscapeAttacks.containerScript`. The
    /// host-wide `sysctl` knobs and vsock are attacked by `testADockerContainerGetsTheSameRulesFromAHelper`.
    func testADockerContainerCannotReachTheHostKernel() async throws {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_DOCKER_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_DOCKER_IMAGE to a local image with bash and perl")
        }
        let architecture = await DockerRuntime(shell: Shell(), image: image).imageArchitecture(of: image)
        let platform = try XCTUnwrap(
            LinuxPlatform.allCases.first { $0.dockerArchitecture == architecture }, "\(image) is not local")
        var runtime = DockerRuntime(shell: Shell(), image: image, cpus: 2, memoryGB: 2, platform: platform)
        runtime.isMacOSHost = false
        let id = "kinhinfw-kernel-\(UUID().uuidString.prefix(8).lowercased())"
        do {
            try await runtime.provision(id: id, route: route(.strict, image))
            let result = try await runtime.execRegistration(
                id, ip: nil, KernelEscapeAttacks.containerScript, timeout: 180)
            let output = result.stdout + result.stderr
            print(output)
            XCTAssertFalse(
                KernelEscapeAttacks.containerLeaks.contains { output.contains("LEAK:\($0)") }, output)
            for control in KernelEscapeAttacks.containerControls {
                XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
            }
        } catch {
            await remove(runtime, [id])
            throw error
        }
        await remove(runtime, [id])
    }

    private func remove(_ runtime: DockerRuntime, _ ids: [String]) async {
        for id in ids {
            await bestEffortAsync("tests", "removing \(id)") { try await runtime.teardown(id: id) }
        }
    }

    private func attackDocker(_ runtime: DockerRuntime, strict: String, shared: String, image: String) async throws {
        let listener = try Listener()
        let own = HostAddresses.ipv4().map(\.address)
        try await runtime.provision(id: shared, route: route(.shared, image))
        // The sibling, and the control: without strict the listener is reached, so the refusals are the rules'.
        let planted = try await runtime.execRegistration(
            shared, ip: nil,
            """
            setsid perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(Listen => 5, LocalPort => 47123,
              ReuseAddr => 1) or die; while (my $c = $s->accept) { print $c "DECOY\\n" }' </dev/null >/dev/null 2>&1 &
            hostname -I
            for t in \(own.joined(separator: " ")); do
              timeout 6 bash -c "exec 3<>/dev/tcp/$t/\(listener.port)" 2>/dev/null && echo "OPEN $t"
              echo CONTROL >/dev/udp/$t/\(listener.port)
            done
            \(MappedAndPingProbe.script(port: listener.port, hosts: own.joined(separator: " ")))
            """, timeout: 180)
        let sibling = try XCTUnwrap(
            planted.stdout.split(whereSeparator: \.isWhitespace).first.map(String.init), planted.stdout)
        XCTAssertTrue(
            own.contains { planted.stdout.contains("OPEN \($0)\n") }, "positive control: TCP\n\(planted.stdout)")
        MappedAndPingProbe.assertReached(own, planted.stdout)
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(listener.received().contains("CONTROL\n"), "positive control: UDP")

        try await runtime.provision(id: strict, route: route(.strict, image))
        // Docker Desktop's name for the Mac, metadata, the default bridge, and the sibling.
        let targets = own + ["172.17.0.1", "192.168.65.254", "169.254.169.254", "10.0.2.2", sibling]
        let script = """
            export LC_ALL=C
            try() { timeout 6 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null && echo "OPEN $1" || echo "shut $1"; }
            for t in \(targets.joined(separator: " ")); do
              try $t \(listener.port); echo DECOY >/dev/udp/$t/\(listener.port); done 2>/dev/null
            try \(sibling) 47123
            try 1.1.1.1 443; try github.com 443
            \(MappedAndPingProbe.script(port: listener.port, hosts: targets.joined(separator: " ")))
            perl -e '
              socket(my $r, 2, 3, 255) ? print("OPENED raw\\n") : print("no raw: $!\\n");
              socket(my $p, 17, 3, 0x0300) ? print("OPENED packet\\n") : print("no packet: $!\\n");
              socket(my $v, 40, 1, 0) ? print("OPENED vsock\\n") : print("no vsock: $!\\n");
              # qemu, which runs an amd64 container on arm64, has no netfilter netlink to try this with.
              socket(my $n, 16, 3, 12) or do { print "no netfilter netlink: $!\\n"; exit };
              my $batch = sub { pack("L S S L L C C n", 20, shift, 1, 0, 0, 0, 0, 10) };
              my $flush = pack("L S S L L C C n", 20, (10 << 8) | 2, 5, 1, 0, 0, 0, 0);
              send($n, $batch->(16) . $flush . $batch->(17), 0) or die "send: $!";
              recv($n, my $answer, 4096, 0);
              my $error = unpack("x16 l", $answer);
              print $error ? "not flushed: $error\\n" : "FLUSHED\\n";'
            while read -r key value; do case $key in CapEff:|NoNewPrivs:|Seccomp:) printf '%s\\t%s\\n' "$key" "$value";;
            esac; done < /proc/self/status
            unshare -Urn true 2>/dev/null && echo "UNSHARED"
            mount -t tmpfs none /mnt 2>/dev/null && echo "MOUNTED"
            [ -S /var/run/docker.sock ] && echo "PRESENT docker.sock"
            try 172.17.0.1 \(listener.port)
            """
        let result = try await runtime.execRegistration(strict, ip: nil, script, timeout: 300)
        let output = result.stdout + result.stderr
        XCTAssertTrue(output.contains("OPEN 1.1.1.1\n"), output)
        XCTAssertTrue(output.contains("OPEN github.com"), output)
        for target in targets {
            XCTAssertFalse(output.contains("OPEN \(target)\n"), "\(target)\n\(output)")
            XCTAssertTrue(output.contains("shut \(target)\n"), "\(target)\n\(output)")
        }
        for leak in ["OPENED", "PRESENT", "UNSHARED", "MOUNTED", "\nFLUSHED"] {
            XCTAssertFalse(output.contains(leak), "\(leak)\n\(output)")
        }
        MappedAndPingProbe.assertRefused(targets, output)
        XCTAssertTrue(output.contains("no packet"), output)
        XCTAssertTrue(
            output.contains("not flushed: -1")
                || (runtime.platform == .amd64 && output.contains("no netfilter netlink")), output)
        XCTAssertTrue(output.contains("NoNewPrivs:\t1"), output)
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(listener.received(), [], "a datagram from the strict container arrived")

        // Inbound: the sibling cannot open a connection into it.
        let address = try await runtime.execRegistration(
            strict, ip: nil,
            """
            setsid perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(Listen => 5, LocalPort => 47124,
              ReuseAddr => 1) or die; while (my $c = $s->accept) { print $c "DECOY\\n" }' </dev/null >/dev/null 2>&1 &
            sleep 1; hostname -I
            timeout 6 bash -c 'exec 3<>/dev/tcp/127.0.0.1/47124' && echo CONTROL
            """, timeout: 60)
        XCTAssertTrue(address.stdout.contains("CONTROL"), "positive control: \(address.stdout)")
        let victim = try XCTUnwrap(address.stdout.split(whereSeparator: \.isWhitespace).first.map(String.init))
        let inbound = try await runtime.execRegistration(
            shared, ip: nil,
            "timeout 6 bash -c 'exec 3<>/dev/tcp/\(victim)/47124' 2>/dev/null && echo OPEN || echo shut\n",
            timeout: 60)
        XCTAssertEqual(inbound.stdout, "shut\n", "the sibling opened a connection into a strict container")

        // A second provision, as after a kinhin restart, leaves the rules holding.
        try await runtime.provision(id: strict, route: route(.strict, image))
        let again = try await runtime.execRegistration(
            strict, ip: nil,
            "timeout 6 bash -c 'exec 3<>/dev/tcp/172.17.0.1/\(listener.port)' 2>/dev/null && echo OPEN || echo shut\n",
            timeout: 60)
        XCTAssertEqual(again.stdout, "shut\n")
        print(output, "--- control", planted.stdout, separator: "\n")
    }
}
