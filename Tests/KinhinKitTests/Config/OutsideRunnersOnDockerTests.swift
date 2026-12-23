import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Where `strict` serves Bitbucket from a runner outside its Docker containers: on a Linux host with that pairing
/// served, and never on macOS, where every container shares one VM.
final class OutsideRunnersOnDockerTests: XCTestCase {
    private static let macOSOnly: Set<StepPairing> = [.bitbucketMacOSTart]
    private static let withDocker = macOSOnly.union([.bitbucketDocker])
    private static let everything = StepPairings.liveTested.union([.bitbucketDocker])

    private func config(dockerEnabled: Bool = true) -> KinhinConfig {
        var config = makeTestConfig()
        config.isolation = nil
        config.accounts = [.init(name: "bb", forge: .bitbucket, scope: "acme/web")]
        config.hostRunsTart = false
        config.docker = .init(image: "kinhin-ci", enabled: dockerEnabled)
        return config
    }

    // MARK: - The matrix

    func testOnALinuxHostWithThePairingServedDockerServesTheAccount() {
        let linux = config()
        XCTAssertTrue(linux.outsideRunnersOnDocker(served: Self.withDocker, isMacOSHost: false))
        XCTAssertNil(linux.outsideRunnerRefusal(account: "bb", served: Self.withDocker, isMacOSHost: false))
        XCTAssertNil(StrictRefusal.outsideRunner(on: .docker, served: Self.withDocker, isMacOSHost: false))
        XCTAssertNil(StrictRefusal.docker(isMacOSHost: false))
    }

    func testOnALinuxHostWithoutThePairingTheAccountIsRefused() throws {
        let linux = config()
        XCTAssertFalse(linux.outsideRunnersOnDocker(served: Self.macOSOnly, isMacOSHost: false))
        XCTAssertEqual(
            linux.outsideRunnerRefusal(account: "bb", served: Self.macOSOnly, isMacOSHost: false),
            .outsideRunnerWithoutPool(served: Self.macOSOnly, isMacOSHost: false))
        let onDocker = try XCTUnwrap(
            StrictRefusal.outsideRunner(on: .docker, served: Self.macOSOnly, isMacOSHost: false))
        XCTAssertEqual(
            onDocker.reasons,
            [
                "a Bitbucket runner in a container shares it with its steps, which can read its OAuth secret there; "
                    + "only macOS Tart VMs keep the runner apart"
            ])
        XCTAssertFalse(config(dockerEnabled: false).outsideRunnersOnDocker(served: Self.withDocker, isMacOSHost: false))
    }

    func testOnMacOSDockerIsAlwaysRefused() throws {
        let mac = config()
        for served in [Self.macOSOnly, Self.withDocker, Self.everything] {
            XCTAssertFalse(mac.outsideRunnersOnDocker(served: served, isMacOSHost: true))
            XCTAssertNotNil(StrictRefusal.outsideRunner(on: .docker, served: served, isMacOSHost: true), "\(served)")
            XCTAssertNotNil(mac.outsideRunnerRefusal(account: "bb", served: served, isMacOSHost: true), "\(served)")
            XCTAssertFalse(StrictRefusal.outsidePlaces(served, isMacOSHost: true).contains("Docker"))
        }
        XCTAssertEqual(
            StrictRefusal.docker(isMacOSHost: true),
            StrictRefusal(reasons: ["the Docker runtime on macOS puts every runner in one shared VM"]))
        let entries = mac.strictRefusedEntries(isMacOSHost: true).map(\.key)
        XCTAssertTrue(entries.contains("docker"), "\(entries)")
        XCTAssertTrue(entries.contains("accounts.bb"), "\(entries)")
    }

    // MARK: - What it says

