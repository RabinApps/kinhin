import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Where `strict` serves Bitbucket from outside the guest, and what it says where it cannot.
final class OutsideRunnersConfigTests: XCTestCase {
    /// A build that serves Bitbucket steps in macOS Tart VMs only, as before the Linux and container live runs.
    private static let macOSOnly: Set<StepPairing> = [.bitbucketMacOSTart]
    private static let withLinux = macOSOnly.union([.bitbucketLinuxTart])
    private static let withContainers = macOSOnly.union([.bitbucketAppleContainer])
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
        XCTAssertNil(containers.strictForgeRefusal(account: "bb"), "a container pool serves it")
        XCTAssertEqual(
            containers.outsideRunnerRefusal(account: "bb", served: Self.macOSOnly),
            .outsideRunnerWithoutPool(served: Self.macOSOnly), "without container steps: one pool, no runtimes:")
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

    /// Linux step VMs passed their live run, so the default serves a labelled Linux image. Without them, every Linux
    /// image is refused and the refusal says why.
    func testLinuxStepsAreOnAndWithoutThemTheRefusalSaysWhy() throws {
        XCTAssertTrue(StepPairings.liveTested.contains(.bitbucketLinuxTart))
        XCTAssertTrue(OutsideRunner.servesLinuxSteps)
        var strict = config()
        strict.baseImage = "ghcr.io/cirruslabs/ubuntu:latest"
        strict.labels = ["linux"]
        XCTAssertEqual(strict.outsideRefusedImages(account: "bb"), [])
        XCTAssertEqual(strict.outsideRefusedImages(account: "bb", served: Self.macOSOnly), [""])
        let refusal = StrictRefusal.outsideImageRefusal(served: Self.macOSOnly)
        XCTAssertTrue(refusal.reasons[0].contains("live run"), refusal.reasons[0])
        XCTAssertTrue(refusal.remedy.contains("macOS Tart VM"), refusal.remedy)
    }

    /// Once on, an image is refused only where its system and the label its runner is created with disagree.
    func testWithLinuxStepsALinuxImageNeedsALinuxLabel() {
        var strict = config()
        strict.baseImage = "ghcr.io/cirruslabs/ubuntu:latest"
        strict.images = [
            .init(name: "mac", baseImage: nil, labels: ["xcode"], warmPool: 0),
            .init(name: "noble", baseImage: "ghcr.io/cirruslabs/ubuntu:24.04", labels: ["linux"], warmPool: 0),
            .init(name: "mislabelled", baseImage: nil, labels: ["linux"], warmPool: 0),
        ]
        XCTAssertEqual(strict.outsideRefusedImages(account: "bb", served: Self.withLinux), ["", "mislabelled"])
        XCTAssertEqual(
            strict.outsideRefusedImages(account: "bb", linuxImages: ["mac"], served: Self.withLinux),
            ["", "mac", "mislabelled"], "Linux as Tart said, without the label")
        XCTAssertEqual(
            strict.outsideRefusedImages(account: "bb", served: Self.macOSOnly), ["", "noble", "mislabelled"])

        var linuxOnly = config()
        linuxOnly.baseImage = "ghcr.io/cirruslabs/ubuntu:latest"
        XCTAssertEqual(
            linuxOnly.outsideRunnerRefusal(account: "bb", served: Self.withLinux),
            .outsideImageRefusal(served: Self.withLinux))
        linuxOnly.accounts[0].labels = ["linux"]
        XCTAssertNil(linuxOnly.outsideRunnerRefusal(account: "bb", served: Self.withLinux))
        XCTAssertNotNil(linuxOnly.outsideRunnerRefusal(account: "bb", served: Self.macOSOnly))
        XCTAssertTrue(
            StrictRefusal.outsideImageRefusal(served: Self.withLinux).remedy.contains("linux label"),
            StrictRefusal.outsideImageRefusal(served: Self.withLinux).remedy)
    }

