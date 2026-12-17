import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class LinuxOnlyTests: XCTestCase {
    private let linux = try! ConfigLoader.parse(
        """
        accounts:
          - name: github
            forge: github
            scope: "acme/widgets"
        labels: [a]
        docker:
          image: "kinhin-ci-linux"
        """)
    #if os(macOS)
        // A Mac-only config is refused on a Linux host, so this fixture exists only where the Mac rules apply.
        private let macOnly = try! ConfigLoader.parse(
            """
            accounts:
              - name: github
                forge: github
                scope: "acme/widgets"
            labels: [a]
            """)
    #endif

    func testHasLinuxRuntime() {
        XCTAssertTrue(linux.hasLinuxRuntime)
        #if os(macOS)
            XCTAssertFalse(macOnly.hasLinuxRuntime)
        #endif
    }

    func testLinuxOnlyEngineRunsWithoutTart() async throws {
        let engine = FleetEngine(
            config: linux, github: FakeGitHub(), tart: UnavailableTart(),
            store: makeTestStore(), ssh: FakeSSH(), host: testHost)
        await engine.start()
        // The engine starts; nothing throws for the missing tart.
        try await engine.reconcileOnce()
        await engine.stop()
    }

    func testUnavailableTartFailsClearlyAndListsNothing() async {
        let tart = UnavailableTart()
        let vms = try? await tart.list()
        XCTAssertEqual(vms?.count, 0, "recovery finds no tart VMs")
        do { try await tart.clone(source: "a", to: "b"); XCTFail() } catch {
            XCTAssertTrue(error.localizedDescription.contains("tart not found"))
        }
    }

    func testChecklistIsReadyWithoutTartWhenDockerIsConfigured() async {
        let status = await SetupStatusComputer(
            clt: .ok(version: "15"), tartHealth: .missing, tartList: [], config: .loaded(linux),
            // Keyed by account NAME ("github"), not forge — an unlisted
            // account falls back to probing the real Keychain.
            accountTokensStored: ["github": true], dockerHealth: .ready, dockerImages: ["kinhin-ci-linux"]
        ).compute()
        XCTAssertFalse(status.checks.first { $0.id == "tart" }!.ok, "tart itself is still reported as missing")
        XCTAssertTrue(
            status.ready, "but it no longer blocks a Linux-only fleet: \(status.checks.filter { !$0.ok }.map(\.id))")
    }

    #if os(macOS)
        func testChecklistStillNeedsTartForAMacOnlyConfig() async {
            let status = await SetupStatusComputer(
                clt: .ok(version: "15"), tartHealth: .missing, tartList: [], config: .loaded(macOnly),
                accountTokensStored: ["github": true]
            ).compute()
            XCTAssertFalse(status.ready)
        }
    #endif
}
