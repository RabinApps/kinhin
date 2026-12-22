import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class DoctorSandboxSectionTests: XCTestCase {
    private let base = "accounts:\n  - name: github\n    forge: github\n    scope: \"acme/widgets\"\nlabels: [x]\n"

    private func checks(srt: Bool) -> [SandboxRequirements.Check] {
        [.init(name: "node", ok: true, detail: "v24"), .init(name: "srt", ok: srt, detail: "not installed")]
    }

    func testAbsentWithoutChecks() throws {
        XCTAssertNil(
            DoctorReportBuilder.sandboxSection(
                config: try ConfigLoader.parse(
                    base,
                    host: .macOS()), checks: nil))
        XCTAssertNil(DoctorReportBuilder.sandboxSection(config: nil, checks: checks(srt: true)))
    }

    func testASandboxedTaskMakesTheToolsRequired() throws {
        let config = try ConfigLoader.parse(
            base + "tasks:\n  - name: t\n    run: \"true\"\n    isolation: shared\n",
            host: .macOS())
        let missing = try XCTUnwrap(DoctorReportBuilder.sandboxSection(config: config, checks: checks(srt: false)))
        XCTAssertTrue(missing.required)
        XCTAssertFalse(missing.ok)
        XCTAssertEqual(missing.fix, SandboxRequirements.installCommand)
        let ready = try XCTUnwrap(DoctorReportBuilder.sandboxSection(config: config, checks: checks(srt: true)))
        XCTAssertNil(ready.fix)
        XCTAssertEqual(ready.hostWouldBlock, [])
    }

    func testWarnOnlyHostRoutesListWhatWouldBeBlocked() throws {
        let config = try ConfigLoader.parse(
            base + "runtimes:\n  routes:\n    - pattern: \"acme/s\"\n      runtime: host\n      consent: true\n",
            host: .macOS())
        let section = try XCTUnwrap(DoctorReportBuilder.sandboxSection(config: config, checks: checks(srt: false)))
        XCTAssertFalse(section.required, "host routes still run without the sandbox")
        XCTAssertEqual(section.hostWouldBlock, HostSandboxMode.wouldBlock)
        let host = try XCTUnwrap(DoctorReportBuilder.hostSection(config: config, health: .ready))
        XCTAssertTrue(host.warning.contains("becomes the default"), host.warning)
    }
}
