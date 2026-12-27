import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class RecipeImageContentTests: XCTestCase {
    func testTheContractsDocumentsAreReadAndWrittenBack() throws {
        for sample in try ProContract.imageCases().valid {
            let content = try RecipeImageContent.read(sample.content, sha256: sample.sha256)
            let written = try content.document()
            XCTAssertEqual(try RecipeImageContent.read(written.text, sha256: written.sha256), content, sample.name)
        }
    }

    func testTheContractsInvalidDocumentsAreRefused() throws {
        let cases = try ProContract.imageCases().invalid
        XCTAssertGreaterThan(cases.count, 10)
        for sample in cases {
            XCTAssertThrowsError(try RecipeImageContent.read(sample.content, sha256: sample.sha256), sample.name) {
                guard case RecipeImageError.invalidContent = $0 else { return XCTFail("\(sample.name): \($0)") }
            }
        }
    }

    func testAChangedDocumentIsDamaged() throws {
        let sample = try XCTUnwrap(ProContract.imageCases().valid.first)
        XCTAssertThrowsError(try RecipeImageContent.read(sample.content + " ", sha256: sample.sha256)) {
            guard case RecipeImageError.damaged = $0 else { return XCTFail("\($0)") }
        }
    }

    func testTheLimitsHoldForWhatIsWrittenToo() throws {
        func content(blobs: Int, chunks: Int) -> RecipeImageContent {
            let parts = (0..<blobs).map { index in
                RecipeImageContent.Blob(
                    digest: "sha256:" + String(format: "%064x", index), size: 1, encoding: .gzip,
                    chunks: Array(repeating: String(repeating: "a", count: 64), count: chunks))
            }
            return RecipeImageContent(platform: .amd64, manifest: parts[0].digest, blobs: parts)
        }
        XCTAssertNoThrow(try content(blobs: 500, chunks: 2).document())
        for (blobs, chunks) in [(501, 1), (1, 1001)] {
            XCTAssertThrowsError(try content(blobs: blobs, chunks: chunks).document()) {
                XCTAssertEqual($0 as? RecipeImageError, .tooLarge)
            }
        }
    }

    func testASizeThatDoesNotFitItsChunksIsRefused() {
        let hash = String(repeating: "a", count: 64)
        let blob = RecipeImageContent.Blob(
            digest: "sha256:\(hash)", size: Int64(RecipeImageContent.chunkBytes) + 1, chunks: [hash])
        let content = RecipeImageContent(platform: .arm64, manifest: blob.digest, blobs: [blob])
        XCTAssertThrowsError(try content.document())
    }

    func testImageNamesInBothSpellings() throws {
        for (name, tagged, full) in [
            ("kinhin-ci", "kinhin-ci:latest", "docker.io/library/kinhin-ci:latest"),
            ("acme/ci:v2", "acme/ci:v2", "docker.io/acme/ci:v2"),
            ("ghcr.io/acme/ci", "ghcr.io/acme/ci:latest", "ghcr.io/acme/ci:latest"),
            ("localhost:5000/ci:1", "localhost:5000/ci:1", "localhost:5000/ci:1"),
            ("localhost:5000/ci", "localhost:5000/ci:latest", "localhost:5000/ci:latest"),
        ] {
            let parsed = try RecipeImageName(name)
            XCTAssertEqual([parsed.tagged, parsed.full], [tagged, full])
        }
        for name in ["", "-o", "--help", "a b", "ci@sha256:\(String(repeating: "a", count: 64))", "a\nb", "/ci", "ci:"]
        {
            XCTAssertThrowsError(try RecipeImageName(name), name)
        }
    }
}
