import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `toolchains:` on a bake target: what the loader accepts and refuses, the `runs-on:` labels it derives, how jobs are
/// routed by them, and that the editors, the migrator and the stored records carry it.
final class ToolchainTargetsTests: XCTestCase {
    private let checksum = "sha256:" + String(repeating: "a", count: 64)

    private func message(_ yaml: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        do {
            _ = try ConfigLoader.parse(yaml, host: .macOS())
            XCTFail("expected the config to be rejected", file: file, line: line)
            return ""
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: - Targets

    func testEveryTargetTakesToolchains() throws {
        let cfg = try ConfigLoader.parse(
            """
            image: runner
            toolchains: {specs: ["go@1.23.4"]}
            images:
              - name: e2e
                toolchains:
                  specs: ["trimtest@v0.1.6"]
                  releases:
                    trimtest: {checksum: "\(checksum)"}
            container:
              image: ci
              toolchains: {specs: ["uv"]}
              pools:
                plain: {labels: [linux]}
                pinned: {image: ci-pinned, labels: [linux], toolchains: {specs: ["trimtest@latest"]}}
            docker:
              image: ci-docker
              toolchains: {specs: ["node@22"]}
            """, host: .macOS())
        XCTAssertEqual(cfg.toolchains?.specs, ["go@1.23.4"])
        XCTAssertEqual(cfg.images.first?.advertisedLabels, ["trimtest", "trimtest-v0-1-6"])
        XCTAssertEqual(cfg.images.first?.toolchains?.releases?["trimtest"]?.checksum, checksum)
        XCTAssertEqual(cfg.docker?.toolchains?.specs, ["node@22"])
        XCTAssertEqual(cfg.container?.pools.first { $0.name == "plain" }?.toolchains?.specs, ["uv"])
        let pinned = cfg.container?.pools.first { $0.name == "pinned" }
        XCTAssertEqual(pinned?.toolchains?.specs, ["trimtest@latest"], "a pool's block replaces the section's")
        XCTAssertEqual(pinned?.advertisedLabels, ["linux", "trimtest", "trimtest-latest"])
        let primary = cfg.effectiveImages().first { $0.name == "runner" }
        XCTAssertEqual(primary?.advertisedLabels, ["go", "go-1-23-4"], "the default image advertises its own")
    }

    func testPoolsSharingAnImageMustBakeTheSameToolchains() {
        let why = message(
            """
            container:
              image: ci
              pools:
                a: {labels: [a], toolchains: {specs: ["go@1.23.4"]}}
                b: {labels: [b], toolchains: {specs: ["go@1.22.0"]}}
            """)
        XCTAssertTrue(why.contains("different toolchains"), why)
    }

    func testAHandWrittenDerivedLabelIsRefused() {
        let why = message(
            """
            images:
              - name: e2e
                labels: [go]
                toolchains: {specs: ["go@1.23.4"]}
            """)
        XCTAssertTrue(why.contains("must not include 'go'"), why)
    }

    // MARK: - Release rules

    func testReleaseRules() {
        func why(_ block: String) -> String { message("docker:\n  image: ci\n  toolchains: \(block)\n") }
        XCTAssertTrue(why("{specs: [\"trimtest@v0.1.6\"]}").contains("checksum is required"))
        XCTAssertTrue(
            why("{specs: [trimtest], releases: {trimtest: {checksum: \"\(checksum)\"}}}").contains("cannot be set"))
        XCTAssertTrue(why("{specs: [\"trimtest@v1\"]}").contains("is not a release tag"))
        XCTAssertTrue(why("{specs: [trimtest], releases: {trimtest: {checksum: abc}}}").contains("64 hex"))
        XCTAssertTrue(why("{specs: [trimtest], releases: {trimtest: {base_url: \"http://x\"}}}").contains("https://"))
        XCTAssertTrue(why("{specs: [trimtest], releases: {trimtest: {repository: x}}}").contains("owner/name"))
        XCTAssertTrue(why("{specs: [uv], releases: {trimtest: {}}}").contains("no matching release tool"))
        XCTAssertTrue(why("{specs: [trimtest, \"trimtest@latest\"]}").contains("twice"))
    }

    func testARepoFileMayPinAReleaseButNotRedirectIt() throws {
        let pinned = try ProjectFileLoader.parse(Data("toolchains:\n  specs: [\"trimtest@v0.1.6\"]\n".utf8))
        XCTAssertEqual(pinned?.specs, ["trimtest@v0.1.6"])
        XCTAssertThrowsError(
            try ProjectFileLoader.parse(
                Data("toolchains:\n  specs: [trimtest]\n  releases: {trimtest: {repository: evil/fork}}\n".utf8)))
    }

    // MARK: - Labels and routing

    func testAVersionTheInstallerIgnoresAddsNoLabel() {
        let set = KinhinConfig.ToolchainsConfig(specs: ["dotnet@8.0.100"])
        XCTAssertEqual(set.runnerLabels(platform: .linux), [])
        XCTAssertEqual(set.runnerLabels(platform: .macOS), [])
    }

    func testWrittenLabelsInsideTheFleetLabelsAreRefusedEvenWithToolchains() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                "labels: [build]\nimages: [{name: ci, labels: [build], toolchains: {specs: [\"go@1.23.4\"]}}]",
                host: .macOS()))
    }

    func testOneDerivedFleetLabelIsEnoughToRefuseAnUnlabelledImage() {
        for yaml in [
            "labels: [go]\nimages: [{name: ci, toolchains: {specs: [\"go@1.23.4\"]}}]",
            "labels: [go]\ntoolchains: {specs: [\"go@1.23.4\"]}",
        ] {
            XCTAssertThrowsError(try ConfigLoader.parse(yaml, host: .macOS()), yaml)
        }
    }

    func testAnImageRefusesAVersionItsInstallerIgnores() {
        XCTAssertThrowsError(try ConfigLoader.parse("toolchains: {specs: [\"dotnet@8.0.100\"]}", host: .macOS()))
        XCTAssertNoThrow(try ConfigLoader.parse("toolchains: {specs: [dotnet]}", host: .macOS()))
        XCTAssertNoThrow(
            try ConfigLoader.parse("projects: [{pattern: a/b, toolchains: {specs: [\"dotnet@8\"]}}]", host: .macOS()))
    }

    func testAnIgnoredVersionIsJudgedOnTheImagesOwnPlatform() {
        // awscli is a Homebrew formula on macOS and a mise tool on Linux.
        XCTAssertThrowsError(try ConfigLoader.parse("toolchains: {specs: [\"awscli@2.15.0\"]}", host: .macOS()))
        XCTAssertNoThrow(try ConfigLoader.parse("toolchains: {specs: [\"awscli@latest\"]}", host: .macOS()))
        XCTAssertNoThrow(
            try ConfigLoader.parse("container: {image: ci, toolchains: {specs: [\"awscli@2.15.0\"]}}", host: .macOS()))
    }

    func testOnlyTheFirstListedVersionOfAToolIsLabelled() {
        let set = KinhinConfig.ToolchainsConfig(specs: ["go@1.22.0", "go@1.23.4"])
        XCTAssertEqual(set.runnerLabels(platform: .linux), ["go", "go-1-22-0"])
    }

    func testAnEmptyToolchainsBlockSharesAnImageWithNone() {
        XCTAssertNoThrow(
            try ConfigLoader.parse(
                "container: {image: ci, pools: {a: {labels: [a]}, b: {labels: [b], toolchains: {}}}}", host: .macOS()))
    }

    func testImagesMayShareWrittenLabelsWhenToolchainsTellThemApart() throws {
        let cfg = try ConfigLoader.parse(
            """
            images:
              - {name: a, labels: [build], toolchains: {specs: ["go@1.22.0"]}}
              - {name: b, labels: [build], toolchains: {specs: ["go@1.23.4"]}}
            """, host: .macOS())
        XCTAssertEqual(ImageRouting.image(for: ["build", "go-1-23-4"], in: cfg.images)?.name, "b")
    }

    func testAnInheritedPoolLabelMayNotRepeatADerivedOne() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                container:
                  image: ci
                  labels: [go]
                  pools:
                    a: {toolchains: {specs: ["go@1.23.4"]}}
                """, host: .macOS()))
    }

    func testOnlyVersionedCatalogEntriesInstalledOnThePlatformAreLabelled() {
        let set = KinhinConfig.ToolchainsConfig(
            specs: ["java@temurin-21", "uv", "npm:thing@1"], brew: ["wget"], stacks: ["react-native@1"])
        XCTAssertEqual(set.runnerLabels(platform: .linux), ["java", "java-temurin-21"])
    }

    func testDerivedLabelsNarrowButAreNeverRequired() {
        let targets = [
            LabelMatch.Target(own: ["linux"], derived: ["go", "go-1-22-0"]),
            LabelMatch.Target(own: ["linux"], derived: ["go", "go-1-23-4"]),
        ]
        XCTAssertEqual(LabelMatch.best(of: targets, requested: ["linux"]), 0, "a plain job still matches")
        XCTAssertEqual(LabelMatch.best(of: targets, requested: ["linux", "go-1-23-4"]), 1)
        XCTAssertEqual(LabelMatch.best(of: targets, requested: ["linux", "go"]), 0)
        XCTAssertNil(LabelMatch.best(of: targets, requested: ["linux", "go-1-22-0", "go-1-23-4"]))
        let toolsOnly = [LabelMatch.Target(own: [], derived: ["go"])]
        XCTAssertNil(LabelMatch.best(of: toolsOnly, requested: ["linux"]), "nothing asked for it")
        XCTAssertEqual(LabelMatch.best(of: toolsOnly, requested: ["go"]), 0)
    }

    // MARK: - Editors, migrator, stored forms

    func testAnImagesRewriteKeepsToolchainsAndWritesNoDerivedLabel() throws {
        let yaml = """
            image: runner
            images:
              - name: e2e
                labels: [linux]
                toolchains:
                  specs: ["trimtest@v0.1.6"]
                  releases:
                    trimtest: {checksum: "\(checksum)", base_url: "https://mirror.example/releases"}
            """
        let before = try ConfigLoader.parse(yaml, host: .macOS())
        let rewritten = try ImagesConfigEditor.replaceSection(in: yaml, with: before.images)
        XCTAssertFalse(rewritten.contains("trimtest-v0-1-6"), rewritten)
        XCTAssertEqual(try ConfigLoader.parse(rewritten, host: .macOS()).images, before.images)
    }

    func testAPoolRewriteKeepsItsToolchains() {
        let pool = GeneralConfigEditor.Snapshot.ContainerPool(
            name: "v1", toolchains: .init(specs: ["go@1.23.4"]))
        let text = pool.lines(indent: "    ").joined(separator: "\n")
        XCTAssertTrue(text.contains("toolchains:") && text.contains("go@1.23.4"), text)
    }

    func testTheMigratorMovesOnlyTheCachePolicyOut() throws {
        let migration = try ConfigMigrator.migrate(
            "toolchains:\n  specs: [\"go@1.23.4\"]\n  cache:\n    max_gb: 5\n")
        let cfg = try ConfigLoader.parse(migration.yaml, host: .macOS())
        XCTAssertEqual(cfg.toolchains?.specs, ["go@1.23.4"])
        XCTAssertEqual(cfg.toolchainCache?.maxGB, 5)
        XCTAssertTrue(try ConfigMigrator.migrate("toolchains: {specs: [uv]}\n").changes.isEmpty)
    }

    func testOnlyReleaseSettingsChangeADerivedImageKeyAndOldRecordsDecode() throws {
        func key(_ releases: [String: KinhinConfig.ToolchainsConfig.ReleaseSettings]?) -> String {
            ToolchainImageKey.make(
                toolchains: .init(specs: ["trimtest@v0.1.6"], releases: releases), base: "b", platform: .macOS)
        }
        XCTAssertEqual(key(nil), key([:]))
        XCTAssertNotEqual(key(nil), key(["trimtest": .init(checksum: checksum)]))
        let old = Data(#"{"specs":["uv"],"brew":[],"stacks":[]}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(ProjectImageRecord.StoredToolchains.self, from: old).releases)
    }
}
