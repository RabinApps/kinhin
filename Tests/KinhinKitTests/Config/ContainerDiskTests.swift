import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `disk_gb` on `container:` and on each `container.pools:` entry: the planning footprint an Apple container
/// runner is expected to use. It sizes nothing, so these tests pin the parsing and the precedence the scaler plans
/// with.
final class ContainerDiskTests: XCTestCase {
    private static let head = """
        accounts:
          - name: github
            forge: github
            scope: "acme"
        labels: [self-hosted, arm64]
        max_runners: 10

        """

    private static let pools = """
        container:
          image: kinhin-ci-linux
          pools:
            linux: { labels: [linux] }
            big: { labels: [linux, big], disk_gb: 40 }

        """

    private func parse(_ body: String) throws -> KinhinConfig {
        try ConfigLoader.parse(Self.head + body, host: .macOS())
    }

    private func invalidMessage(_ body: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        do {
            _ = try parse(body)
            XCTFail("expected a config error", file: file, line: line)
            return ""
        } catch ConfigError.invalid(let message) {
            return message
        } catch {
            XCTFail("wrong error: \(error)", file: file, line: line)
            return ""
        }
    }

    // MARK: - Parsing

    func testSectionDiskGBIsParsed() throws {
        let cfg = try parse("container:\n  image: kinhin-ci-linux\n  disk_gb: 20\n")
        XCTAssertEqual(cfg.container?.diskGB, 20)
    }

    func testPoolDiskGBIsParsedAndUnsetPoolsStayNil() throws {
        let cfg = try parse(Self.pools)
        let byName = Dictionary(uniqueKeysWithValues: (cfg.container?.pools ?? []).map { ($0.name, $0) })
        XCTAssertEqual(byName["big"]?.diskGB, 40)
        XCTAssertNil(byName["linux"]?.diskGB)
    }

    func testPoolInheritsTheSectionDiskWhenItSetsNone() throws {
        let cfg = try parse(
            "container:\n  image: kinhin-ci-linux\n  disk_gb: 20\n  pools:\n    linux: { labels: [linux] }\n"
                + "    big: { labels: [big], disk_gb: 40 }\n")
        let byName = Dictionary(uniqueKeysWithValues: (cfg.container?.pools ?? []).map { ($0.name, $0) })
        XCTAssertEqual(byName["linux"]?.diskGB, 20)
        XCTAssertEqual(byName["big"]?.diskGB, 40)
    }

    func testZeroSectionDiskIsRejected() {
        XCTAssertEqual(
            invalidMessage("container:\n  image: kinhin-ci-linux\n  disk_gb: 0\n"),
            "container.disk_gb must be >= 1")
    }

    func testZeroPoolDiskIsRejected() {
        XCTAssertEqual(
            invalidMessage(
                "container:\n  image: kinhin-ci-linux\n  pools:\n    big: { labels: [big], disk_gb: 0 }\n"),
            "container.pools.big.disk_gb must be >= 1")
    }

    // MARK: - Planning precedence

    func testNothingSetPlansTheDefault() throws {
        let cfg = try parse("container:\n  image: kinhin-ci-linux\n")
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .appleContainer), 8)
    }

    func testNoPoolNamedPlansTheLargestEnabledPool() throws {
        let cfg = try parse(Self.pools)
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .appleContainer), 40)
    }

    func testANamedPoolPlansItsOwnSize() throws {
        let cfg = try parse(Self.pools)
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .appleContainer, pool: "linux"), 8)
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .appleContainer, pool: "big"), 40)
    }

    func testTopLevelDiskGBOverridesEveryPool() throws {
        let cfg = try parse("disk_gb: 50\n" + Self.pools)
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .appleContainer), 50)
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .appleContainer, pool: "linux"), 50)
    }

    func testADisabledPoolDoesNotCountTowardThePlan() throws {
        let cfg = try parse(
            "container:\n  image: kinhin-ci-linux\n  pools:\n    linux: { labels: [linux] }\n"
                + "    big: { labels: [big], disk_gb: 40, enabled: false }\n")
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .appleContainer), 8)
    }

    func testOtherRuntimesIgnorePoolDisk() throws {
        let cfg = try parse(Self.pools)
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .tart), 50)
        XCTAssertEqual(Capacity.diskPerVMGB(of: cfg, runtime: .docker), 8)
    }
}
