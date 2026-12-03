import XCTest

@testable import KinhinKit

/// `trimtest:` on the root, `container:`, a `container.pools:` entry, `docker:` and an `images:` entry: what the loader
/// accepts, what it refuses, and the `runs-on:` labels each baked target advertises.
final class TrimtestConfigTests: XCTestCase {
    private let checksumA = "sha256:" + String(repeating: "a", count: 64)
    private let checksumB = "sha256:" + String(repeating: "b", count: 64)

    private func parse(_ yaml: String) throws -> KinhinConfig {
        try ConfigLoader.parse(yaml)
    }

    private func message(_ yaml: String, file: StaticString = #filePath, line: UInt = #line) -> String? {
        do {
            _ = try parse(yaml)
            XCTFail("expected the config to be rejected", file: file, line: line)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: - The default macOS image

    func testRootTrimtestIsBakedIntoThePrimaryImageAndLabelsIt() throws {
        let cfg = try parse(
            """
            image: runner
            labels: [self-hosted, macos, arm64]
            trimtest:
              version: "v1.2.3"
              checksum: "\(checksumA)"
            """)
        XCTAssertEqual(cfg.trimtest?.version, "v1.2.3")
        XCTAssertEqual(cfg.trimtest?.checksum, checksumA)
        XCTAssertEqual(cfg.trimtest?.repository, "trimtest/trimtest")
        XCTAssertEqual(cfg.imageLabels, ["trimtest", "trimtest-v1-2-3"])
    }

    func testRootTrimtestWithALatestVersionAdvertisesTheLatestLabel() throws {
        let cfg = try parse(
            """
            image: runner
            trimtest:
              version: latest
            """)
        XCTAssertEqual(cfg.trimtest?.isLatest, true)
        XCTAssertEqual(cfg.imageLabels, ["trimtest", "trimtest-latest"])
    }

    /// The original plan's spelling: `auto_update: true` says "follow releases", which is `version: latest`.
    func testAutoUpdateIsTheLatestVersionUnderAnotherName() throws {
        let cfg = try parse(
            """
            image: runner
            trimtest:
              auto_update: true
              version: latest
            """)
        XCTAssertEqual(cfg.trimtest?.version, "latest")
        XCTAssertEqual(cfg.trimtest?.isLatest, true)
    }

    func testAutoUpdateAloneImpliesLatest() throws {
        let cfg = try parse(
            """
            image: runner
            trimtest:
              auto_update: true
            """)
        XCTAssertEqual(cfg.trimtest?.version, "latest")
    }

    func testNoTrimtestLeavesEverythingUnchanged() throws {
        let cfg = try parse("image: runner\n")
        XCTAssertNil(cfg.trimtest)
        XCTAssertNil(cfg.imageLabels)
    }

    // MARK: - Container pools

    func testAPoolInheritsTheSectionReleaseAndThePoolsShareOneImage() throws {
        let cfg = try parse(
            """
            container:
              image: ci
              trimtest:
                version: "v1.2.3"
                checksum: "\(checksumA)"
            """)
        let pool = try XCTUnwrap(cfg.container?.effectivePools.first)
        XCTAssertEqual(pool.trimtest?.version, "v1.2.3")
        XCTAssertEqual(pool.labels, ["trimtest", "trimtest-v1-2-3"])
        XCTAssertEqual(cfg.container?.trimtest(forImage: "ci")?.version, "v1.2.3")
    }

    func testEachPoolCanPinItsOwnReleaseAndTheyGetDistinctLabels() throws {
        let cfg = try parse(
            """
            container:
              image: ci
              pools:
                v1:
                  labels: [linux, trimtest-v1]
                  trimtest:
                    version: "v1.2.3"
                    checksum: "\(checksumA)"
                v2:
                  image: ci-v2
                  labels: [linux, trimtest-v2]
                  trimtest:
                    version: "v2.0.0"
                    checksum: "\(checksumB)"
            """)
        let pools = try XCTUnwrap(cfg.container).pools
        XCTAssertEqual(pools.map(\.trimtest?.version), ["v1.2.3", "v2.0.0"])
        XCTAssertTrue(try XCTUnwrap(pools.first).labels?.contains("trimtest-v1-2-3") ?? false)
        XCTAssertTrue(try XCTUnwrap(pools.last).labels?.contains("trimtest-v2-0-0") ?? false)
        XCTAssertFalse(try XCTUnwrap(pools.first).labels?.contains("trimtest-v2-0-0") ?? true)
    }

    /// A pool that pins its own release must not inherit the labels generated for the section's release, or it would
    /// advertise a version it does not bake.
    func testAPoolOverridingTheSectionReleaseDropsTheSectionsGeneratedLabels() throws {
        let cfg = try parse(
            """
            container:
              trimtest:
                version: latest
              pools:
                pinned:
                  image: ci-pinned
                  trimtest:
                    version: "v1.2.3"
                    checksum: "\(checksumA)"
            """)
        let pool = try XCTUnwrap(cfg.container?.pools.first)
        XCTAssertEqual(pool.labels, ["trimtest", "trimtest-v1-2-3"])
        XCTAssertFalse(pool.labels?.contains("trimtest-latest") ?? true, "the section's release is not this pool's")
    }

    func testTwoPoolsSharingAnImageMustBakeTheSameRelease() {
        let message = message(
            """
            container:
              image: ci
              pools:
                v1:
                  labels: [linux, one]
                v2:
                  labels: [linux, two]
                  trimtest:
                    version: "v2.0.0"
                    checksum: "\(checksumB)"
            """)
        XCTAssertTrue(message?.contains("trimtest") ?? false, message ?? "no message")
    }

    func testAHandWrittenTrimtestLabelIsRefused() {
        let message = message(
            """
            container:
              image: ci
              pools:
                v1:
                  labels: [linux, trimtest-v1-2-3]
                  trimtest:
                    version: "v1.2.3"
                    checksum: "\(checksumA)"
            """)
        XCTAssertTrue(message?.contains("must not include 'trimtest-v1-2-3'") ?? false, message ?? "no message")
    }

    // MARK: - Docker

    func testDockerCarriesItsOwnRelease() throws {
        let cfg = try parse(
            """
            docker:
              image: ci-docker
              trimtest:
                version: "v1.2.3"
                checksum: "\(checksumA)"
            """)
        XCTAssertEqual(cfg.docker?.trimtest?.version, "v1.2.3")
    }

    // MARK: - Named Tart images

    func testANamedImageCarriesItsOwnReleaseAndLabels() throws {
        let cfg = try parse(
            """
            image: runner
            labels: [self-hosted, macos, arm64]
            images:
              - name: linux-runner
                base_image: ubuntu:24.04
                labels: [linux]
                trimtest:
                  version: "v1.2.3"
                  checksum: "\(checksumA)"
            """)
        let entry = try XCTUnwrap(cfg.images.first)
        XCTAssertEqual(entry.trimtest?.version, "v1.2.3")
        XCTAssertEqual(entry.labels, ["linux", "trimtest", "trimtest-v1-2-3"])
        // The top-level setting is the default image's: a named image does not inherit it.
        XCTAssertNil(cfg.trimtest)
    }

    /// Two images that name no `labels:` but bake releases whose tags sanitise to the same label would be
    /// indistinguishable: `v1.2.3-rc.1` and `v1.2.3-rc-1` both become `trimtest-v1-2-3-rc-1`.
    func testTwoImagesThatDeriveTheSameLabelSetAreRefused() {
        let message = message(
            """
            image: runner
            labels: [self-hosted, macos, arm64]
            images:
              - name: one
                trimtest:
                  version: "v1.2.3-rc.1"
                  checksum: "\(checksumA)"
              - name: two
                trimtest:
                  version: "v1.2.3-rc-1"
                  checksum: "\(checksumB)"
            """)
        XCTAssertTrue(message?.contains("duplicate another image's labels") ?? false, message ?? "no message")
    }

    /// The default image advertises the release's labels even when `image_labels:` writes none, so a named image that
    /// spells them out is a collision.
    func testARootReleaseCollidesWithANamedImageClaimingItsLabels() {
        let message = message(
            """
            image: runner
            trimtest:
              version: latest
            images:
              - name: other
                labels: [trimtest, trimtest-latest]
            """)
        XCTAssertTrue(
            message?.contains("duplicate the labels of images: other") ?? false, message ?? "no message")
    }

    // MARK: - Refusals

    func testVersionIsRequired() {
        let message = message(
            """
            trimtest:
              checksum: "\(checksumA)"
            """)
        XCTAssertTrue(message?.contains("trimtest.version is required") ?? false, message ?? "no message")
    }

    func testAPinnedReleaseRequiresAChecksum() {
        let message = message(
            """
            trimtest:
              version: "v1.2.3"
            """)
        XCTAssertTrue(message?.contains("trimtest.checksum is required") ?? false, message ?? "no message")
    }

    func testLatestRefusesAChecksum() {
        let message = message(
            """
            trimtest:
              version: latest
              checksum: "\(checksumA)"
            """)
        XCTAssertTrue(message?.contains("trimtest.checksum cannot be set") ?? false, message ?? "no message")
    }

    func testAChecksumMustBeASha256() {
        let message = message(
            """
            trimtest:
              version: "v1.2.3"
              checksum: "abc123"
            """)
        XCTAssertTrue(message?.contains("sha256:") ?? false, message ?? "no message")
    }

    func testAVersionMustBeAReleaseTag() {
        let message = message(
            """
            trimtest:
              version: "newest"
              checksum: "\(checksumA)"
            """)
        XCTAssertTrue(message?.contains("is not a release tag") ?? false, message ?? "no message")
    }

    func testAutoUpdateWithAPinnedVersionIsRefused() {
        let message = message(
            """
            trimtest:
              version: "v1.2.3"
              checksum: "\(checksumA)"
              auto_update: true
            """)
        XCTAssertTrue(message?.contains("auto_update") ?? false, message ?? "no message")
    }

    func testRepositoryMustBeOwnerSlashName() {
        let message = message(
            """
            trimtest:
              version: "v1.2.3"
              checksum: "\(checksumA)"
              repository: "trimtest"
            """)
        XCTAssertTrue(message?.contains("owner/name") ?? false, message ?? "no message")
    }

    func testABaseURLMustBeHTTPS() {
        let message = message(
            """
            trimtest:
              version: "v1.2.3"
              checksum: "\(checksumA)"
              base_url: "http://mirror.example.com/releases"
            """)
        XCTAssertTrue(message?.contains("https://") ?? false, message ?? "no message")
    }

    func testAnUnknownKeyInsideTrimtestIsStillReported() {
        let message = message(
            """
            trimtest:
              version: "v1.2.3"
              checksum: "\(checksumA)"
              checksums: "typo"
            """)
        XCTAssertTrue(message?.contains("checksums") ?? false, message ?? "no message")
    }

    // MARK: - Editors

    /// Rewriting the `container:` section (a base image change, a pool sheet save) writes every pool back: a pool's
    /// `trimtest:` block has to survive that, or editing an unrelated field would silently unbake the release.
    func testAPoolRewriteKeepsItsTrimtestBlock() {
        let pool = GeneralConfigEditor.Snapshot.ContainerPool(
            name: "v1", labels: ["linux"],
            trimtest: TrimtestSetting(version: "v1.2.3", checksum: checksumA))
        let text = pool.lines(indent: "    ").joined(separator: "\n")
        XCTAssertTrue(text.contains("trimtest:"), text)
        XCTAssertTrue(text.contains("version:") && text.contains("v1.2.3"), text)
        XCTAssertTrue(text.contains(checksumA), text)
    }

    func testTheContainerSectionRewriteKeepsItsTrimtestBlock() {
        let section = GeneralConfigEditor.Snapshot.Container(
            image: "ci", cpus: 4, memoryGB: 8,
            trimtest: TrimtestSetting(version: "latest"))
        let text = GeneralConfigEditor.sectionText(section)
        XCTAssertTrue(text.contains("trimtest:"), text)
        XCTAssertTrue(text.contains("version:") && text.contains("latest"), text)
    }

    func testAnImagesRewriteKeepsItsTrimtestBlock() {
        let image = KinhinConfig.ImageConfig(
            name: "linux-runner", labels: ["linux"],
            trimtest: KinhinConfig.TrimtestConfig(version: "v1.2.3", checksum: checksumA))
        let text = ImagesConfigEditor.sectionText([image])
        XCTAssertTrue(text.contains("trimtest:"), text)
        XCTAssertTrue(text.contains(checksumA), text)
    }

    /// `auto_update: true` alone is read as `latest`, so a carried block still writes a version.
    func testARawBlockWithoutAVersionButWithAutoUpdateCarriesLatest() {
        let carried = KinhinConfig.TrimtestConfig(raw: .init(version: nil, checksum: nil, autoUpdate: true))
        XCTAssertEqual(carried?.version, "latest")
    }

    // MARK: - Labels

    func testVersionLabelsAreSanitised() {
        let config = KinhinConfig.TrimtestConfig(
            version: "v1.2.3-rc.1", checksum: "sha256:" + String(repeating: "c", count: 64))
        XCTAssertEqual(config.versionLabel, "v1-2-3-rc-1")
        XCTAssertEqual(config.labels, ["trimtest", "trimtest-v1-2-3-rc-1"])
    }

    func testReleaseURLsFollowGitHubOrTheMirror() {
        let pinned = KinhinConfig.TrimtestConfig(
            version: "v1.2.3", checksum: "sha256:" + String(repeating: "c", count: 64))
        XCTAssertEqual(
            pinned.releaseURLPrefix, "https://github.com/trimtest/trimtest/releases/download/v1.2.3")
        XCTAssertEqual(
            KinhinConfig.TrimtestConfig(version: "latest").releaseURLPrefix,
            "https://github.com/trimtest/trimtest/releases/latest/download")
        XCTAssertEqual(
            KinhinConfig.TrimtestConfig(
                version: "v1.2.3", checksum: checksumA, repository: "acme/trimtest",
                baseURL: "https://mirror.example.com/releases/"
            ).releaseURLPrefix,
            "https://mirror.example.com/releases/download/v1.2.3")
    }
}
