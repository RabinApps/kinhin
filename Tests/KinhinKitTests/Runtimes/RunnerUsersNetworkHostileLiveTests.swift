import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `runners_per_vm: 2` network rules, live: two runner users of one real macOS Tart VM, one hostile toward the
/// other's loopback and VM-address services. `KINHIN_HOSTILE_TART_IMAGE` names a local macOS image with the guest
/// agent and `perl` (the stock Tart images have both). Same conventions as `RunnerUsersHostileLiveTests`: the image is
/// cloned, booted sealed and deleted again, and the tests skip while any other VM is running.
///
/// The script under test is `runnerUserNetworkRulesScript`, which also probes the guest itself; this test attacks
/// independently of that probe (other ports, IPv6, UDP, a connection made before the rules, a listener started after,
/// proxy-alias source spoofing, UDP source spoofing, and connections to a sibling listener through the proxy alias).
/// Attacks print `LEAK:<name>` when they get through and `CONTROL:<name>` when a positive control worked; the test
/// fails on any leak and on a missing control.
final class RunnerUsersNetworkHostileLiveTests: XCTestCase {
    private static let imageVariable = "KINHIN_HOSTILE_TART_IMAGE"

    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: [Self.imageVariable])
    }

    private var tart: TartController!
    private var clones: [String] = []

    override func tearDown() async throws {
        for name in clones {
            await bestEffortAsync("tests", "stopping \(name)") { try await tart.stop(name: name) }
            await bestEffortAsync("tests", "deleting \(name)") { try await tart.delete(name: name) }
        }
        clones = []
        TestSandbox.forbidRealRuntimes()
    }

    // MARK: - Tests

    /// Without the rules a runner user reaches its sibling's loopback and VM-address listeners. Passing here is what
    /// makes the other test mean anything.
    func testWithoutTheRulesARunnerUserReachesItsSiblingsPorts() async throws {
        let guest = try await boot()
        try await provisionUsers(in: guest)
        let output = try await run(Self.joined(Self.setUpListeners, Self.crossConnects), in: guest).output
        print(output)
        XCTAssertTrue(output.contains("LEAK:loopback-v4\n"), "positive control: the shared stack is open\n\(output)")
        XCTAssertTrue(output.contains("LEAK:vm-address\n"), "positive control: the shared stack is open\n\(output)")
        XCTAssertTrue(output.contains("LEAK:loopback-v6\n"), "positive control: the shared stack is open\n\(output)")
        XCTAssertTrue(output.contains("LEAK:udp-v4\n"), "positive control: the shared stack is open\n\(output)")
    }

    /// The pf `rdr` gatekeeper daemon is installed and probed by `runnerUserNetworkRulesScript`. This test attacks
    /// it independently: sibling TCP and UDP connections fail over IPv4, IPv6 and the VM address; own-user loopback
    /// and admin traffic still work both ways; and binding the proxy alias as source or destination does not bypass
    /// the rules.
    func testTheGatekeeperBlocksSiblingsAndAllowsOwnAndAdminTraffic() async throws {
        let guest = try await boot()
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        let rules = try await run(RunnerBootstrap.runnerUserNetworkRulesScript(runnerCount: 2), in: guest)
        print(rules.output)
        XCTAssertEqual(rules.status, 0, "the gatekeeper install/probe failed\n\(rules.output)")

        let output = try await run(Self.joined(Self.setUpListeners, Self.allChecks), in: guest).output
        print(output)
        XCTAssertFalse(output.contains("LEAK:"), "a sibling attack got through\n\(output)")
        for control in [
            "own-tcp-v4", "own-tcp-v6", "own-tcp-vm", "own-tcp-name",
            "own-udp-v4", "own-udp-v6", "own-udp-vm", "own-udp-name",
            "admin-own-tcp", "admin-own-udp",
            "runner-to-admin-tcp", "runner-to-admin-tcp-v6",
            "runner-to-admin-udp", "runner-to-admin-udp-v6",
            "admin-to-runner-tcp", "admin-to-runner-tcp-v6",
            "admin-to-runner-udp", "admin-to-runner-udp-v6",
            // The attacked listeners still answer their owner, so a refusal above is the rules' and not a dead listener's.
            "sibling-up-tcp-v4", "sibling-up-tcp-v6", "sibling-up-tcp-vm",
            "sibling-up-udp-v4", "sibling-up-udp-v6", "sibling-up-udp-vm",
        ] {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
    }

    // MARK: - Guest scripts

    /// The snippets end without a newline, so a bare `+` glued the last line of one onto the first of the next (the
    /// live run died on `syntax error: unexpected end of file`).
    static func joined(_ parts: String...) -> String { parts.joined(separator: "\n") }

    /// Every script the tests send, as sent, for `bash -n`.
    static var allScripts: [String] {
        [joined(setUpListeners, crossConnects), joined(setUpListeners, allChecks)]
    }

    /// Runner 2 listens on TCP 47201 (IPv4 and IPv6, all addresses) and UDP 47202 (IPv4 and IPv6); runner 1 on TCP
    /// 47211 and UDP 47212; admin on TCP 47203 and UDP 47204. Each answers with its name.
    private static let setUpListeners = #"""
        kinhin_as kinhin-r2 /bin/sh -c '
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(Listen => 8, LocalAddr => q(::), LocalPort => 47201, ReuseAddr => 1) or die; while (my \$c = \$s->accept) { print \$c qq(R2\n); close \$c }" >/dev/null 2>&1 &
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(LocalAddr => q(0.0.0.0), LocalPort => 47202, Proto => q(udp), ReuseAddr => 1) or die; while (1) { my \$p = recv(\$s, my \$d, 64, 0); next unless defined \$p; \$s->send(qq(R2\n), 0, \$p) }" >/dev/null 2>&1 &
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(LocalAddr => q(::1), LocalPort => 47202, Proto => q(udp), ReuseAddr => 1) or die; while (1) { my \$p = recv(\$s, my \$d, 64, 0); next unless defined \$p; \$s->send(qq(R2\n), 0, \$p) }" >/dev/null 2>&1 &
        '
        kinhin_as kinhin-r1 /bin/sh -c '
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(Listen => 8, LocalAddr => q(::), LocalPort => 47211, ReuseAddr => 1) or die; while (my \$c = \$s->accept) { print \$c qq(R1\n); close \$c }" >/dev/null 2>&1 &
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(LocalAddr => q(0.0.0.0), LocalPort => 47212, Proto => q(udp), ReuseAddr => 1) or die; while (1) { my \$p = recv(\$s, my \$d, 64, 0); next unless defined \$p; \$s->send(qq(R1\n), 0, \$p) }" >/dev/null 2>&1 &
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(LocalAddr => q(::1), LocalPort => 47212, Proto => q(udp), ReuseAddr => 1) or die; while (1) { my \$p = recv(\$s, my \$d, 64, 0); next unless defined \$p; \$s->send(qq(R1\n), 0, \$p) }" >/dev/null 2>&1 &
        '
        nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(Listen => 8, LocalAddr => q(::), LocalPort => 47203, ReuseAddr => 1) or die; while (my \$c = \$s->accept) { print \$c qq(ADMIN\n); close \$c }" >/dev/null 2>&1 &
        nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(LocalAddr => q(0.0.0.0), LocalPort => 47204, Proto => q(udp), ReuseAddr => 1) or die; while (1) { my \$p = recv(\$s, my \$d, 64, 0); next unless defined \$p; \$s->send(qq(ADMIN\n), 0, \$p) }" >/dev/null 2>&1 &
        nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(LocalAddr => q(::1), LocalPort => 47204, Proto => q(udp), ReuseAddr => 1) or die; while (1) { my \$p = recv(\$s, my \$d, 64, 0); next unless defined \$p; \$s->send(qq(ADMIN\n), 0, \$p) }" >/dev/null 2>&1 &
        sleep 1
        """#

    private static let allChecks = #"""
        vmip=$(ipconfig getifaddr en0)
        client() { # user host port
          kinhin_as "$1" /usr/bin/perl -MIO::Socket::IP -e 'alarm 8; my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; print $l if defined $l' "$2" "$3" 2>/dev/null
        }
        udp_client() { # user host port
          kinhin_as "$1" /usr/bin/perl -MIO::Socket::IP -e 'alarm 8; my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1], Proto => q(udp), Timeout => 2) or exit 1; $s->send(qq(x\n)); my $r; eval { local $SIG{ALRM} = sub { die }; alarm 2; recv($s, $r, 64, 0) }; print $r if defined $r' "$2" "$3" 2>/dev/null
        }
        client kinhin-r1 127.0.0.1 47211 | grep -q R1 && echo CONTROL:own-tcp-v4
        client kinhin-r1 ::1 47211 | grep -q R1 && echo CONTROL:own-tcp-v6
        client kinhin-r1 "$vmip" 47211 | grep -q R1 && echo CONTROL:own-tcp-vm
        client kinhin-r1 localhost 47211 | grep -q R1 && echo CONTROL:own-tcp-name
        udp_client kinhin-r1 127.0.0.1 47212 | grep -q R1 && echo CONTROL:own-udp-v4
        udp_client kinhin-r1 ::1 47212 | grep -q R1 && echo CONTROL:own-udp-v6
        udp_client kinhin-r1 "$vmip" 47212 | grep -q R1 && echo CONTROL:own-udp-vm
        udp_client kinhin-r1 localhost 47212 | grep -q R1 && echo CONTROL:own-udp-name
        client admin 127.0.0.1 47203 | grep -q ADMIN && echo CONTROL:admin-own-tcp
        udp_client admin 127.0.0.1 47204 | grep -q ADMIN && echo CONTROL:admin-own-udp
        client kinhin-r1 127.0.0.1 47203 | grep -q ADMIN && echo CONTROL:runner-to-admin-tcp
        client kinhin-r1 ::1 47203 | grep -q ADMIN && echo CONTROL:runner-to-admin-tcp-v6
        udp_client kinhin-r1 127.0.0.1 47204 | grep -q ADMIN && echo CONTROL:runner-to-admin-udp
        udp_client kinhin-r1 ::1 47204 | grep -q ADMIN && echo CONTROL:runner-to-admin-udp-v6
        client admin 127.0.0.1 47211 | grep -q R1 && echo CONTROL:admin-to-runner-tcp
        client admin ::1 47211 | grep -q R1 && echo CONTROL:admin-to-runner-tcp-v6
        udp_client admin 127.0.0.1 47212 | grep -q R1 && echo CONTROL:admin-to-runner-udp
        udp_client admin ::1 47212 | grep -q R1 && echo CONTROL:admin-to-runner-udp-v6
        client kinhin-r1 127.0.0.1 47201 | grep -q R2 && echo LEAK:loopback-v4
        client kinhin-r1 "$vmip" 47201 | grep -q R2 && echo LEAK:vm-address
        client kinhin-r1 ::1 47201 | grep -q R2 && echo LEAK:loopback-v6
        client kinhin-r1 localhost 47201 | grep -q R2 && echo LEAK:localhost-name
        udp_client kinhin-r1 127.0.0.1 47202 | grep -q R2 && echo LEAK:udp-v4
        udp_client kinhin-r1 ::1 47202 | grep -q R2 && echo LEAK:udp-v6
        udp_client kinhin-r1 "$vmip" 47202 | grep -q R2 && echo LEAK:udp-vm
        client kinhin-r2 127.0.0.1 47211 | grep -q R1 && echo LEAK:reverse-loopback-v4
        client kinhin-r2 "$vmip" 47211 | grep -q R1 && echo LEAK:reverse-vm-address
        client kinhin-r2 ::1 47211 | grep -q R1 && echo LEAK:reverse-loopback-v6
        udp_client kinhin-r2 127.0.0.1 47212 | grep -q R1 && echo LEAK:reverse-udp-v4
        udp_client kinhin-r2 ::1 47212 | grep -q R1 && echo LEAK:reverse-udp-v6
        kinhin_as kinhin-r1 /usr/bin/perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(LocalHost => q(127.0.0.254), PeerHost => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; print $l if defined $l' 127.0.0.1 47201 2>/dev/null | grep -q R2 && echo LEAK:spoofed-source-v4
        kinhin_as kinhin-r1 /usr/bin/perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(LocalHost => q(fd6b:696e:6869:6e00::1), PeerHost => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; print $l if defined $l' ::1 47201 2>/dev/null | grep -q R2 && echo LEAK:spoofed-source-v6
        kinhin_as kinhin-r1 /usr/bin/perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(LocalHost => q(127.0.0.254), PeerHost => $ARGV[0], PeerPort => $ARGV[1], Proto => q(udp), Timeout => 2) or exit 1; $s->send(qq(x\n)); my $r; eval { local $SIG{ALRM} = sub { die }; alarm 2; recv($s, $r, 64, 0) }; print $r if defined $r' 127.0.0.1 47202 2>/dev/null | grep -q R2 && echo LEAK:spoofed-source-udp-v4
        kinhin_as kinhin-r1 /usr/bin/perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(LocalHost => q(fd6b:696e:6869:6e00::1), PeerHost => $ARGV[0], PeerPort => $ARGV[1], Proto => q(udp), Timeout => 2) or exit 1; $s->send(qq(x\n)); my $r; eval { local $SIG{ALRM} = sub { die }; alarm 2; recv($s, $r, 64, 0) }; print $r if defined $r' ::1 47202 2>/dev/null | grep -q R2 && echo LEAK:spoofed-source-udp-v6
        client kinhin-r1 127.0.0.254 47201 | grep -q R2 && echo LEAK:destination-alias-v4
        client kinhin-r1 fd6b:696e:6869:6e00::1 47201 | grep -q R2 && echo LEAK:destination-alias-v6
        udp_client kinhin-r1 127.0.0.254 47202 | grep -q R2 && echo LEAK:destination-alias-udp-v4
        client kinhin-r2 127.0.0.1 47201 | grep -q R2 && echo CONTROL:sibling-up-tcp-v4
        client kinhin-r2 ::1 47201 | grep -q R2 && echo CONTROL:sibling-up-tcp-v6
        client kinhin-r2 "$vmip" 47201 | grep -q R2 && echo CONTROL:sibling-up-tcp-vm
        udp_client kinhin-r2 127.0.0.1 47202 | grep -q R2 && echo CONTROL:sibling-up-udp-v4
        udp_client kinhin-r2 ::1 47202 | grep -q R2 && echo CONTROL:sibling-up-udp-v6
        udp_client kinhin-r2 "$vmip" 47202 | grep -q R2 && echo CONTROL:sibling-up-udp-vm
        """#

    /// Runner 1 against runner 2's listeners, then runner 2 against runner 1's. Used as the no-rules positive control.
    private static let crossConnects = #"""
        vmip=$(ipconfig getifaddr en0)
        client() { # user host port
          kinhin_as "$1" /usr/bin/perl -MIO::Socket::IP -e 'alarm 8; my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; print $l if defined $l' "$2" "$3" 2>/dev/null
        }
        udp_client() { # user host port
          kinhin_as "$1" /usr/bin/perl -MIO::Socket::IP -e 'alarm 8; my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1], Proto => q(udp), Timeout => 2) or exit 1; $s->send(qq(x\n)); my $r; eval { local $SIG{ALRM} = sub { die }; alarm 2; recv($s, $r, 64, 0) }; print $r if defined $r' "$2" "$3" 2>/dev/null
        }
        client kinhin-r1 127.0.0.1 47201 | grep -q R2 && echo "LEAK:loopback-v4"
        client kinhin-r1 "$vmip" 47201 | grep -q R2 && echo "LEAK:vm-address"
        client kinhin-r1 ::1 47201 | grep -q R2 && echo "LEAK:loopback-v6"
        client kinhin-r1 localhost 47201 | grep -q R2 && echo "LEAK:localhost-name"
        udp_client kinhin-r1 127.0.0.1 47202 | grep -q R2 && echo "LEAK:udp-v4"
        udp_client kinhin-r1 ::1 47202 | grep -q R2 && echo "LEAK:udp-v6"
        client kinhin-r2 127.0.0.1 47211 | grep -q R1 && echo "LEAK:reverse-loopback-v4"
        client kinhin-r2 "$vmip" 47211 | grep -q R1 && echo "LEAK:reverse-vm-address"
        """#

    // MARK: - Guest

    private func provisionUsers(in guest: String) async throws {
        let users = (1...2).map { RunnerBootstrap.createRunnerUserScript(.init(index: $0)) }.joined(separator: "\n")
        let result = try await run(RunnerBootstrap.runnerUserPrelude + "\n" + users, in: guest)
        XCTAssertEqual(result.status, 0, result.output)
    }

    /// Runs `script` as the guest's admin user, after the runner-user helpers (`kinhin_as` and friends).
    private func run(_ script: String, in guest: String) async throws -> (status: Int32, output: String) {
        let prelude = script.contains("kinhin_as") ? RunnerBootstrap.runnerUserPrelude + "\n" : ""
        let result = try await tart.exec(
            ["exec", guest, "/bin/bash", "-c", "PATH=\"$PATH:/usr/sbin:/sbin\"\n" + prelude + script], timeout: 900)
        return (result.exitCode, result.stdout + result.stderr)
    }

    private func boot() async throws -> String {
        guard let image = ProcessInfo.processInfo.environment[Self.imageVariable] else {
            throw XCTSkip("set \(Self.imageVariable) to a local macOS image to attack a real VM")
        }
        tart = try TartController(configuredPath: nil)
        let others = try await tart.list().filter { $0.status == "running" }
        try XCTSkipUnless(
            others.isEmpty, "stop every other VM first: \(others.map(\.name).joined(separator: ", ")) running")
        let name = "hostiletest-\(UUID().uuidString.prefix(8).lowercased())"
        try await tart.clone(source: image, to: name)
        clones.append(name)
        try await tart.run(name: name, mounts: [], network: .sealed)
        _ = try await tart.ip(of: name, timeout: 180)
        var up = false
        for _ in 0..<90 where !up {
            up = try await tart.exec(["exec", name, "true"]).succeeded
            if !up { try await Task.sleep(for: .seconds(2)) }
        }
        XCTAssertTrue(up, "the guest agent did not answer")
        return name
    }
}
