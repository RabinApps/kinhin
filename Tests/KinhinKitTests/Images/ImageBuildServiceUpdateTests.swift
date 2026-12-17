import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `ImageBuildService.update` before any bake starts: it must know the image, and a registry that cannot be asked
/// must stop it with nothing recorded, because an update is only an update to a digest it could resolve.
final class ImageBuildServiceUpdateTests: XCTestCase {
    private struct OfflineResolver: DigestResolving {
        func resolveDigest(_ reference: String) async throws -> String {
            throw ImageError.malformedVersionFeed(feed: reference, reason: "offline")
        }
    }

    private func makeStore() throws -> BakedImageStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ibsu-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return BakedImageStore(directory: dir)
    }

    private func config(_ yaml: String) throws -> KinhinConfig {
        try ConfigLoader.parse(
            """
            accounts:
              - name: github
                forge: github
                scope: "acme"
            labels: [self-hosted, arm64]
            \(yaml)
            """, host: .macOS())
    }

    func testAnUnknownLinuxImageThrows() async throws {
        let cfg = try config("container:\n  image: kinhin-ci-linux\n")
        do {
            try await ImageBuildService.update(
                ImageUpdateKey.container("nope"), config: cfg, shell: FakeShell(), resolver: OfflineResolver(),
                store: try makeStore())
            XCTFail("expected unknownImage")
        } catch ImageError.unknownImage(let name) {
            XCTAssertEqual(name, "nope")
        }
        do {
            try await ImageBuildService.update(
                ImageUpdateKey.docker("nope"), config: cfg, shell: FakeShell(), resolver: OfflineResolver(),
                store: try makeStore())
            XCTFail("expected unknownImage")
        } catch ImageError.unknownImage {}
    }

    func testARegistryThatCannotBeAskedStopsAnUpdateBeforeAnyBake() async throws {
        let cfg = try config("container:\n  image: kinhin-ci-linux\ndocker:\n  image: kinhin-docker\n")
        let store = try makeStore()
        let shell = FakeShell()

        for key in [ImageUpdateKey.container("kinhin-ci-linux"), ImageUpdateKey.docker("kinhin-docker")] {
            do {
                try await ImageBuildService.update(
                    key, config: cfg, shell: shell, resolver: OfflineResolver(), store: store)
                XCTFail("expected the offline registry to stop \(key)")
            } catch ImageError.malformedVersionFeed {}
        }

        XCTAssertTrue(store.all.isEmpty, "nothing was baked, so nothing is recorded")
        XCTAssertTrue(shell.calls.isEmpty, "no container or docker command ran")
    }
}
