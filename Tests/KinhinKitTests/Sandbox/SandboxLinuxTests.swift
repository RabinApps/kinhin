import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The sandbox's rules for a Linux host, judged on any host. `SandboxLinuxHostileLiveTests` attacks the real one.
final class SandboxLinuxTests: XCTestCase {
    private var host: SandboxHost {
        var host = SandboxHost(
            home: "/var/lib/me", darwinTemp: "", darwinCache: "", supportDirectory: "/var/lib/me/support",
            host: .macOS())
        host.isMacOS = false
        return host
    }

    private func problem(_ requirements: SandboxRequirements) async -> String {
        do {
            _ = try await requirements.resolve()
            return ""
        } catch {
            return error.localizedDescription
        }
    }

    func testLinuxNeedsBubblewrapAndSocatInsteadOfSandboxExec() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let tools = try await fixture.linuxRequirements().resolve()
        XCTAssertEqual(tools.bubblewrap, "/usr/bin/bwrap")
        for (tool, name) in [("bwrap", "bubblewrap"), ("socat", "socat"), ("rg", "ripgrep"), ("node", "node")] {
            let message = await problem(try fixture.linuxRequirements(missing: [tool]))
            XCTAssertTrue(message.contains("\(name): not installed"), message)
            XCTAssertFalse(message.contains("sandbox-exec"), message)
        }
        XCTAssertTrue(SandboxRequirements.installCommand(isMacOS: false).contains("bubblewrap socat ripgrep"))
    }

    /// `srt` would run the task with only a warning.
    func testAMissingSeccompHelperIsRefused() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let message = await problem(try fixture.linuxRequirements(seccomp: false))
        XCTAssertTrue(message.contains("seccomp:"), message)
    }

    func testRootIsRefused() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let message = await problem(try fixture.linuxRequirements(userID: 0))
        XCTAssertTrue(message.contains("runs as root"), message)
    }

    func testASystemThatForbidsNamespacesIsNamed() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        fixture.shell.scriptedResponses.append(
            ScriptedResponse(
                whenContains: "--unshare-user", ShellResult(exitCode: 1, stdout: "", stderr: "Operation not permitted"))
        )
        let message = await problem(try fixture.linuxRequirements())
        XCTAssertTrue(message.contains("AppArmor"), message)
    }

    func testOtherPeoplesFilesAndSocketsAreUnreadable() {
        let directory = SandboxTaskDirectory(root: URL(fileURLWithPath: "/var/lib/me/support/work/r1"))
        let policy = SandboxPolicy.make(
            .generic, directory: directory, host: host, isolatedFrom: ["/var/lib/me/support/work"],
            allowRead: ["/var/lib/me/site", "/var/lib/me/.ssh", "/var/lib/me", "/home/you", "/home"])
        for path in [
            "/home", "/root", "/tmp", "/var/tmp", "/run", "/var/lib/me", "/var/lib/me/.ssh", "/var/lib/me/.gnupg",
            "/var/lib/me/support", "/var/lib/me/support/work",
        ] {
            XCTAssertTrue(policy.unreadable.contains(path), path)
        }
        XCTAssertTrue(policy.readable.contains("/var/lib/me/site"))
        // bubblewrap would mount a readable folder read-only over the writable ones in it.
        for path in policy.readable {
            XCTAssertFalse(policy.writable.contains { $0 == path || $0.hasPrefix(path + "/") }, path)
        }
        for path in ["/var/lib/me/.ssh", "/var/lib/me", "/home/you", "/home"] {
            XCTAssertFalse(policy.readable.contains(path), path)
        }
        XCTAssertFalse((policy.unreadable + policy.unwritable).contains { $0.hasPrefix("/private") || $0 == "/Users" })
        XCTAssertFalse(policy.writable.contains(""))
    }

    /// `srt` leaves shared memory open, so it starts bubblewrap through a wrapper that closes it.
    func testBubblewrapRunsThroughAWrapperThatSeparatesSharedMemory() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launcher = SrtLauncher(requirements: try fixture.linuxRequirements(), host: host, callerEnvironment: [:])
        _ = try await launcher.prepare(
            script: "true", environment: [:], profile: .generic, directory: fixture.directory)
        let shim = fixture.directory.shims.appendingPathComponent("bwrap")
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: fixture.directory.launcher.path), "Seatbelt rules are for a Mac")
        let settings = try JSONDecoder().decode(
            SrtSettings.self, from: Data(contentsOf: fixture.directory.settingsFile))
        XCTAssertEqual(settings.bwrapPath, shim.path)
        XCTAssertTrue(try String(contentsOf: shim, encoding: .utf8).contains("'/usr/bin/bwrap' --unshare-ipc \"$@\""))
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: shim.path))
        XCTAssertFalse(settings.filesystem.allowWrite.contains { shim.path.hasPrefix($0) })
    }

    func testAMacsSettingsNameNoBubblewrap() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        _ = try await fixture.launcher().prepare(
            script: "true", environment: [:], profile: .generic, directory: fixture.directory)
        XCTAssertFalse(try String(contentsOf: fixture.directory.settingsFile, encoding: .utf8).contains("bwrap"))
    }

    func testTheXcodeProfileNeedsAMac() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launcher = SrtLauncher(requirements: try fixture.linuxRequirements(), host: host, callerEnvironment: [:])
        do {
            _ = try await launcher.prepare(
                script: "true", environment: [:], profile: .xcode, directory: fixture.directory)
            XCTFail("the xcode profile ran on Linux")
        } catch let error as SandboxError {
            XCTAssertEqual(error, .unavailable(.xcode))
        }
    }

    /// The sandbox user is a macOS account, so `strict` is refused rather than run as the caller.
    func testStrictIsRefusedAndSharedIsSandboxed() async throws {
        let strict = TaskDefinition(name: "t", run: "true", runtime: .sandboxed, isolation: .strict)
        XCTAssertEqual(strict.runMode(isMacOSHost: false), .unavailable)
        XCTAssertEqual(strict.runMode(isMacOSHost: true), .sandboxed)
        for runtime in [nil, TaskRuntimeKind.sandboxed] {
            let shared = TaskDefinition(name: "t", run: "true", runtime: runtime, isolation: .shared)
            XCTAssertEqual(shared.runMode(isMacOSHost: false), .sandboxed)
        }
    }
}
