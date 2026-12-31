import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A mixed fleet whose default runtime is not Tart: a job that asks for a Tart image's label goes to Tart, because no
/// runner of the default runtime could ever take it.
final class ImageLabelRoutingTests: XCTestCase {
    /// macOS base image `xcode` with two labels of its own; Apple containers take unmatched jobs.
    private static func config(
        defaultRuntime: RuntimeID = .appleContainer, containerLabels: [String] = ["linux", "large"],
        pools: [KinhinConfig.ContainerConfig.Pool] = [], images: [KinhinConfig.ImageConfig] = [],
        baseImage: String? = nil, routes: [KinhinConfig.RuntimeConfig.Route] = []
    ) -> KinhinConfig {
        var cfg = makeTestConfig()
        cfg.labels = ["self-hosted", "arm64", "macos"]
        cfg.image = "xcode"
        cfg.baseImage = baseImage
        cfg.imageLabels = ["xcode", "kinhin-xcode"]
        cfg.images = images
        cfg.container = .init(
            image: "kinhin-ci-linux", cpus: 2, memoryGB: 4, labels: containerLabels, platform: .arm64, pools: pools)
        cfg.runtimes = .init(
            defaultRuntime: defaultRuntime, budget: ["tart": 0.5, "appleContainer": 0.5], routes: routes)
        return cfg
    }

    private static func runtime(_ labels: [String]?, _ cfg: KinhinConfig) -> RuntimeID {
        RuntimeConfigModel(config: cfg).runtime(
            for: ForgeJob(name: "ci / build", runnerName: nil, repository: "acme/widgets", labels: labels))
    }

    func testAJobAskingForTheBaseImagesLabelGoesToTart() {
        let cfg = Self.config()
        XCTAssertEqual(Self.runtime(["kinhin-xcode"], cfg), .tart, "one of the image's labels is enough")
        XCTAssertEqual(Self.runtime(["xcode", "kinhin-xcode"], cfg), .tart)
        XCTAssertEqual(Self.runtime(["self-hosted", "macOS", "Kinhin-Xcode"], cfg), .tart, "labels ignore case")
    }

    func testAJobAskingForANamedImagesLabelsGoesToTart() {
        let cfg = Self.config(images: [.init(name: "beta", labels: ["xcode-beta", "nightly"])])
        XCTAssertEqual(Self.runtime(["self-hosted", "xcode-beta", "nightly"], cfg), .tart)
        XCTAssertEqual(
            Self.runtime(["xcode-beta"], cfg), .appleContainer,
            "a named image starts only for a job with all its labels, so a VM of the base image would be useless")
    }

    func testOtherJobsStillGoToTheDefaultRuntime() {
        let cfg = Self.config()
        XCTAssertEqual(Self.runtime(nil, cfg), .appleContainer)
        XCTAssertEqual(Self.runtime(["self-hosted"], cfg), .appleContainer)
        XCTAssertEqual(Self.runtime(["linux", "large"], cfg), .appleContainer)
        XCTAssertEqual(
            Self.runtime(["kinhin-xcode", "gpu"], cfg), .appleContainer, "no Tart runner has every label it asks for")
    }

    func testALabelTheDefaultRuntimeServesTooStaysThere() {
        XCTAssertEqual(Self.runtime(["xcode"], Self.config(containerLabels: ["xcode"])), .appleContainer)
        let pools: [KinhinConfig.ContainerConfig.Pool] = [
            .init(name: "a", image: "i", cpus: 2, memoryGB: 4, labels: ["linux"], platform: .arm64),
            .init(name: "b", image: "i", cpus: 2, memoryGB: 4, labels: ["xcode"], platform: .arm64),
        ]
        XCTAssertEqual(Self.runtime(["xcode"], Self.config(pools: pools)), .appleContainer, "one of its pools does")
        XCTAssertEqual(Self.runtime(["kinhin-xcode"], Self.config(pools: pools)), .tart, "none of its pools does")
    }

    func testRoutesAndPoolMarkersStillWin() {
        let routed = Self.config(routes: [.init(pattern: "acme/widgets", runtime: .appleContainer)])
        XCTAssertEqual(Self.runtime(["kinhin-xcode"], routed), .appleContainer)
        XCTAssertEqual(Self.runtime(["kinhin-xcode", "kinhin-container"], Self.config()), .appleContainer)
    }

    func testALinuxImageTakesNoMacOSJob() {
        let cfg = Self.config(baseImage: "ghcr.io/cirruslabs/ubuntu:latest")
        XCTAssertEqual(Self.runtime(["kinhin-xcode"], cfg), .tart)
        XCTAssertEqual(Self.runtime(["macos", "kinhin-xcode"], cfg), .appleContainer, "its runners drop `macos`")
    }

    func testWithoutATartPoolTheDefaultRuntimeKeepsTheJob() {
        var cfg = Self.config()
        cfg.runtimes?.tartEnabled = false
        XCTAssertEqual(Self.runtime(["kinhin-xcode"], cfg), .appleContainer)
        cfg.runtimes = nil  // a single-pool fleet
        XCTAssertEqual(Self.runtime(["kinhin-xcode"], cfg), .appleContainer)
    }

    /// The whole pass: the queued job starts a VM of the base image, not a container.
    func testTheEngineStartsAMacOSVMForTheJob() async throws {
        let github = FakeGitHub()
        github.queueDepth = 1
        github.queueExtraLabels = ["kinhin-xcode"]
        let shell = ContainerFakingShell()
        shell.setImages(["kinhin-ci-linux"])
        let engine = FleetEngine(
            config: Self.config(), github: github, tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, containerShell: shell,
            dependencies: .init(tokenLoader: { _, _ in "t" }, exitWatchInterval: .milliseconds(20)))
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.map(\.runtimeID), [.tart])
    }
}
