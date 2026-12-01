import XCTest

@testable import KinhinKit

final class BakedImageStoreTests: XCTestCase {
    private func makeDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("baked-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private let source = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"

    func testARecordedBakeSurvivesReloadingTheStore() throws {
        let dir = try makeDirectory()
        BakedImageStore(directory: dir).recordBake(image: "xcode", source: source, digest: "sha256:aa")

        let record = try XCTUnwrap(BakedImageStore(directory: dir).record(for: "xcode"))
        XCTAssertEqual(record.source, source)
        XCTAssertEqual(record.current, "sha256:aa")
        XCTAssertNil(record.previous)
    }

    /// A CLI check on a fresh install records its baseline before anything has created the state directory.
    func testTheFirstRecordCreatesTheStateDirectory() throws {
        let parent = try makeDirectory()
        let missing = parent.appendingPathComponent("state", isDirectory: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))

        BakedImageStore(directory: missing).recordBake(image: "xcode", source: source, digest: "sha256:aa")

        XCTAssertEqual(BakedImageStore(directory: missing).record(for: "xcode")?.current, "sha256:aa")
    }

    func testARebakeKeepsTheEarlierDigestsNewestFirst() throws {
        let store = BakedImageStore(directory: try makeDirectory())
        store.recordBake(image: "xcode", source: source, digest: "sha256:aa")
        store.recordBake(image: "xcode", source: source, digest: "sha256:bb")

        let record = try XCTUnwrap(store.record(for: "xcode"))
        XCTAssertEqual(record.digests, ["sha256:bb", "sha256:aa"])
        XCTAssertEqual(record.previous, "sha256:aa")
    }

    func testHistoryIsCappedAndARepeatedDigestIsNotDuplicated() throws {
        let store = BakedImageStore(directory: try makeDirectory())
        for digest in ["sha256:aa", "sha256:bb", "sha256:cc", "sha256:dd", "sha256:dd"] {
            store.recordBake(image: "xcode", source: source, digest: digest)
        }
        XCTAssertEqual(store.record(for: "xcode")?.digests, ["sha256:dd", "sha256:cc", "sha256:bb"])
    }

    /// The history belongs to one source. A new reference starts a new history, so a rollback never re-bakes a
    /// digest of a different image.
    func testChangingTheSourceStartsANewHistory() throws {
        let store = BakedImageStore(directory: try makeDirectory())
        store.recordBake(image: "xcode", source: source, digest: "sha256:aa")
        store.recordBake(
            image: "xcode", source: "ghcr.io/cirruslabs/macos-golden-gate-xcode:latest", digest: "sha256:bb")

        XCTAssertEqual(store.record(for: "xcode")?.digests, ["sha256:bb"])
    }

    func testImagesAreTrackedIndependentlyAndCanBeRemoved() throws {
        let store = BakedImageStore(directory: try makeDirectory())
        store.recordBake(image: "xcode", source: source, digest: "sha256:aa")
        store.recordBake(image: "base", source: "ghcr.io/cirruslabs/macos-tahoe-base:latest", digest: "sha256:bb")

        store.remove(image: "xcode")

        XCTAssertNil(store.record(for: "xcode"))
        XCTAssertEqual(store.all.map(\.image), ["base"])
    }

    func testAnUnreadableFileIsMovedAsideAndReported() throws {
        let dir = try makeDirectory()
        try Data("not json".utf8).write(to: dir.appendingPathComponent("baked-images.json"))

        let store = BakedImageStore(directory: dir)

        XCTAssertNotNil(store.recoveredFromCorruptFile)
        XCTAssertTrue(store.all.isEmpty)
    }
}
