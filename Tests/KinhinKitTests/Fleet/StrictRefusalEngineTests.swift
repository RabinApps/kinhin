import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A pool `isolation: strict` refuses is left out of the plan: its jobs wait, and nothing fails to start.
final class StrictRefusalEngineTests: XCTestCase {
    private func makeEngine(shell: ContainerFakingShell, github: FakeGitHub) -> FleetEngine {
        var config = makeTestConfig()
        config.isolation = nil  // strict
        config.container = .init(
            image: "kinhin-ci-linux",
            pools: [
                .init(name: "plain", image: "kinhin-ci-linux", labels: ["linux"]),
                .init(name: "wide", image: "kinhin-ci-linux", labels: ["linux", "wide"], flags: ["--ssh"]),
            ])
        shell.setImages(["kinhin-ci-linux"])
        let dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20))
        return FleetEngine(
            config: config, github: github, tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            containerShell: shell, dependencies: dependencies)
    }

    func testARefusedPoolsJobWaitsAndTheStatusSaysWhy() async throws {
        let shell = ContainerFakingShell()
        let github = FakeGitHub()
        github.queueDepth = 1
        github.queueExtraLabels = ["linux", "wide"]
        let engine = makeEngine(shell: shell, github: github)

        try await engine.reconcileOnce()

        let status = await engine.status()
        XCTAssertTrue(status.records.isEmpty, "\(status.records)")
        XCTAssertFalse(shell.argvSnapshot().contains { $0.contains("run") })
        let alert = try XCTUnwrap(status.alerts?.first { $0.source == "isolation" })
        XCTAssertTrue(alert.message.contains("container.pools.wide"), alert.message)
    }

    func testTheOtherPoolStillStartsOnItsOwnNetwork() async throws {
        let shell = ContainerFakingShell()
        let github = FakeGitHub()
        github.queueDepth = 1
        github.queueExtraLabels = ["linux"]
        let engine = makeEngine(shell: shell, github: github)

        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { shell.argvSnapshot().contains { $0.contains("--detach") } }

        let run = try XCTUnwrap(shell.argvSnapshot().first { $0.contains("--detach") })
        XCTAssertTrue(run.contains("--network"), "\(run)")
    }
}