    func testOtherRuntimesAreNamedWithoutFailingTheDoctor() throws {
        var strict = config()
        strict.container = .init(image: "kinhin-ci")
        strict.runtimes = .init(routes: [.init(pattern: "acme/web", runtime: .host)], tartEnabled: true)
        // The container pool serves it (container steps are live-tested); the host route does not.
        let entries = strict.strictRefusedEntries(isMacOSHost: true)
        XCTAssertEqual(entries.map(\.key), ["accounts.bb on host"])
        XCTAssertTrue(entries.allSatisfy(\.isPartial))
        XCTAssertTrue(try XCTUnwrap(entries.first).refusal.reasons[0].contains("host"))

        let report = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: strict, softnetInstalled: true, isMacOSHost: true))
        XCTAssertTrue(report.ok)
        XCTAssertTrue(report.warnings.contains { $0.hasPrefix("accounts.bb on host") })
        XCTAssertFalse(report.warnings.contains { $0.hasPrefix("accounts.bb on container") })
    }

    func testTheDoctorNamesTheMissingRunnerAndItsRepair() throws {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent("no-agent-\(UUID().uuidString)")
        XCTAssertNil(
            DoctorReportBuilder.outsideRunnerPrerequisiteMissing(
                config: config(isolation: .shared), agentDirectory: empty))
        let missing = try XCTUnwrap(
            DoctorReportBuilder.outsideRunnerPrerequisiteMissing(config: config(), agentDirectory: empty))
        XCTAssertTrue(missing.contains("kinhin setup repair host-agent"), missing)
        let report = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: config(), softnetInstalled: true, isMacOSHost: true, outsideRunnerPrerequisiteMissing: missing))
        XCTAssertFalse(report.ok)
        XCTAssertEqual(report.fix, missing)
    }

    func testTheDoctorNamesTheMissingContainerCLIAndRepair() throws {
        var cfg = config()
        cfg.container = .init(image: "kinhin-ci")
        let missing = try XCTUnwrap(
            DoctorReportBuilder.outsideRunnerPrerequisiteMissing(
                config: cfg, served: Self.withContainers, findExecutable: { _, _ in nil }))
        XCTAssertEqual(
            missing,
            LiveOutsideRunners.missingContainerCLI(path: AppleContainerRuntime.resolvedBinaryPath))
        XCTAssertTrue(missing.contains("the Apple container CLI is not installed at"), missing)
        XCTAssertTrue(missing.contains("brew install container"), missing)
        XCTAssertTrue(missing.contains("container system start --enable-kernel-install"), missing)

        let report = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: cfg, softnetInstalled: true, isMacOSHost: true, outsideRunnerPrerequisiteMissing: missing))
        XCTAssertEqual(report.fix, missing)
        XCTAssertTrue(report.warnings.contains("strict Bitbucket jobs wait: \(missing)"))
    }

    func testTheHostAgentRepairInstallsTheBitbucketRunner() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("agents-\(UUID().uuidString)")
        func script(_ forges: Set<ForgeID>) -> String {
            HostAgentInstaller(agentDir: directory, arm64: true, os: .macOS, including: forges)
                .installScript(.init(github: "1", gitea: "1"))
        }
        XCTAssertTrue(script([.bitbucket]).contains("bitbucket-runner/jdk/Contents/Home/bin/java"))
        XCTAssertFalse(script([]).contains("bitbucket-runner"))
    }

    // MARK: - Apple container steps

    /// Container steps passed their live run, so the default serves a container pool. Without them, a container pool
    /// serves no strict Bitbucket account, and every text says what it said before.
    func testContainerStepsAreOnAndWithoutThemNothingChanges() throws {
        XCTAssertTrue(StepPairings.liveTested.contains(.bitbucketAppleContainer))
        XCTAssertTrue(OutsideRunner.servesContainerSteps)
        var containers = config()
        containers.hostRunsTart = false
        containers.container = .init(image: "kinhin-ci")
        XCTAssertNil(containers.strictForgeRefusal(account: "bb"))
        XCTAssertNotNil(containers.outsideRunnerRefusal(account: "bb", served: Self.macOSOnly))
        XCTAssertEqual(
            StrictRefusal.outsideRunnerWithoutPool(served: Self.macOSOnly).errorDescription,
            "isolation: strict refuses this: strict Bitbucket jobs run only in macOS Tart VMs, and this fleet has no "
                + "Tart pool. Give the fleet a Tart pool (a runtimes: section, with tart on) on a Mac, or set "
                + "isolation: shared to use it (docs/isolation.md)")
        XCTAssertNil(StrictRefusal.outsideRunner(on: .appleContainer))
        let onContainer = try XCTUnwrap(StrictRefusal.outsideRunner(on: .appleContainer, served: Self.macOSOnly))
        XCTAssertEqual(
            onContainer.reasons,
            [
                "a Bitbucket runner in a container shares it with its steps, which can read its OAuth secret there; "
                    + "only macOS Tart VMs keep the runner apart"
            ])
        XCTAssertEqual(
            onContainer.remedy,
            "Route its jobs to a macOS Tart VM, or set isolation: shared to use this one (at the top level for an "
                + "account with many repositories)")
    }

    func testWithContainerStepsAContainerPoolServesTheAccount() {
        var containers = config()
        containers.hostRunsTart = false
        containers.container = .init(image: "kinhin-ci")
        XCTAssertNil(containers.outsideRunnerRefusal(account: "bb", served: Self.withContainers))
        XCTAssertTrue(containers.outsideRunnersInContainers(served: Self.withContainers))
        XCTAssertNil(StrictRefusal.outsideRunner(on: .appleContainer, served: Self.withContainers))
        // Docker and the host stay refused, and say where it can run.
        let docker = StrictRefusal.outsideRunner(on: .docker, served: Self.withContainers)
        XCTAssertEqual(
            docker?.reasons.first,
            "a Bitbucket runner in a container shares it with its steps, which can read its OAuth secret there; only "
                + "macOS Tart VMs or Apple containers keep the runner apart")
        XCTAssertEqual(
            docker?.remedy.hasPrefix("Route its jobs to a macOS Tart VM or an Apple container, or set"), true,
            docker?.remedy ?? "")
        XCTAssertNotNil(StrictRefusal.outsideRunner(on: .host, served: Self.withContainers))
        XCTAssertEqual(
            StrictRefusal.outsidePlaces(Self.withContainers.union([.bitbucketLinuxTart])),
            "Tart VMs or Apple containers")
    }

    /// A pool strict refuses for itself (Docker inside, widening flags) serves no such account either.
    func testWithContainerStepsAPoolStrictRefusesDoesNotCount() throws {
        var containers = config()
        containers.hostRunsTart = false
        containers.container = .init(image: "kinhin-ci", docker: true)
        let refusal = try XCTUnwrap(containers.outsideRunnerRefusal(account: "bb", served: Self.withContainers))
        XCTAssertEqual(refusal, .outsideRunnerWithoutPool(served: Self.withContainers))
        XCTAssertTrue(refusal.reasons[0].contains("no Apple container pool that strict allows"), refusal.reasons[0])
        XCTAssertTrue(refusal.remedy.contains("without docker: true"), refusal.remedy)
    }

    func testOnlyBitbucketHasAFrontEnd() {
        XCTAssertEqual(ForgeID.bitbucket.stepFrontEnd, .atlassianTart)
        for forge in ForgeID.allCases where forge != .bitbucket { XCTAssertNil(forge.stepFrontEnd, "\(forge)") }
    }
}
