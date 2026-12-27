import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A recipe for each kind of image: which script applies, which digest is recorded, and what can't be shared.
final class RecipeBuilderTests: XCTestCase {
    private let digest = "sha256:" + String(repeating: "a1", count: 32)
    private let tahoe = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
    private let ubuntu = "ghcr.io/cirruslabs/ubuntu:latest"

    /// Scripts are read by path, so each test sees which one was picked.
    private func builder(_ config: KinhinConfig, baked: [String: String] = [:]) -> RecipeBuilder {
        RecipeBuilder(
            config: config,
            record: { [digest] key in
                baked[key].map {
                    BakedImageRecord(
                        image: key, source: $0, digests: [digest], bakedAt: Date(timeIntervalSince1970: 0),
                        toolchains: nil)
                }
            },
            readScript: { path in path.map { ($0, "script of \($0)") } })
    }

    private func config(_ yaml: String, host: HostFacts = .macOS()) throws -> KinhinConfig {
        try ConfigLoader.parse(yaml, host: host)
    }

    private func message(_ body: () throws -> Void) -> String {
        do {
            try body()
            return ""
        } catch { return error.localizedDescription }
    }

    // MARK: - Tart

    func testThePrimaryImageTakesTheScriptOfItsGuest() throws {
        var config = KinhinConfig.default
        config.image = "main"
        config.hostRunsTart = true
        config.imageLabels = ["xcode"]
        config.toolchains = .init(specs: ["node@22"])
        config.tart.macOSProvisionScript = "/mac.sh"
        config.tart.linuxProvisionScript = "/linux.sh"
        config.baseImage = tahoe
        let mac = try builder(config).build(.tartPrimary)
        XCTAssertEqual(mac.recipe.guest, .macOS)
        XCTAssertEqual(mac.scriptPath, "/mac.sh")
        XCTAssertEqual(mac.recipe.provisionScript, "script of /mac.sh")
        XCTAssertEqual(mac.recipe.labels, ["xcode"])
        XCTAssertEqual(mac.recipe.toolchains, .init(specs: ["node@22"]))
        config.baseImage = ubuntu
        let linux = try builder(config).build(.tartPrimary)
        XCTAssertEqual(linux.recipe.guest, .linux)
        XCTAssertEqual(linux.scriptPath, "/linux.sh")
    }

    func testAnEntrysOwnScriptReplacesTheSharedOne() throws {
        var config = KinhinConfig.default
        config.tart.macOSProvisionScript = "/mac.sh"
        config.toolchains = .init(specs: ["go@1.23.4"])
        config.images = [
            .init(name: "own", baseImage: tahoe, labels: ["a"], provisionScript: "/own.sh"),
            .init(name: "shared", baseImage: tahoe, labels: ["b"]),
        ]
        XCTAssertEqual(try builder(config).build(.tartImage("own")).scriptPath, "/own.sh")
        let shared = try builder(config).build(.tartImage("shared"))
        XCTAssertEqual(shared.scriptPath, "/mac.sh")
        XCTAssertNil(shared.recipe.toolchains, "an entry doesn't take the main image's toolchains")
        XCTAssertTrue(message { _ = try builder(config).build(.tartImage("nope")) }.contains("own, shared"))
    }

    func testAShortCuratedNameAndNoBaseStandForTheirReference() throws {
        var config = KinhinConfig.default
        config.images = [.init(name: "a", baseImage: "macos-tahoe-xcode"), .init(name: "b")]
        XCTAssertEqual(try builder(config).build(.tartImage("a")).recipe.base.reference, tahoe)
        XCTAssertEqual(
            try builder(config).build(.tartImage("b")).recipe.base.reference, TartBaseImage.defaultReference)
    }

    func testABaseOnlyThisMachineHasIsRefused() throws {
        for base in ["my-golden-vm", "localhost:5000/ci/mac:1", "127.0.0.1/ci/mac"] {
            var config = KinhinConfig.default
            config.images = [.init(name: "a", baseImage: base)]
            let text = message { _ = try builder(config).build(.tartImage("a"), guest: .macOS) }
            XCTAssertTrue(text.contains("only on this machine") && text.contains("published"), "\(base): \(text)")
        }
        var config = KinhinConfig.default
        config.docker = .init(image: "kinhin-ci-linux", baseImage: "kinhin-ci-linux")
        XCTAssertTrue(message { _ = try builder(config).build(.docker) }.contains("only on this machine"))
    }

    func testAnUnknownGuestIsAskedForAndAKnownOneNotOverruled() throws {
        var config = KinhinConfig.default
        config.tart.linuxProvisionScript = "/linux.sh"
        config.images = [.init(name: "a", baseImage: "ghcr.io/acme/runner:1"), .init(name: "b", baseImage: tahoe)]
        XCTAssertTrue(message { _ = try builder(config).build(.tartImage("a")) }.contains("--guest"))
        XCTAssertEqual(try builder(config).build(.tartImage("a"), guest: .linux).scriptPath, "/linux.sh")
        XCTAssertTrue(message { _ = try builder(config).build(.tartImage("b"), guest: .linux) }.contains("contradicts"))
    }

