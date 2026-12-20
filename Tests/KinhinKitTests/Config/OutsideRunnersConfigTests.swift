import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Where `strict` serves Bitbucket from outside the guest, and what it says where it cannot.
final class OutsideRunnersConfigTests: XCTestCase {
    private func config(isolation: IsolationMode? = nil) -> KinhinConfig {
        var config = makeTestConfig()
        config.isolation = isolation
        config.accounts = [.init(name: "bb", forge: .bitbucket, scope: "acme/web")]
        config.hostRunsTart = true
        return config
    }

    private func refused(_ config: KinhinConfig) -> [String] {
        config.strictRefusedEntries(isMacOSHost: true).map(\.key)
    }

    func testOnlyStrictBitbucketNeedsIt() {
        var strict = config()
        strict.accounts.append(.init(name: "github", forge: .github, scope: "acme/widgets"))
        XCTAssertEqual(strict.outsideRunnerAccounts, ["bb"])
        XCTAssertFalse(strict.needsOutsideRunner(account: nil))
        XCTAssertNil(strict.strictForgeRefusal(account: "bb"))
        XCTAssertEqual(refused(strict), [])
        XCTAssertEqual(config(isolation: .shared).outsideRunnerAccounts, [])
    }

    func testWithoutTartTheAccountIsRefused() throws {
        var strict = config()
        strict.hostRunsTart = false
        XCTAssertEqual(strict.strictForgeRefusal(account: "bb"), .outsideRunnerWithoutTart)
        XCTAssertEqual(refused(strict), ["accounts.bb"])

        var containers = config()
        containers.container = .init(image: "kinhin-ci")
        XCTAssertEqual(
            containers.strictForgeRefusal(account: "bb"), .outsideRunnerWithoutTart, "one pool, no runtimes:")
    }

    func testLinuxImagesAreRefusedByBaseNameOrLabel() {
        var strict = config()
        strict.baseImage = "ghcr.io/cirruslabs/ubuntu:latest"
        XCTAssertEqual(strict.strictForgeRefusal(account: "bb"), .outsideRunnerOnLinuxVM, "its only image")

        strict.images = [.init(name: "mac", baseImage: nil, labels: ["xcode"], warmPool: 0)]
        XCTAssertNil(strict.strictForgeRefusal(account: "bb"))
        XCTAssertEqual(strict.outsideRefusedImages(account: "bb"), [""])
        XCTAssertEqual(refused(strict), ["accounts.bb on image \(strict.image)"])

        var labelled = config()
        labelled.accounts[0].labels = ["linux"]
        XCTAssertEqual(labelled.strictForgeRefusal(account: "bb"), .outsideRunnerOnLinuxVM)
        XCTAssertNotNil(config().outsideRunnerRefusal(account: "bb", linuxImages: [""]), "as Tart said")
    }

    func testOtherRuntimesAreNamedWithoutFailingTheDoctor() throws {
        var strict = config()
        strict.container = .init(image: "kinhin-ci")
        strict.runtimes = .init(routes: [.init(pattern: "acme/web", runtime: .host)], tartEnabled: true)
        let entries = strict.strictRefusedEntries(isMacOSHost: true)
        XCTAssertEqual(entries.map(\.key), ["accounts.bb on container", "accounts.bb on host"])
        XCTAssertTrue(entries.allSatisfy(\.isPartial))
        XCTAssertTrue(entries[0].refusal.reasons[0].contains("container"))
        XCTAssertTrue(entries[1].refusal.reasons[0].contains("host"))

        let report = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: strict, softnetInstalled: true, isMacOSHost: true))
        XCTAssertTrue(report.ok)
        XCTAssertTrue(report.warnings.contains { $0.hasPrefix("accounts.bb on container") })
    }

    func testTheDoctorNamesTheMissingRunnerAndItsRepair() throws {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent("no-agent-\(UUID().uuidString)")
        XCTAssertNil(DoctorReportBuilder.outsideAgentMissing(config: config(isolation: .shared), agentDirectory: empty))
        let missing = try XCTUnwrap(
            DoctorReportBuilder.outsideAgentMissing(config: config(), agentDirectory: empty))
        XCTAssertTrue(missing.contains("kinhin setup repair host-agent"), missing)
        let report = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: config(), softnetInstalled: true, isMacOSHost: true, outsideAgentMissing: missing))
        XCTAssertFalse(report.ok)
        XCTAssertEqual(report.fix, missing)
    }

    func testTheHostAgentRepairInstallsTheBitbucketRunner() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("agents-\(UUID().uuidString)")
        func script(_ forges: Set<ForgeID>) -> String {
            HostAgentInstaller(agentDir: directory, arm64: true, including: forges)
                .installScript(.init(github: "1", gitea: "1"))
        }
        XCTAssertTrue(script([.bitbucket]).contains("bitbucket-runner/jdk/Contents/Home/bin/java"))
        XCTAssertFalse(script([]).contains("bitbucket-runner"))
    }
}
