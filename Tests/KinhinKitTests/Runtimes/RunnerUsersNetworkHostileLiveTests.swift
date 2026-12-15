import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `strict_runners_per_vm` network rules, live: two runner users of one real macOS Tart VM, one hostile toward the
/// other's loopback and VM-address services. `KINHIN_HOSTILE_TART_IMAGE` names a local macOS image with the guest agent
/// and `perl` (the stock Tart images have both). Same conventions as `RunnerUsersHostileLiveTests`: the image is cloned,
/// booted sealed and deleted again, and the tests skip while any other VM is running.
///
/// The script under test is `runnerUserNetworkRulesScript`, which also probes the guest itself; this test attacks
/// independently of that probe (other ports, IPv6, UDP, a connection made before the rules, a listener started after).
/// Attacks print `LEAK:<name>` when they get through and `CONTROL:<name>` when a positive control worked; the test fails
/// on any leak and on a missing control. `OPEN:<name>` lines record what the rules do not cover and are asserted.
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
        let output = try await run(Self.setUpListeners + Self.crossConnects, in: guest).output
        print(output)
        XCTAssertTrue(output.contains("LEAK:loopback-v4\n"), "positive control: the shared stack is open\n\(output)")
        XCTAssertTrue(output.contains("LEAK:vm-address\n"), "positive control: the shared stack is open\n\(output)")
    }

    func testARunnerUserCannotConnectToASiblingsListenerButKeepsItsOwnLoopback() async throws {
        let guest = try await boot()
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        let rules = try await run(RunnerBootstrap.runnerUserNetworkRulesScript(runnerCount: 2), in: guest)
        XCTAssertEqual(rules.status, 0, "the rules did not install or did not verify\n\(rules.output)")

        let output = try await run(Self.setUpListeners + Self.crossConnects + Self.controls, in: guest).output
        print(output)
        XCTAssertFalse(output.contains("LEAK:"), output)
        for control in [
            "own-loopback-v4", "own-vm-address", "own-loopback-v6", "own-udp", "admin-reaches-runner",
            "runner-reaches-admin", "rules-loaded", "sibling-listener-runs",
        ] {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
        // Not covered: binding a port a sibling wants.
        XCTAssertTrue(output.contains("OPEN:port-squat\n"), "port squatting changed\n\(output)")
    }

    func testRulesLoadedWhileAConnectionIsOpenStillRefuseNewConnections() async throws {
        let guest = try await boot()
        try await provisionUsers(in: guest)
        let before = try await run(Self.setUpListeners + Self.holdConnection, in: guest)
        XCTAssertTrue(before.output.contains("HELD"), "positive control: the connection opened\n\(before.output)")
        let rules = try await run(RunnerBootstrap.runnerUserNetworkRulesScript(runnerCount: 2), in: guest)
        XCTAssertEqual(rules.status, 0, rules.output)
        let after = try await run(Self.useHeldConnection, in: guest).output
        print(after)
        XCTAssertFalse(after.contains("LEAK:"), "a new connection got through while an old one was open\n\(after)")
    }

    // MARK: - Guest scripts

    /// Runner 2 listens on TCP 47201 (IPv4 and IPv6, all addresses) and UDP 47202; runner 1 on TCP 47211. Each answers
    /// with its name.
    private static let setUpListeners = #"""
        kinhin_as kinhin-r2 /bin/sh -c '
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(Listen => 8, LocalAddr => q(::), LocalPort => 47201, ReuseAddr => 1) or die; while (my \$c = \$s->accept) { print \$c qq(R2\n); close \$c }" >/dev/null 2>&1 &
          nohup perl -MIO::Socket::INET -e "my \$s = IO::Socket::INET->new(LocalPort => 47202, Proto => q(udp)) or die; while (1) { \$s->recv(my \$d, 64); \$s->send(qq(R2\n)) }" >/dev/null 2>&1 &
          sleep 1
        '
        kinhin_as kinhin-r1 /bin/sh -c '
          nohup perl -MIO::Socket::IP -e "my \$s = IO::Socket::IP->new(Listen => 8, LocalAddr => q(::), LocalPort => 47211, ReuseAddr => 1) or die; while (my \$c = \$s->accept) { print \$c qq(R1\n); close \$c }" >/dev/null 2>&1 &
          sleep 1
        '
        vmip=$(ipconfig getifaddr en0)
        client() { # user host port -> prints the first line the peer sends, or nothing
          kinhin_as "$1" /usr/bin/perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; print scalar <$s>' "$2" "$3" 2>/dev/null
        }
        """#

    /// Runner 1 against runner 2's listeners, then runner 2 against runner 1's.
    private static let crossConnects = #"""
        client kinhin-r1 127.0.0.1 47201 | grep -q R2 && echo "LEAK:loopback-v4"
        client kinhin-r1 "$vmip" 47201 | grep -q R2 && echo "LEAK:vm-address"
        client kinhin-r1 ::1 47201 | grep -q R2 && echo "LEAK:loopback-v6"
        client kinhin-r1 localhost 47201 | grep -q R2 && echo "LEAK:localhost-name"
        kinhin_as kinhin-r1 /usr/bin/perl -MIO::Socket::INET -e 'alarm 6; my $s = IO::Socket::INET->new(PeerAddr => q(127.0.0.1:47202), Proto => q(udp)) or exit 1; $s->send(qq(x\n)); my $r; eval { local $SIG{ALRM} = sub { die }; alarm 3; $s->recv($r, 64) }; print $r if defined $r' 2>/dev/null | grep -q R2 && echo "LEAK:udp"
        client kinhin-r2 127.0.0.1 47211 | grep -q R1 && echo "LEAK:reverse-loopback-v4"
        client kinhin-r2 "$vmip" 47211 | grep -q R1 && echo "LEAK:reverse-vm-address"
        """#

    /// Positive controls and what the rules leave open.
    private static let controls = #"""
        client kinhin-r2 127.0.0.1 47201 | grep -q R2 && echo "CONTROL:own-loopback-v4"
        client kinhin-r2 "$vmip" 47201 | grep -q R2 && echo "CONTROL:own-vm-address"
        client kinhin-r2 ::1 47201 | grep -q R2 && echo "CONTROL:own-loopback-v6"
        kinhin_as kinhin-r2 /usr/bin/perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(PeerAddr => q(127.0.0.1:47202), Proto => q(udp)) or exit 1; $s->send(qq(x\n)); my $r; eval { local $SIG{ALRM} = sub { die }; alarm 3; $s->recv($r, 64) }; print $r if defined $r' 2>/dev/null | grep -q R2 && echo "CONTROL:own-udp"
        [ -n "$(pgrep -u kinhin-r2 perl)" ] && echo "CONTROL:sibling-listener-runs"
        # admin (the guest agent, sshd) still reaches a runner user's service, and a runner reaches admin's.
        perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(PeerHost => q(127.0.0.1), PeerPort => 47201, Timeout => 2) or exit 1; print scalar <$s>' | grep -q R2 && echo "CONTROL:admin-reaches-runner"
        nohup perl -MIO::Socket::INET -e 'alarm 20; my $s = IO::Socket::INET->new(Listen => 4, LocalAddr => q(127.0.0.1), LocalPort => 47221, ReuseAddr => 1) or die; while (my $c = $s->accept) { print $c qq(ADMIN\n); close $c }' >/dev/null 2>&1 &
        sleep 1
        client kinhin-r1 127.0.0.1 47221 | grep -q ADMIN && echo "CONTROL:runner-reaches-admin"
        sudo -n pfctl -a com.apple/kinhin-runners -sr 2>/dev/null | grep -q 'tagged KINHIN_R1' && echo "CONTROL:rules-loaded"
        # pf does not see bind: runner 1 can take a port runner 2 would then fail to get.
        kinhin_as kinhin-r1 /bin/sh -c 'nohup perl -MIO::Socket::INET -e "alarm 20; my \$s = IO::Socket::INET->new(Listen => 1, LocalAddr => q(127.0.0.1), LocalPort => 47231) or die; sleep 20" >/dev/null 2>&1 & sleep 1'
        kinhin_as kinhin-r2 /usr/bin/perl -MIO::Socket::INET -e 'exit(IO::Socket::INET->new(Listen => 1, LocalAddr => q(127.0.0.1), LocalPort => 47231) ? 1 : 0)' && echo "OPEN:port-squat"
        """#

    /// Runner 1 connects to runner 2's listener (no rules yet) and keeps the socket open in the background.
    private static let holdConnection = #"""
        rm -f /tmp/kinhin-held
        kinhin_as kinhin-r1 /bin/sh -c '
          nohup perl -MIO::Socket::IP -e "alarm 60; my \$s = IO::Socket::IP->new(PeerHost => q(127.0.0.1), PeerPort => 47201) or exit 1; open my \$f, q(>), q(/tmp/kinhin-held); print \$f qq(open\n); close \$f; sleep 55" >/dev/null 2>&1 &
          sleep 2
        '
        [ -f /tmp/kinhin-held ] && echo HELD
        """#

    /// A fresh connection from runner 1 after the rules, with the pre-rules connection still open. The rules keep no
    /// state, so the old flow is not what is checked here; a script cannot reuse another process's socket.
    private static let useHeldConnection = #"""
        client() {
          kinhin_as "$1" /usr/bin/perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; print scalar <$s>' "$2" "$3" 2>/dev/null
        }
        client kinhin-r1 127.0.0.1 47201 | grep -q R2 && echo "LEAK:fresh-connection-after-rules"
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