    func testTheRefusalsNameDockerOnlyOnALinuxHost() throws {
        XCTAssertEqual(
            StrictRefusal.outsidePlaces(Self.withDocker, isMacOSHost: false), "macOS Tart VMs or Docker containers")
        XCTAssertEqual(
            StrictRefusal.outsidePlaces(Self.withDocker, one: true, isMacOSHost: false),
            "a macOS Tart VM or a Docker container")
        XCTAssertEqual(
            StrictRefusal.outsidePlaces(Self.everything, isMacOSHost: false),
            "Tart VMs, Apple containers or Docker containers")
        XCTAssertEqual(StrictRefusal.outsidePlaces(Self.everything, isMacOSHost: true), "Tart VMs or Apple containers")

        let host = try XCTUnwrap(StrictRefusal.outsideRunner(on: .host, served: Self.withDocker, isMacOSHost: false))
        XCTAssertTrue(host.remedy.hasPrefix("Route its jobs to a macOS Tart VM or a Docker container, or set"))

        let withoutPool = StrictRefusal.outsideRunnerWithoutPool(served: Self.withDocker, isMacOSHost: false)
        XCTAssertEqual(
            withoutPool.errorDescription,
            "isolation: strict refuses this: strict Bitbucket jobs run only in macOS Tart VMs or Docker containers, "
                + "and this fleet has no Tart pool and no Docker pool. Give the fleet a Tart pool (a runtimes: section, "
                + "with tart on) on a Mac, or a docker: section on this Linux host, or set isolation: shared to use it "
                + "(docs/isolation.md)")
        XCTAssertEqual(
            StrictRefusal.outsideRunnerWithoutPool(served: Self.everything, isMacOSHost: false).reasons,
            [
                "strict Bitbucket jobs run only in Tart VMs, Apple containers or Docker containers, and this fleet has "
                    + "no Tart pool, no Apple container pool that strict allows and no Docker pool"
            ])
        // On macOS the wording is what it always was.
        XCTAssertEqual(
            StrictRefusal.outsideRunnerWithoutPool(served: Self.withDocker, isMacOSHost: true),
            StrictRefusal.outsideRunnerWithoutPool(served: Self.macOSOnly, isMacOSHost: true))
    }

    func testTheDoctorNamesNoDockerEntryWhereDockerServes() {
        var both = config()
        both.hostRunsTart = true
        both.runtimes = .init(routes: [.init(pattern: "acme/web", runtime: .host)], tartEnabled: true)
        let linux = both.strictOutsideRefusedEntries(dockerRefused: false, isMacOSHost: false)
        // Under the build's own pairings Docker waits for its live run, so it is named; served, it would not be.
        XCTAssertEqual(
            linux.map(\.key).contains("accounts.bb on docker"), !StepPairings.served.contains(.bitbucketDocker))
        XCTAssertTrue(linux.map(\.key).contains("accounts.bb on host"))
        XCTAssertTrue(linux.allSatisfy(\.isPartial))
    }

    // MARK: - docker.disk_gb

    func testDiskGBSizesTheStepFoldersAndSurvivesAnEdit() throws {
        let text = """
            accounts:
              - name: bb
                forge: bitbucket
                scope: "acme/web"
            docker:
              image: "img"
              disk_gb: 2
            """
        let config = try ConfigLoader.parse(text, host: .linux)
        XCTAssertEqual(config.docker?.diskGB, 2)
        XCTAssertNil(
            try ConfigLoader.parse(text.replacingOccurrences(of: "\n  disk_gb: 2", with: ""), host: .linux)
                .docker?.diskGB)
        XCTAssertThrowsError(
            try ConfigLoader.parse(text.replacingOccurrences(of: "disk_gb: 2", with: "disk_gb: 0"), host: .linux)
        ) { XCTAssertTrue("\($0)".contains("docker.disk_gb must be >= 1"), "\($0)") }
        let snapshot = try XCTUnwrap(GeneralConfigEditor.snapshot(from: text).docker)
        XCTAssertEqual(snapshot.diskGB, 2)
        XCTAssertTrue(GeneralConfigEditor.sectionText(snapshot).contains("\n  disk_gb: 2"))
    }
}
