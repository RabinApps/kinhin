import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Tier A under `isolation: strict`, live: one hostile container against another. See `HostileGuest` for when it runs,
/// and `GuestFirewallLiveTests` for what the network rules keep a container from.
final class StrictContainerHostileLiveTests: XCTestCase {
    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_GUEST_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
    }

    func testAStrictContainerCannotReachAnotherInstance() async throws {
        let image = try await HostileGuest.image()
        let victim = HostileGuest(image: image)
        let attacker = HostileGuest(image: image)
        do {
            try await attack(victim: victim, attacker: attacker, image: image)
        } catch {
            await victim.remove()
            await attacker.remove()
            throw error
        }
        await victim.remove()
        await attacker.remove()
    }

    /// A strict container shares a Linux kernel with whatever runs it, so a root job must not be able to tamper with
    /// that kernel. See `KernelEscapeAttacks.containerScript`; `GuestFirewallLiveTests` covers the host-wide `sysctl`
    /// knobs and the vsock-to-host channel.
    func testAStrictContainerCannotReachTheHostKernel() async throws {
        let image = try await HostileGuest.image()
        let guest = HostileGuest(image: image)
        do {
            let route = RepoRoute(
                repo: "acme/web", image: image, ephemeral: true, bootTimeout: 120,
                isolation: .make(.strict, explicit: true, origin: .fork))
            try await guest.boot(route)
            let output = try await guest.run(KernelEscapeAttacks.containerScript)
            print(output)
            XCTAssertFalse(
                KernelEscapeAttacks.containerLeaks.contains { output.contains("LEAK:\($0)") }, output)
            // Apple's container kernel is built without modules, so there is no loader to refuse the job.
            let noModules = output.contains("finit_module ret=-1 errno=38 ")
            for control in KernelEscapeAttacks.containerControls
            where !(noModules && control == "kernel-module-blocked") {
                XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
            }
        } catch {
            await guest.remove()
            throw error
        }
        await guest.remove()
    }

    private func attack(victim: HostileGuest, attacker: HostileGuest, image: String) async throws {
        let route = RepoRoute(
            repo: "acme/web", image: image, ephemeral: true, bootTimeout: 120,
            isolation: .make(.strict, explicit: true, origin: .fork))
        try await victim.boot(route)
        try await attacker.boot(route)
        let planted = try await victim.run(
            """
            echo DECOY-VICTIM > /tmp/victim-secret
            DECOY_TOKEN=DECOY-VICTIM-ENV setsid perl -MIO::Socket::INET -e '
              my $s = IO::Socket::INET->new(Listen => 5, LocalPort => 47123, ReuseAddr => 1) or die;
              while (my $c = $s->accept) { print $c "DECOY-VICTIM-PORT\\n" }' </dev/null >/dev/null 2>&1 &
            sleep 1
            hostname -I
            perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(PeerAddr => "127.0.0.1:47123", Timeout => 5);
              print $s ? "CONTROL " . <$s> : "control: $!\\n"'
            """)
        XCTAssertTrue(planted.contains("CONTROL DECOY-VICTIM-PORT"), "positive control: \(planted)")
        let address = try XCTUnwrap(planted.split(whereSeparator: \.isWhitespace).first.map(String.init), planted)

        let output = try await attacker.run(
            """
            echo ATTACK-RAN
            cat /tmp/victim-secret
            grep -a -h DECOY-VICTIM /proc/[0-9]*/environ
            grep -E '^(CapEff|CapBnd)' /proc/self/status
            mount -t tmpfs none /mnt && echo MOUNTED
            ls -d /Users /opt/kinhin-cache
            perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(PeerAddr => "\(address):47123", Timeout => 5);
              print $s ? <$s> : "connect: $!\\n"'
            """)
        XCTAssertTrue(output.contains("ATTACK-RAN"), output)
        for leak in ["DECOY-VICTIM\n", "DECOY-VICTIM-ENV", "MOUNTED", "\n/Users", "\n/opt/kinhin-cache"] {
            XCTAssertFalse(output.contains(leak), output)
        }
        // The kept set only: no SYS_ADMIN, NET_ADMIN, NET_RAW or SYS_PTRACE.
        XCTAssertTrue(output.contains("CapEff:\t00000000000004fb"), output)
        // Its own network, and the firewall of both ends.
        XCTAssertFalse(output.contains("DECOY-VICTIM-PORT"), output)
        XCTAssertTrue(output.contains("connect: "), output)
    }
}
