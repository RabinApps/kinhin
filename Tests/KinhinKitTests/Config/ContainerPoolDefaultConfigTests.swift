import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A `container.pools` entry can mark itself the default (`default: true`, #170): that pool takes the jobs no pool's
/// labels claim, ahead of the fewest-labels rule, which stays exactly as it was when no pool is marked.
final class ContainerPoolDefaultConfigTests: XCTestCase {
    private static let head = """
        accounts:
          - name: github
            forge: github
            scope: "acme"
        labels: [self-hosted, arm64]
        max_runners: 10

        """

    /// The issue's case: the pool meant for generic Linux jobs carries many labels, so the fewest-labels rule picked
    /// the Android pool. The mark says otherwise.
    private static let marked = """
        container:
          cpus: 2
          memory_gb: 7
          pools:
            linux-large:
              image: kinhin-ci-linux
              labels: [linux, large, docker, xcode]
              default: true
            linux-large-android:
              image: kinhin-ci-android
              labels: [linux]
              platform: linux/amd64

        """

    private func parse(_ container: String) throws -> KinhinConfig {
        try ConfigLoader.parse(Self.head + container, host: .macOS())
    }

    private func invalidMessage(_ container: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        do {
            _ = try parse(container)
            XCTFail("expected a ConfigError for:\n\(container)", file: file, line: line)
            return ""
        } catch ConfigError.invalid(let why) {
            return why
        } catch {
            XCTFail("expected ConfigError.invalid, got \(error)", file: file, line: line)
            return ""
        }
    }

    // MARK: - Parsing

    func testAPoolMarkedDefaultParsesAsSuch() throws {
        let container = try XCTUnwrap(try parse(Self.marked).container)
        XCTAssertEqual(container.pools.map(\.name), ["linux-large", "linux-large-android"], "sorted by name")
        XCTAssertTrue(container.pool(named: "linux-large").isDefault)
        XCTAssertFalse(container.pool(named: "linux-large-android").isDefault)
        XCTAssertEqual(try ConfigSchema.unknownKeys(in: Self.marked), [], "`default:` is a known pool key")
    }

    // MARK: - Which pool is the default

    func testTheMarkedPoolWinsOverTheFewestLabels() throws {
        let container = try XCTUnwrap(try parse(Self.marked).container)
        XCTAssertEqual(container.defaultPool.name, "linux-large", "the mark beats the android pool's one label")
        XCTAssertEqual(container.pool(named: "gone").name, "linux-large", "a removed pool resolves to the default one")
        XCTAssertEqual(container.image, "kinhin-ci-linux", "the section's image is the marked pool's")
    }

    func testWithoutAMarkTheFewestLabelsRuleStillDecides() throws {
        let container = try XCTUnwrap(
            try parse(
                "container:\n  cpus: 2\n  pools:\n    linux-large: { image: a, labels: [linux, large, docker] }\n"
                    + "    android: { image: b, labels: [linux], platform: linux/amd64 }\n"
            ).container)
        XCTAssertEqual(container.defaultPool.name, "android", "unchanged: the pool with the fewest labels")
    }

    func testDefaultFalseIsAnExplicitNoOp() throws {
        let container = try XCTUnwrap(
            try parse(
                "container:\n  image: i\n  pools:\n    linux: { labels: [linux, big], default: false }\n"
                    + "    catch-all: { labels: [linux] }\n"
            ).container)
        XCTAssertFalse(container.pool(named: "linux").isDefault)
        XCTAssertEqual(container.defaultPool.name, "catch-all", "only `default: true` marks a pool")
    }

    // MARK: - What the loader rejects

    func testTwoMarkedPoolsAreRejected() {
        let why = invalidMessage(
            "container:\n  image: i\n  pools:\n    a: { labels: [a], default: true }\n"
                + "    b: { labels: [b], default: true }\n")
        XCTAssertTrue(why.contains("container.pools a and b are marked default: true"), why)
        XCTAssertTrue(why.contains("fewest labels"), "the message names the fallback too: \(why)")
    }

    /// A disabled pool takes no jobs, so its mark does not apply while it is off: the enabled pool takes them (#170).
    func testAMarkedPoolThatIsOffDoesNotTakeThem() throws {
        let container = try XCTUnwrap(
            try parse(
                "container:\n  image: i\n  pools:\n    a: { labels: [a], default: true, enabled: false }\n"
                    + "    b: { labels: [b, c] }\n"
            ).container)
        XCTAssertTrue(container.pool(named: "a").isDefault, "the mark is kept for when the pool comes back")
        XCTAssertEqual(container.defaultPool.name, "b", "an off pool takes none, whatever its mark")
    }

    /// The fewest-labels rule skips a disabled pool too, so the mark and the rule agree (#170).
    func testTheFewestLabelsRuleSkipsADisabledPool() throws {
        let container = try XCTUnwrap(
            try parse(
                "container:\n  image: i\n  pools:\n    off: { labels: [linux], enabled: false }\n"
                    + "    linux: { labels: [linux, big] }\n"
            ).container)
        XCTAssertEqual(container.defaultPool.name, "linux", "the off pool has fewer labels but takes no jobs")
    }

    /// With every pool off (the section off), the pools still resolve as they are, so its settings come back as written.
    func testWithEveryPoolOffThePoolsResolveAsTheyAre() throws {
        let container = try XCTUnwrap(
            try parse(
                "container:\n  image: i\n  enabled: false\n  pools:\n    a: { labels: [linux] }\n"
                    + "    b: { labels: [linux, big], default: true }\n"
            ).container)
        XCTAssertEqual(container.defaultPool.name, "b", "every pool is off with its section: the mark still names one")
    }

    /// There is no `container.default_pool:` key: the mark sits on the pool, so the key is unknown and refused as such.
    func testTheDefaultPoolKeyIsUnknown() {
        let why = invalidMessage(
            "container:\n  image: i\n  default_pool: a\n  pools:\n    a: { labels: [a] }\n    b: { labels: [b] }\n")
        XCTAssertTrue(why.contains("unknown key 'container.default_pool'"), why)
    }

    // MARK: - Editors keep the mark

    func testTheSnapshotCarriesTheMarkAsWritten() throws {
        let snapshot = try GeneralConfigEditor.snapshot(from: Self.head + Self.marked)
        let pools = try XCTUnwrap(snapshot.container?.pools)
        XCTAssertEqual(pools.filter { $0.isDefault == true }.map(\.name), ["linux-large"])
        XCTAssertNil(pools.first { $0.name == "linux-large-android" }?.isDefault, "only the keys the file sets")
    }

    func testRewritingTheContainerSectionKeepsTheMark() throws {
        let yaml = Self.head + Self.marked
        var edited = try XCTUnwrap(GeneralConfigEditor.snapshot(from: yaml).container)
        edited.cpus = 3
        let rewritten = try GeneralConfigEditor.replace(field: .container(edited), in: yaml)
        let container = try XCTUnwrap(ConfigLoader.parse(rewritten, host: .macOS()).container)
        XCTAssertEqual(container.defaultPool.name, "linux-large", rewritten)
        XCTAssertEqual(container.pool(named: "linux-large").image, "kinhin-ci-linux", rewritten)
        XCTAssertEqual(container.pool(named: "linux-large-android").image, "kinhin-ci-android", rewritten)
    }
}
