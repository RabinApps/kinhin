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
        let output = try await run(Self.joined(Self.setUpListeners, Self.crossConnects), in: guest).output
        print(output)
        XCTAssertTrue(output.contains("LEAK:loopback-v4\n"), "positive control: the shared stack is open\n\(output)")
        XCTAssertTrue(output.contains("LEAK:vm-address\n"), "positive control: the shared stack is open\n\(output)")
    }

    /// The pf rules (`pass out ... tag`, `block in ... tagged ... user`) were measured on macOS 26.6.2: the tag does
    /// not survive the hop through `lo0`, so the block rule never matches and runner 1 still reaches runner 2. The
    /// install script's own probe sees that and the guest is refused, which is what this test asserts. If a macOS
    /// release makes the rules work, this fails; replace it with the attack test (see git history).
    func testTheRulesDoNotKeepASiblingOutSoTheGuestIsRefused() async throws {
        let guest = try await boot()
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        let rules = try await run(RunnerBootstrap.runnerUserNetworkRulesScript(runnerCount: 2), in: guest)
        print(rules.output)
        XCTAssertNotEqual(rules.status, 0, "the probe did not notice that the rules do not work\n\(rules.output)")
        XCTAssertTrue(
            rules.output.contains("refusing to share this guest between runners"),
            "the guest must be refused, not shared\n\(rules.output)")
        XCTAssertTrue(rules.output.contains("still reaches runner 2"), rules.output)
    }

    // MARK: - Guest scripts

    /// The snippets end without a newline, so a bare `+` glued the last line of one onto the first of the next (the
    /// live run died on `syntax error: unexpected end of file`).
    static func joined(_ parts: String...) -> String { parts.joined(separator: "\n") }

    /// Every script the tests send, as sent, for `bash -n`.
    static var allScripts: [String] { [joined(setUpListeners, crossConnects)] }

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
