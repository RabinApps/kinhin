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

    /// `kinhin image digest` and the app's pin write `repo:tag@sha256:…`, which Tart rejects: the tag is dropped
    /// before the pull and clone, and the record keeps the tagged reference.
    func testAnAlreadyPinnedSourceIsRecordedWithoutAskingTheRegistry() async throws {
        let tart = FakeTart()
        let store = try makeStore()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = store
        preparer.digestResolver = StubResolver(digest: nil)  // would throw if asked

        try await preparer.run(options(source: "\(tag)@sha256:cc"))

        XCTAssertEqual(tart.pullCalls, ["ghcr.io/cirruslabs/macos-tahoe-xcode@sha256:cc"])
        XCTAssertEqual(tart.cloneCalls.first?.source, "ghcr.io/cirruslabs/macos-tahoe-xcode@sha256:cc")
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

    /// A registry host with a port keeps the port; only the tag after the last slash is dropped.
    func testARegistryWithAPortBakesFromADigestOnlyReference() async throws {
        let tart = FakeTart()
        let store = try makeStore()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = store
        let stub = StubResolver()
        preparer.digestResolver = stub
        let source = "localhost:5000/team/app:1.0"

        try await preparer.run(options(source: source))

        let digest = try XCTUnwrap(stub.digest)
        XCTAssertEqual(tart.pullCalls, ["localhost:5000/team/app@\(digest)"])
        XCTAssertEqual(tart.cloneCalls.first?.source, "localhost:5000/team/app@\(digest)")
        XCTAssertEqual(store.record(for: "xcode")?.source, source)
    }

    /// A digest-only source is used exactly as configured: it is not resolved again or rewritten.
    func testAnAlreadyPinnedSourceIsNeverRewritten() async throws {
        let tart = FakeTart()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.bakedImages = try makeStore()  // without a store resolveSource would return before the pinned path
        preparer.digestResolver = StubResolver(digest: nil)  // would throw if asked

        let pinned = "ghcr.io/cirruslabs/macos-tahoe-base@sha256:cc"
        try await preparer.run(options(source: pinned))

        XCTAssertEqual(tart.pullCalls, [pinned])
        XCTAssertEqual(tart.cloneCalls.first?.source, pinned)
    }

    /// Without a store nothing is recorded, but a tagged pin (port kept) still reaches Tart digest-only.
    func testATaggedPinnedSourcePullsDigestOnlyWithoutAStore() async throws {
        let tart = FakeTart()
        var preparer = ImagePreparer(tart: tart, ssh: FakeSSH())
        preparer.digestResolver = StubResolver(digest: nil)  // would throw if asked

        try await preparer.run(options(source: "localhost:5000/team/app:1.0@sha256:cc"))

        XCTAssertEqual(tart.pullCalls, ["localhost:5000/team/app@sha256:cc"])
        XCTAssertEqual(tart.cloneCalls.first?.source, "localhost:5000/team/app@sha256:cc")
    }
}
