import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class BuildCacheSizeTests: XCTestCase {
    private static let head = """
        accounts:
          - name: github
            forge: github
            scope: "acme/widgets"
        labels: ["self-hosted", "macos"]

        """

    func testSizeIsInheritedAndOverriddenByPools() throws {
        let config = try ConfigLoader.parse(
            Self.head + """
                container:
                  image: ci
                  docker: { build_cache: true, build_cache_gb: 128 }
                  pools:
                    a: { labels: [a] }
                    b: { labels: [b], docker: { build_cache: true, build_cache_gb: 32 } }
                    c: { labels: [c], docker: true }
                """, host: .macOS())
        let sizes = config.container?.pools.map(\.dockerBuildCacheGB)
        XCTAssertEqual(sizes, [128, 32, nil])
    }

    func testSizeBelowOneIsRejected() {
        let yaml = Self.head + "container:\n  image: ci\n  docker: { build_cache: true, build_cache_gb: 0 }\n"
        XCTAssertThrowsError(try ConfigLoader.parse(yaml, host: .macOS())) {
            XCTAssertTrue($0.localizedDescription.contains("build_cache_gb"))
        }
    }

    func testRewriteKeepsTheSize() throws {
        let yaml = Self.head + "container:\n  image: ci\n  docker: { build_cache: true, build_cache_gb: 128 }\n"
        let snapshot = try XCTUnwrap(GeneralConfigEditor.snapshot(from: yaml).container)
        XCTAssertTrue(
            GeneralConfigEditor.sectionText(snapshot).contains("docker: { build_cache: true, build_cache_gb: 128 }"))
    }
}
