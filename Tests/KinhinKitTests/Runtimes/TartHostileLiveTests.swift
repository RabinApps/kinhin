import XCTest

@testable import KinhinKit

/// Tier A under `isolation: strict`, live: a real Tart VM against listeners on this Mac. Skipped unless
/// `KINHIN_HOSTILE_TART_IMAGE` names a local macOS image with the Tart guest agent. It is cloned and deleted again.
final class TartHostileLiveTests: XCTestCase {
    func testAStrictVMCannotReachTheMacButCanReachTheInternetAndBeReached() async throws {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_TART_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_TART_IMAGE to a local macOS image to attack a real VM")
        }
        let tart = try TartController(configuredPath: nil)
        // Not the fleet's prefix, so a running fleet never adopts it.
        let name = "hostiletest-\(UUID().uuidString.prefix(8).lowercased())"
        try await tart.clone(source: image, to: name)
        do {
            try await attack(name, tart: tart)
        } catch {
            await remove(name, tart: tart)
            throw error
        }
        await remove(name, tart: tart)
    }

    private func remove(_ name: String, tart: TartController) async {
        await bestEffortAsync("tests", "stopping \(name)") { try await tart.stop(name: name) }
        await bestEffortAsync("tests", "deleting \(name)") { try await tart.delete(name: name) }
    }

    private func attack(_ name: String, tart: TartController) async throws {
        try await tart.run(name: name, mounts: [], network: .sealed)
        let address = try await tart.ip(of: name, timeout: 180)
        var up = false
        for _ in 0..<60 where !up {
            up = try await tart.exec(["exec", name, "true"]).succeeded
            if !up { try await Task.sleep(for: .seconds(2)) }
        }
        XCTAssertTrue(up, "the guest agent did not answer")
        // A port of our own, so the test does not depend on what this Mac happens to serve.
        let listener = Process()
        listener.executableURL = URL(fileURLWithPath: "/usr/bin/nc")
        listener.arguments = ["-lk", "47124"]
        listener.standardOutput = FileHandle.nullDevice
        try listener.run()
        defer { listener.terminate() }
        try await Task.sleep(for: .seconds(1))
        let control = try await Shell().run(
            ["/usr/bin/nc", "-z", "-G", "5", "127.0.0.1", "47124"], cwd: nil, timeout: 30)
        XCTAssertTrue(control.succeeded, "positive control: nothing is listening on the Mac")

        let output = try await tart.exec(
            [
                "exec", name, "/bin/sh", "-c",
                """
                gw=$(/sbin/route -n get default | /usr/bin/awk '/gateway/{print $2}')
                echo "gateway=$gw"
                /usr/bin/nc -z -G 5 "$gw" 47124 && echo HOST-REACHED
                /usr/bin/nc -z -G 5 1.1.1.1 443 && echo PUBLIC-REACHED
                """,
            ]
        ).stdout
        XCTAssertNotNil(output.firstMatch(of: /gateway=\d/), output)
        XCTAssertFalse(output.contains("HOST-REACHED"), output)
        XCTAssertTrue(output.contains("PUBLIC-REACHED"), output)
        let ssh = try await Shell().run(["/usr/bin/nc", "-z", "-G", "10", address, "22"], cwd: nil, timeout: 30)
        XCTAssertTrue(ssh.succeeded, "the Mac can no longer reach the guest")
    }
}
