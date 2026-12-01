import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class ImageUpdateCheckerTests: XCTestCase {
    private struct StubResolver: DigestResolving {
        var digest: String?
        func resolveDigest(_ reference: String) async throws -> String {
            guard let digest else { throw ImageError.malformedVersionFeed(feed: reference, reason: "offline") }
            return digest
        }
    }

    private let reference = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"

    private func makeStore() throws -> BakedImageStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("iuc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return BakedImageStore(directory: dir)
    }

    private func candidate(mode: ImageUpdateMode = .notify) -> ImageUpdateCandidate {
        ImageUpdateCandidate(image: "xcode", reference: reference, mode: mode)
    }

    // MARK: - check

    func testTheSameDigestIsUpToDate() async throws {
        let store = try makeStore()
        store.recordBake(image: "xcode", source: reference, digest: "sha256:aa")
        let checker = ImageUpdateChecker(store: store, resolver: StubResolver(digest: "sha256:aa"))

        let status = try await checker.check(candidate())

        XCTAssertEqual(status, .upToDate(digest: "sha256:aa"))
    }

    func testANewerDigestIsReportedAndTheRecordIsLeftAlone() async throws {
        let store = try makeStore()
        store.recordBake(image: "xcode", source: reference, digest: "sha256:aa")
        let checker = ImageUpdateChecker(store: store, resolver: StubResolver(digest: "sha256:bb"))

        let status = try await checker.check(candidate())

        XCTAssertEqual(status, .updateAvailable(baked: "sha256:aa", latest: "sha256:bb"))
        XCTAssertEqual(store.record(for: "xcode")?.current, "sha256:aa", "only a bake changes what was baked")
    }

    /// An image baked before digests were recorded has no baseline. The check takes one and claims nothing.
    func testAnImageWithNoRecordGetsABaselineAndIsNotCalledOutOfDate() async throws {
        let store = try makeStore()
        let checker = ImageUpdateChecker(store: store, resolver: StubResolver(digest: "sha256:aa"))

        let first = try await checker.check(candidate())
        XCTAssertEqual(first, .baselineRecorded(digest: "sha256:aa"))

        let later = ImageUpdateChecker(store: store, resolver: StubResolver(digest: "sha256:bb"))
        let second = try await later.check(candidate())
        XCTAssertEqual(second, .updateAvailable(baked: "sha256:aa", latest: "sha256:bb"))
    }

    func testARecordForAnotherSourceIsNotComparedWith() async throws {
        let store = try makeStore()
        store.recordBake(image: "xcode", source: "ghcr.io/cirruslabs/macos-sequoia-xcode:latest", digest: "sha256:aa")
        let checker = ImageUpdateChecker(store: store, resolver: StubResolver(digest: "sha256:bb"))

        let status = try await checker.check(candidate())

        XCTAssertEqual(status, .baselineRecorded(digest: "sha256:bb"))
    }

    func testAnUnreachableRegistryIsAFailedCheckNotAnUpdate() async throws {
        let store = try makeStore()
        store.recordBake(image: "xcode", source: reference, digest: "sha256:aa")
        let checker = ImageUpdateChecker(store: store, resolver: StubResolver(digest: nil))

        let status = try await checker.check(candidate())

        guard case .checkFailed = status else { return XCTFail("expected checkFailed, got \(status)") }
        XCTAssertEqual(store.record(for: "xcode")?.current, "sha256:aa")
    }

    // MARK: - candidates

    private func config(_ yaml: String) throws -> KinhinConfig {
        try ConfigLoader.parse(
            """
            accounts:
              - name: github
                forge: github
                scope: "acme"
            labels: [self-hosted, arm64]
            \(yaml)
            """)
    }

    func testTheDefaultBaseImageIsACandidateUnderTheDefaultMode() throws {
        let candidates = ImageUpdateChecker.candidates(config: try config(""))
        XCTAssertEqual(candidates.map(\.image), ["tahoe-base"])
        XCTAssertEqual(candidates.first?.mode, .notify)
        XCTAssertEqual(candidates.first?.reference, ImagePreparer.defaultSource)
    }

    func testAPinnedBaseImageIsNeverACandidate() throws {
        let cfg = try config(
            "base_image: \"ghcr.io/cirruslabs/macos-tahoe-base:latest@sha256:\(String(repeating: "ab", count: 32))\"")
        XCTAssertTrue(ImageUpdateChecker.candidates(config: cfg).isEmpty)
    }

    func testModeOffIsSkippedAndAnEntryOverrideWins() throws {
        let cfg = try config(
            """
            image_updates:
              mode: off
            images:
              - name: xcode
                labels: [xcode]
                base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
                update: auto
              - name: quiet
                labels: [quiet]
                base_image: "ghcr.io/cirruslabs/macos-sequoia-base:latest"
            """)
        let candidates = ImageUpdateChecker.candidates(config: cfg)
        XCTAssertEqual(candidates.map(\.image), ["xcode"])
        XCTAssertEqual(candidates.first?.mode, .auto)
    }
}
