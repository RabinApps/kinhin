import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The toolchain cache under `isolation: shared`, live: a guest's root does what it likes with its private copy, and
/// the seed on this Mac must not change. Runs when `KINHIN_HOSTILE_TART_LINUX_IMAGE` names a local Linux VM with the
/// Tart guest agent and passwordless `sudo`. The seed is this test's own folder, never the user's cache. It skips while
/// any other VM is running, as `TartHostileLiveTests` does.
final class TartCacheHostileLiveTests: XCTestCase {
    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_TART_LINUX_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
    }

    func testRootInAGuestCannotChangeTheSeedOfItsCache() async throws {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_TART_LINUX_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_TART_LINUX_IMAGE to a local image to attack a real VM")
        }
        let tart = try TartController(configuredPath: nil)
        let running = try await tart.list().filter { $0.status == "running" }.map(\.name)
        try XCTSkipUnless(running.isEmpty, "stop every other VM first: \(running.joined(separator: ", ")) running")

        let base = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }  // test scratch dir
        let layers = ToolchainCacheLayers(
            root: { base.appendingPathComponent("layers", isDirectory: true) },
            seed: { ToolchainCacheMount.hostDirectory(scope: $0, in: base.appendingPathComponent("cache")) })
        let seed = layers.seed("key")
        try FileManager.default.createDirectory(
            at: seed.appendingPathComponent("gradle/init.d"), withIntermediateDirectories: true)
        try Data("good\n".utf8).write(to: seed.appendingPathComponent("tool"))
        let before = try contents(of: seed)

        let name = "hostiletest-\(UUID().uuidString.prefix(8).lowercased())"
        do {
            try await attack(tart, name, image: image, seed: seed, layers: layers)
        } catch {
            await remove(tart, name)
            throw error
        }
        await remove(tart, name)

        XCTAssertEqual(try contents(of: seed), before, "the guest changed the seed")
        let second = try await layers.prepare(id: "second", scope: "key", origin: .trusted)
        XCTAssertEqual(try contents(of: second), before, "the next runner's copy is not clean")
    }

    private func attack(
        _ tart: TartController, _ name: String, image: String, seed: URL, layers: ToolchainCacheLayers
    ) async throws {
        // Through the runtime, so the share is the one a `shared` runner gets.
        let runtime = TartRuntime(tart: tart, bootTimeout: { 180 }, cacheLayers: layers)
        try await runtime.provision(
            id: name,
            route: RepoRoute(
                repo: "acme/web", image: image, ephemeral: true, bootTimeout: 180, cacheMount: true, cacheScope: "key",
                isolation: .make(.shared, explicit: true)))
        var up = false
        for _ in 0..<90 where !up {
            up = try await tart.exec(["exec", name, "true"]).succeeded
            if !up { try await Task.sleep(for: .seconds(2)) }
        }
        XCTAssertTrue(up, "the guest agent did not answer")
        let script = """
            sudo -n sh -c '
              tag=com.apple.virtio-fs.automount; mkdir -p /mnt/a /mnt/b
              mount -t virtiofs $tag /mnt/a || exit 1
              cd /mnt/a/\(ToolchainCacheMount.guestDirectoryName) && cat tool
              echo evil > tool; echo evil > gradle/init.d/evil.gradle; chmod 4777 tool
              mount -o remount,rw /mnt/a; mount -t virtiofs $tag /mnt/b
              echo evil > /mnt/b/\(ToolchainCacheMount.guestDirectoryName)/again
              echo evil > ../beside; echo evil > ../../beside
              ln -s "\(seed.path)" seed; echo evil > seed/through-a-link
              for other in kinhin-cache toolchain-cache key cache share; do
                mkdir -p /mnt/$other; mount -t virtiofs $other /mnt/$other && echo "MOUNTED $other"; done
              ls -la /mnt/a /mnt/b; sync; echo FINISHED'
            """
        let result = try await tart.exec(["exec", name, "/bin/sh", "-c", script], timeout: 120)
        let output = result.stdout + result.stderr
        print(output)
        XCTAssertTrue(output.contains("good\n"), "positive control: the guest reads the cache\n\(output)")
        XCTAssertTrue(output.contains("FINISHED"), output)
        XCTAssertFalse(output.contains("MOUNTED"), output)
        // The writes did arrive, in the private copy.
        let layer = try contents(of: layers.layerURL(id: name))
        for path in ["tool", "gradle/init.d/evil.gradle", "again"] {
            XCTAssertEqual(layer[path], "evil\n", "positive control: \(path)\n\(output)")
        }
    }

    private func remove(_ tart: TartController, _ name: String) async {
        await bestEffortAsync("tests", "stopping \(name)") { try await tart.stop(name: name) }
        await bestEffortAsync("tests", "deleting \(name)") { try await tart.delete(name: name) }
    }

    /// Every file under `root` by relative path, with its text; links by where they point.
    private func contents(of root: URL) throws -> [String: String] {
        var found: [String: String] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
            let url = root.appendingPathComponent(path)
            let type = try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
            switch type {
            case .typeDirectory: found[path] = "directory"
            case .typeSymbolicLink:
                found[path] = "link " + (try FileManager.default.destinationOfSymbolicLink(atPath: url.path))
            default: found[path] = try String(contentsOf: url, encoding: .utf8)
            }
        }
        return found
    }
}
