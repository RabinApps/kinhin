import XCTest

@testable import KinhinKit
@testable import kinhin

final class SandboxCommandTests: XCTestCase {
    /// Reads nothing and fails the test if anything is changed.
    private struct EmptyMac: SandboxUserSystem {
        func userRecord(_ name: String) throws -> SandboxAccountRecord? { nil }
        func groupID(_ name: String) throws -> UInt32? { nil }
        func isIDTaken(_ id: UInt32) -> Bool { false }
        func groupMembers(_ name: String) throws -> [String] { [] }
        func item(at path: String) -> SandboxFileItem? {
            path == "/private/etc/passwd" ? SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o644) : nil
        }
        func entries(of directory: String) -> [String] { [] }
        func read(_ path: String) throws -> Data {
            guard path == "/private/etc/passwd" else { throw CocoaError(.fileReadNoSuchFile) }
            return Data("root:*:0:0:System Administrator:/var/root:/bin/sh\n".utf8)
        }
        func perform(_ step: SandboxInstallStep) throws { XCTFail("a dry run changed something: \(step)") }
    }

    private func said(_ body: (SandboxCommand.Host) throws -> Void) rethrows -> String {
        let lines = Locked<[String]>([])
        var host = SandboxCommand.Host()
        host.system = EmptyMac()
        host.effectiveUID = 501
        host.current = SandboxInstallOwner(name: "alex", uid: 501)
        host.toolProblems = { ["node is not installed"] }
        host.say = { line in lines.withLock { $0.append(line) } }
        try body(host)
        return lines.withLock { $0.joined(separator: "\n") }
    }

    #if canImport(Darwin)
        func testDryRunPrintsEveryStepWithoutRoot() throws {
            let text = try said { try SandboxCommand.install(["--dry-run", "--users", "1"], host: $0) }
            XCTAssertTrue(text.hasPrefix("`sudo kinhin sandbox install` would do this, as root:"), text)
            XCTAssertTrue(text.contains("/usr/bin/dscl . -create /Users/_kinhinsb1"), text)
            XCTAssertFalse(text.contains("_kinhinsb2"), text)
            XCTAssertTrue(text.contains("Cmnd_Alias KINHIN_SANDBOX = /bin/launchctl asuser "), text)
            XCTAssertTrue(text.contains("warning: node is not installed"), text)
            XCTAssertTrue(text.contains("copy this kinhin to /private/var/kinhin-sandbox/bin/kinhin"), text)
            XCTAssertTrue(text.contains("    + _kinhinsb1:*:"), text)
            XCTAssertFalse(text.contains("System Administrator"), "only the lines that change are shown")
        }

        func testUninstallWithNothingInstalledSaysSo() throws {
            let text = try said { try SandboxCommand.uninstall([], host: $0) }
            XCTAssertEqual(text, "note: no sandbox users are installed")
        }
    #endif

    func testStatusTextNamesTheFix() {
        let text = SandboxCommand.text(
            for: SandboxUserStatus(installed: false, ok: false, fix: SandboxUserStatus.installCommand))
        XCTAssertTrue(text.contains("not installed"), text)
        XCTAssertTrue(text.contains("install with: sudo"), text)
    }

    func testSandboxCommandsNeverCreateAConfig() throws {
        XCTAssertFalse(CLICommand.shouldAutoCreateConfig(.sandbox, args: ["sandbox", "install"]))
    }
}
