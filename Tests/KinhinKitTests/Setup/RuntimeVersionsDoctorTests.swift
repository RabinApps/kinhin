import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `kinhin doctor` names the container runtime's versions and warns about known escapes, and never fails for them.
final class RuntimeVersionsDoctorTests: XCTestCase {
    private func report(
        versions: DockerVersions? = nil, kernel: AppleContainerKernel? = nil, tasksOnly: Bool = false
    ) async -> DoctorReport {
        var cfg = makeTestConfig()
        cfg.isolation = .shared
        if tasksOnly {
            cfg.tasks = [
                TaskDefinition(name: "nightly", run: "true", runtime: .docker, isolation: .shared),
                TaskDefinition(name: "weekly", run: "true", runtime: .container),
            ]
        } else {
            cfg.container = .init(image: "kinhin-ci-linux")
            cfg.docker = .init(image: "kinhin-ci-linux")
        }
        return await DoctorReportBuilder(
            host: HostResources(logicalCores: 10, memoryGB: 32, freeDiskGB: 200, arm64: true),
            clt: .ok(version: "27.0"), tartHealth: .healthy, tartList: [], config: .loaded(cfg),
            authLoad: { _ in "token" }, accountLoad: { _, _ in "token" }, containerHealth: .ready,
            containerImages: .init(names: ["kinhin-ci-linux:latest"]), dockerHealth: .ready,
            dockerImages: .init(names: ["kinhin-ci-linux:latest"]), softnetInstalled: true, fleet: [],
            projectRecords: [], containerKernel: kernel, dockerVersions: versions
        ).build()
    }

    func testAnOldRuntimeIsASecurityWarningThatLeavesTheVerdictAlone() async throws {
        let clean = await report()
        let old = await report(
            versions: DockerVersions(desktop: "4.40.0", runc: "1.2.5"),
            kernel: AppleContainerKernel(name: "vmlinux-old", ageDays: 400, recommended: "vmlinux-new"))
        let added = try XCTUnwrap(old.security).warnings.filter { clean.security?.warnings.contains($0) == false }
        XCTAssertEqual(added.count, 3, "\(added)")
        XCTAssertEqual(old.security?.ok, clean.security?.ok)
        XCTAssertEqual(old.docker?.ok, true)
        XCTAssertEqual(old.container?.ok, true)
        XCTAssertEqual(old.ready, clean.ready)
        let text = old.plainText
        XCTAssertTrue(text.contains("dock vers:  Docker Desktop 4.40.0, runc 1.2.5"), text)
        XCTAssertTrue(text.contains("vm kernel:  vmlinux-old, installed 400 days ago ⚠"), text)
        XCTAssertTrue(text.contains("CVE-2025-9074"), text)
    }

    func testRuntimesOnlyTasksUseAreWarnedAboutToo() async {
        let built = await report(
            versions: DockerVersions(desktop: nil, runc: "1.2.5"),
            kernel: AppleContainerKernel(name: "vmlinux-old", ageDays: 400, recommended: "vmlinux-new"),
            tasksOnly: true)
        XCTAssertNil(built.docker)
        XCTAssertNil(built.container)
        XCTAssertEqual(built.security?.warnings.filter { $0.contains("#runtime-versions") }.count, 2)
    }

    func testFixedAndUnknownVersionsAddNoWarning() async {
        let clean = await report()
        for (versions, kernel) in [
            (
                DockerVersions(desktop: "4.101.0", runc: "1.5.3"),
                AppleContainerKernel(name: "vmlinux-new", ageDays: 3, recommended: "vmlinux-new")
            ),
            (
                DockerVersions(desktop: nil, runc: nil),
                AppleContainerKernel(name: "vmlinux-new", ageDays: nil, recommended: nil)
            ),
        ] {
            let built = await report(versions: versions, kernel: kernel)
            XCTAssertEqual(built.security?.warnings, clean.security?.warnings)
            XCTAssertEqual(built.ready, clean.ready)
        }
    }

    func testMissingVersionsAreLeftOutAndNeverProbedWithInjectedHealth() async {
        let built = await report()
        XCTAssertNil(built.docker?.versions)
        XCTAssertNil(built.container?.kernel)
        XCTAssertFalse(built.plainText.contains("dock vers"))
        XCTAssertFalse(built.plainText.contains("vm kernel"))
    }

    func testReportsFromBeforeTheVersionsStillDecode() throws {
        let docker =
            #"{"state":"ready","ok":true,"image":"kinhin-ci-linux","imageFound":true,"platform":"linux/arm64"}"#
        XCTAssertNil(try JSONDecoder().decode(DoctorReport.DockerSection.self, from: Data(docker.utf8)).versions)
        let container = #"{"state":"ready","ok":true,"image":"kinhin-ci-linux","imageFound":true}"#
        XCTAssertNil(try JSONDecoder().decode(DoctorReport.ContainerSection.self, from: Data(container.utf8)).kernel)
    }
}
