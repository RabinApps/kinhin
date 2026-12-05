import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class ImagePreparerBakedDigestTests: XCTestCase {
    private struct StubResolver: DigestResolving {
        var digest: String? = "sha256:\(String(repeating: "ab", count: 32))"
        func resolveDigest(_ reference: String) async throws -> String {
            guard let digest else { throw ImageError.malformedVersionFeed(feed: reference, reason: "offline") }
            return digest
        }
    }

    private let tag = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"

    private func makeStore() throws -> BakedImageStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("baked-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return BakedImageStore(directory: dir)
    }

    private func options(source: String, target: String = "xcode") -> ImagePreparer.Options {
        var options = ImagePreparer.Options(storedTokens: [.github])
        options.source = source
        options.target = target
        return options
    }

    /// The bake clones from the digest it recorded, so a tag republished mid-bake cannot make the record wrong.
    func testABakeFromATagPullsAndRecordsTheResolvedDigest() async throws {
        let tart = FakeTart()
        let store = try makeStore()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = store
        let stub = StubResolver()
        preparer.digestResolver = stub

        try await preparer.run(options(source: tag))

        let digest = try XCTUnwrap(stub.digest)
        // Digest-only reference: the tag is not part of the pinned form.
        XCTAssertEqual(tart.pullCalls, ["ghcr.io/cirruslabs/macos-tahoe-xcode@\(digest)"])
        XCTAssertEqual(tart.cloneCalls.first?.source, "ghcr.io/cirruslabs/macos-tahoe-xcode@\(digest)")
        let record = try XCTUnwrap(store.record(for: "xcode"))
        XCTAssertEqual(record.source, tag)
        XCTAssertEqual(record.current, digest)
    }

    func testAnAlreadyPinnedSourceIsRecordedWithoutAskingTheRegistry() async throws {
        let tart = FakeTart()
        let store = try makeStore()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = store
        preparer.digestResolver = StubResolver(digest: nil)  // would throw if asked

        try await preparer.run(options(source: "\(tag)@sha256:cc"))

        XCTAssertEqual(tart.pullCalls, ["\(tag)@sha256:cc"])
        let record = try XCTUnwrap(store.record(for: "xcode"))
        XCTAssertEqual(record.source, tag)
        XCTAssertEqual(record.current, "sha256:cc")
    }

    /// A registry that cannot be asked must not stop a bake that worked before this feature existed.
    func testAnUnreachableRegistryBakesFromTheTagAndRecordsNothing() async throws {
        let tart = FakeTart()
        let store = try makeStore()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = store
        preparer.digestResolver = StubResolver(digest: nil)

        try await preparer.run(options(source: tag))

        XCTAssertEqual(tart.pullCalls, [tag])
        XCTAssertNil(store.record(for: "xcode"))
    }

    func testALocalSourceVMRecordsNothing() async throws {
        let tart = FakeTart()
        let store = try makeStore()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = store
        preparer.digestResolver = StubResolver()

        try await preparer.run(options(source: "my-vm"))

        XCTAssertTrue(store.all.isEmpty)
    }

    /// Without a store the bake behaves exactly as before: no registry request and no record.
    func testWithoutAStoreTheBakeNeverAsksTheRegistry() async throws {
        let tart = FakeTart()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.digestResolver = StubResolver(digest: nil)

        try await preparer.run(options(source: tag))

        XCTAssertEqual(tart.pullCalls, [tag])
    }

    func testAFailedBakeLeavesThePreviousRecordAlone() async throws {
        let store = try makeStore()
        store.recordBake(image: "xcode", source: tag, digest: "sha256:old")
        let tart = FakeTart()
        tart.failNext("pull", stderr: "pull failed")
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = store
        preparer.digestResolver = StubResolver()

        do {
            try await preparer.run(options(source: tag))
            XCTFail("the bake should have failed")
        } catch {}

        XCTAssertEqual(store.record(for: "xcode")?.current, "sha256:old")
    }
}