    // MARK: - Digests

    func testTheDigestIsThePinElseTheRecordedBakeOfTheSameSource() throws {
        var config = KinhinConfig.default
        config.images = [.init(name: "a", baseImage: tahoe)]
        let recorded = try builder(config, baked: ["a": tahoe]).build(.tartImage("a"))
        XCTAssertEqual(recorded.recipe.base, .init(reference: tahoe, digest: digest))
        XCTAssertEqual(recorded.notes, [])

        let other = try builder(config, baked: ["a": ubuntu]).build(.tartImage("a"))
        XCTAssertNil(other.recipe.base.digest, "that bake was of another base")
        XCTAssertEqual(other.notes.count, 1)

        let pin = "sha256:" + String(repeating: "f0", count: 32)
        config.images = [.init(name: "a", baseImage: "\(tahoe)@\(pin)")]
        let pinned = try builder(config, baked: ["a": tahoe]).build(.tartImage("a"))
        XCTAssertEqual(pinned.recipe.base, .init(reference: tahoe, digest: pin))
    }

    // MARK: - Containers

    func testTheContainerSectionAndItsPools() throws {
        let config = try config(
            """
            container:
              image: kinhin-one
              base_image: ubuntu:24.04
              platform: linux/amd64
              docker: true
              labels: [big]
              provision_script: /section.sh
              toolchains: {specs: [node@22]}
            """)
        let one = try builder(config, baked: ["container:kinhin-one": "ubuntu:24.04"]).build(.container(pool: nil))
        XCTAssertEqual(one.recipe.runtime, .container)
        XCTAssertEqual(one.recipe.platform, .amd64)
        XCTAssertEqual(one.recipe.dockerInside, true)
        XCTAssertEqual(one.recipe.labels, ["big"])
        XCTAssertEqual(one.recipe.base.digest, digest)
        XCTAssertEqual(one.scriptPath, "/section.sh")
        XCTAssertTrue(message { _ = try builder(config).build(.container(pool: "x")) }.contains("no container pools"))

        let pools = try self.config(
            """
            container:
              provision_script: /section.sh
              pools:
                own: {image: kinhin-own, base_image: "debian:12", labels: [a], provision_script: /own.sh}
                plain: {image: kinhin-plain, labels: [b]}
            """)
        let own = try builder(pools).build(.container(pool: "own"))
        XCTAssertEqual(own.scriptPath, "/own.sh")
        XCTAssertEqual(own.recipe.base.reference, "debian:12")
        XCTAssertNil(own.recipe.dockerInside)
        let plain = try builder(pools).build(.container(pool: "plain"))
        XCTAssertEqual(plain.scriptPath, "/section.sh")
        XCTAssertEqual(plain.recipe.base.reference, LinuxBaseImage.defaultReference)
        XCTAssertTrue(message { _ = try builder(pools).build(.container(pool: nil)) }.contains("own, plain"))
    }

    func testTheDockerSection() throws {
        let config = try config(
            """
            docker:
              image: kinhin-ci-linux
              base_image: registry.example.com:5000/ci/base
              platform: linux/arm64
              provision_script: /docker.sh
            """, host: .linux)
        let result = try builder(config, baked: ["docker:kinhin-ci-linux": "registry.example.com:5000/ci/base"])
            .build(.docker)
        XCTAssertEqual(result.recipe.base, .init(reference: "registry.example.com:5000/ci/base", digest: digest))
        XCTAssertEqual(result.recipe.platform, .arm64)
        XCTAssertEqual(result.recipe.labels, [])
        XCTAssertEqual(result.scriptPath, "/docker.sh")
        XCTAssertNoThrow(try RecipeDocument(result.recipe))
        XCTAssertTrue(message { _ = try builder(.default).build(.docker) }.contains("no docker: section"))
    }

    func testAnImageBuiltElsewhereGetsAWarning() throws {
        var config = KinhinConfig.default
        func warns(_ image: String, base: String? = nil) throws -> Bool {
            config.docker = .init(image: image, baseImage: base)
            return try builder(config).build(.docker).notes.contains { $0.contains("If you built \(image) yourself") }
        }
        XCTAssertTrue(try warns("ghcr.io/acme/ci:1"))
        XCTAssertFalse(try warns("ghcr.io/acme/ci:1", base: "ubuntu:24.04"))
        XCTAssertFalse(try warns("ghcr.io/acme/kinhin-ci-linux"))
        XCTAssertFalse(try warns("kinhin-ci-linux"))
    }
}
