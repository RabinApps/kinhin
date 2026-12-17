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
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kh-setup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }  // scratch folder
        host.tools = { SandboxToolProvisioner(installer: $0, searchDirectories: [folder.path]) }
        host.say = { line in lines.withLock { $0.append(line) } }
        try body(host)
        return lines.withLock { $0.joined(separator: "\n") }
    }

    #if canImport(Darwin)
        func testDryRunPrintsEveryStepWithoutRoot() throws {
            let text = try said { try SandboxCommand.install(["--dry-run", "--users", "1"], host: $0) }
            XCTAssertTrue(text.contains("`sudo kinhin sandbox install` would do this, as root:"), text)
            XCTAssertTrue(text.hasPrefix("warning: could not provision sandbox tools: "), text)
            XCTAssertTrue(text.contains("/usr/bin/dscl . -create /Users/_kinhinsb1"), text)
            XCTAssertFalse(text.contains("_kinhinsb2"), text)
            XCTAssertTrue(text.contains("Cmnd_Alias KINHIN_SANDBOX = /bin/launchctl asuser "), text)
            XCTAssertTrue(text.contains("warning: node is not installed"), text)
            XCTAssertTrue(text.contains("copy this kinhin to /private/var/kinhin-sandbox/bin/kinhin"), text)
            XCTAssertTrue(text.contains("    + _kinhinsb1:*:"), text)
            XCTAssertFalse(text.contains("System Administrator"), "only the lines that change are shown")
        }

        func testDryRunNamesTheToolsItWouldCopy() throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kh-setup-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: folder) }  // scratch folder
            for (name, text) in [
                ("node", "#!/bin/sh\n"), ("rg", "#!/bin/sh\n"), ("pkg/dist/srt", "#!/bin/sh\n"),
                ("pkg/package.json", #"{"name":"@anthropic-ai/sandbox-runtime"}"#),
            ] {
                let file = folder.appendingPathComponent(name)
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: file)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            }
            let text = try said { host in
                var host = host
                host.tools = { _ in
                    SandboxToolProvisioner(
                        installer: getuid(), searchDirectories: [folder.path, folder.path + "/pkg/dist"])
                }
                try SandboxCommand.install(["--dry-run", "--users", "1"], host: host)
            }
            XCTAssertTrue(text.contains("/node to /usr/local/bin/node (owner 0:0, mode 0755)"), text)
            XCTAssertTrue(text.contains("/pkg to /usr/local/lib/node_modules/@anthropic-ai/sandbox-runtime"), text)
            XCTAssertTrue(text.contains("and link /usr/local/bin/srt"), text)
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
