import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Which Docker Desktop and runc versions still have a publicly fixed container escape.
final class DockerVersionsTests: XCTestCase {
    private func warnings(desktop: String? = nil, runc: String? = nil) -> [String] {
        DockerVersions(desktop: desktop, runc: runc).warnings
    }

    // MARK: - runc

    func testRuncBeforeItsLinesFixIsWarnedAbout() {
        for version in [
            "1.0.0-rc93", "1.1.12", "v1.1.15", "1.2.7", "1.3.0-rc.1", "1.3.2", "1.4.0-rc.1", "1.4.0-rc.2",
        ] {
            let found = warnings(runc: version)
            XCTAssertEqual(found.count, 1, version)
            XCTAssertTrue(found.first?.contains("CVE-2025-31133") == true, version)
            XCTAssertTrue(found.first?.contains("update Docker Engine") == true, version)
        }
    }

    func testFixedRuncIsNotWarnedAbout() {
        for version in ["1.2.8", "1.2.9", "1.3.3", "v1.3.3", "1.3.10", "1.4.0-rc.3", "1.4.0", "1.5.3", "2.0.0"] {
            XCTAssertEqual(warnings(runc: version), [], version)
        }
    }

    func testADistributionsVersionSaysTheFixMayBeBackported() {
        XCTAssertTrue(warnings(runc: "1.1.12-0ubuntu3.1").first?.contains("Your distribution may have fixed") == true)
        XCTAssertTrue(warnings(runc: "1.1.5+ds1").first?.contains("Your distribution may have fixed") == true)
        XCTAssertFalse(warnings(runc: "1.1.12").first?.contains("Your distribution") == true)
        XCTAssertEqual(warnings(runc: "1.3.3-0ubuntu1~24.04.3"), [])
    }

    // MARK: - Docker Desktop

    func testDockerDesktopNamesOnlyTheEscapesItStillHas() {
        let old = warnings(desktop: "4.44.2")
        XCTAssertEqual(old.count, 1)
        XCTAssertTrue(old.first?.contains("CVE-2025-9074") == true)
        XCTAssertTrue(old.first?.contains("update it to 4.71.0 or later") == true)

        let newer = warnings(desktop: "4.44.3")
        XCTAssertFalse(newer.first?.contains("CVE-2025-9074") == true)
        XCTAssertTrue(newer.first?.contains("CVE-2026-5843") == true)

        XCTAssertEqual(warnings(desktop: "4.71.0"), [])
        XCTAssertEqual(warnings(desktop: "4.101.0"), [], "4.101 is newer than 4.71")
    }

    func testOldRuncInsideDockerDesktopIsFixedByUpdatingDesktop() {
        let found = warnings(desktop: "4.80.0", runc: "1.3.2")
        XCTAssertEqual(found.count, 1)
        XCTAssertTrue(found.first?.contains("update Docker Desktop") == true, "\(found)")
    }

    // MARK: - Unknown and missing

    func testUnknownAndMissingVersionsAreNotWarnedAbout() {
        XCTAssertEqual(warnings(), [])
        for version in ["", "unknown", "dev", "1.2", "99999999999999999999.1.1"] {
            XCTAssertEqual(warnings(desktop: version, runc: version), [], version)
        }
    }

    // MARK: - Probe

    private func probe(_ result: ShellResult) async -> DockerVersions? {
        let shell = FakeShell()
        shell.scriptedResponses = [.init(whenContainsAll: ["version", "json .Server"], result)]
        return await DockerVersions.probe(shell: shell, binary: "/usr/local/bin/docker")
    }

    func testTheProbeReadsDockerDesktopAndRunc() async {
        let json = """
            {"Platform":{"Name":"Docker Desktop 4.101.0 (247714)"},"Version":"29.10.1","Components":[
            {"Name":"Engine","Version":"29.10.1","Details":{"Arch":"arm64"}},
            {"Name":"runc","Version":"1.5.3","Details":{"GitCommit":"v1.5.3-0-g46365c62"}}]}
            """
        let versions = await probe(ShellResult(exitCode: 0, stdout: json, stderr: ""))
        XCTAssertEqual(versions, DockerVersions(desktop: "4.101.0", runc: "1.5.3"))
        XCTAssertEqual(versions?.summaryLine, "Docker Desktop 4.101.0, runc 1.5.3")
    }

    func testAnotherProviderHasNoDesktopVersionAndMayNameNoRunc() async {
        let json = #"{"Platform":{"Name":"Docker Engine - Community"},"Components":[{"Name":"crun","Version":"1.20"}]}"#
        let versions = await probe(ShellResult(exitCode: 0, stdout: json, stderr: ""))
        XCTAssertEqual(versions, DockerVersions(desktop: nil, runc: nil))
        XCTAssertEqual(versions?.summaryLine, "runc version unknown")
        XCTAssertEqual(versions?.warnings, [])
    }

    func testAnUnreadableAnswerOrAFailedCommandIsUnknown() async {
        for output in ["", "null", "<no value>", "[]"] {
            let versions = await probe(ShellResult(exitCode: 0, stdout: output, stderr: ""))
            XCTAssertNil(versions, output)
        }
        let failed = await probe(ShellResult(exitCode: 1, stdout: "{}", stderr: "Cannot connect"))
        XCTAssertNil(failed)
        let shell = FakeShell()
        shell.throwOnRun = true
        let missing = await DockerVersions.probe(shell: shell, binary: "/nope/docker")
        XCTAssertNil(missing)
    }
}
