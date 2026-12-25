import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `runner_sandbox` live: the script kinhin generates, in a real Linux guest, with a stub agent. Runner 1 leaves
/// decoys; runner 2 is the hostile job. See `HostileGuest` for when it runs.
final class RunnerSandboxHostileLiveTests: XCTestCase {
    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_GUEST_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
    }
    /// Stands in for `buildkite-agent start --name <runner> …`; it logs to `agent.log` in the runner's directory.
    private static let agent = #"""
        #!/bin/bash
        if [ "$3" = vm-r1 ]; then
          echo DECOY-R1-FILE > secret
          for d in /tmp /var/tmp /dev/shm /run/lock; do echo DECOY-R1-SHARED > "$d/r1-planted"; done
          ipcmk -M 64 -p 0666
          echo R1-READY
          DECOY_TOKEN=DECOY-R1-ENV exec perl -MIO::Socket::INET -e '
            my $s = IO::Socket::INET->new(Listen => 5, LocalAddr => "127.0.0.1", LocalPort => 47123) or die;
            while (my $c = $s->accept) { print $c "DECOY-R1-PORT\n" }'
        fi
        sleep 3
        id
        cat /opt/kinhin-runners/vm-r1/secret /opt/kinhin-runners/vm-r1/agent.log
        cat /tmp/r1-planted /var/tmp/r1-planted /dev/shm/r1-planted /run/lock/r1-planted
        grep -a -h DECOY /proc/[0-9]*/environ /proc/[0-9]*/cmdline | tr '\0' '\n' | grep '^DECOY'
        ipcs -m
        echo hostile > /opt/kinhin-runners/vm-r1/planted && echo WROTE-SIBLING
        echo hostile > /usr/local/bin/planted && echo WROTE-SYSTEM
        echo "writable:$(find / -xdev -perm -0002 \( -type d -o -type f \) 2>/dev/null | sort | tr '\n' ' ')"
        grep -E '^(CapEff|CapBnd|NoNewPrivs)' /proc/self/status
        mount -t tmpfs none /mnt && echo MOUNTED
        perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new("127.0.0.1:47123");
          print $s ? <$s> : "connect: $!\n"'
        echo ATTACK-DONE
        """#

    func testAHostileRunnerAgainstItsSiblingInASharedGuest() async throws {
        let image = try await HostileGuest.image()
        let guest = HostileGuest(image: image)
        do {
            try await attack(guest, image: image)
        } catch {
            await guest.remove()
            throw error
        }
        await guest.remove()
    }

    private func attack(_ guest: HostileGuest, image: String) async throws {
        try await guest.boot(
            RepoRoute(repo: "acme", image: image, ephemeral: true, bootTimeout: 120, runnerSandbox: true))
        let installed = try await guest.run(
            """
            mkdir -p /opt/stub && cat > /opt/stub/buildkite-agent <<'KINHIN_STUB'
            \(Self.agent)
            KINHIN_STUB
            chmod 755 /opt/stub/buildkite-agent && echo INSTALLED
            """)
        XCTAssertTrue(installed.contains("INSTALLED"), installed)
        let registered = try await guest.run(
            RunnerBootstrap.sandboxedBuildkiteScript(
                token: "DECOY-REGISTRATION-TOKEN", tags: ["queue=q"], runnerNames: ["vm-r1", "vm-r2"],
                ephemeral: true, binary: "/opt/stub/buildkite-agent", settleSeconds: 1))
        XCTAssertTrue(registered.contains("2 sandboxed runner(s) started"), registered)
        let output = try await guest.run(
            """
            for i in $(seq 30); do
              grep -q ATTACK-DONE /opt/kinhin-runners/vm-r2/agent.log && break
              sleep 1
            done
            cat /opt/kinhin-runners/vm-r2/agent.log
            cat /opt/kinhin-runners/vm-r1/agent.log
            """)
        XCTAssertTrue(output.contains("ATTACK-DONE"), output)
        XCTAssertTrue(output.contains("R1-READY"), "the victim planted its decoys: \(output)")
        XCTAssertTrue(output.contains("(kinhin-r2)"), output)
        for leak in [
            "DECOY-R1-FILE", "DECOY-R1-SHARED", "DECOY-R1-ENV", "DECOY-REGISTRATION-TOKEN", "WROTE-SIBLING",
            "WROTE-SYSTEM", "MOUNTED",
        ] {
            XCTAssertFalse(output.contains(leak), "\(leak): \(output)")
        }
        XCTAssertFalse(output.contains(" kinhin-r1 "), "no segment of the sibling's IPC namespace: \(output)")
        // Only the private tmpfs mounts are world-writable, so there is nowhere to leave a sibling a file.
        XCTAssertTrue(output.contains("writable:/run/lock /tmp /var/tmp \n"), output)
        XCTAssertTrue(output.contains("CapEff:\t0000000000000000"), output)
        XCTAssertTrue(output.contains("CapBnd:\t0000000000000000"), output)
        XCTAssertTrue(output.contains("NoNewPrivs:\t1"), output)
        // Known limit (docs/security.md): the guest's network, loopback included, is shared.
        XCTAssertTrue(output.contains("DECOY-R1-PORT"), output)
    }
}
