import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A VM is not connected to this Mac's clipboard or sound devices, and an old Tart without the flags for it still boots
/// the VMs that are not sealed.
final class TartHostDevicesTests: XCTestCase {
    private func controller(help: ShellResult) throws -> (TartController, FakeShell) {
        let shell = FakeShell()
        shell.responses = [help]
        return (try TartController(configuredPath: "/bin/sh", shell: shell, softnet: false), shell)
    }

    private func help(_ text: String, exitCode: Int32 = 0) -> ShellResult {
        ShellResult(exitCode: exitCode, stdout: text, stderr: "")
    }

    func testTheInstallerBootRefusesTheHostDevicesToo() {
        XCTAssertEqual(
            TartController.installArguments(name: "vm", isoPath: "/os.iso"),
            ["run", "--no-graphics", "--no-clipboard", "--no-audio", "--disk", "/os.iso", "vm"])
    }

    func testATartThatListsTheFlagsGetsThem() async throws {
        let (tart, shell) = try controller(help: help("  --no-audio  Disable audio\n  --no-clipboard  Disable\n"))
        let flags = try await tart.hostDeviceRefusals(required: false)
        XCTAssertEqual(flags, ["--no-clipboard", "--no-audio"])
        XCTAssertEqual(shell.calls, [["/bin/sh", "run", "--help"]])
    }

    func testAnOldTartIsNotGivenAFlagItRejects() async throws {
        let (tart, _) = try controller(help: help("  --no-audio  Disable audio pass-through to host.\n"))
        let flags = try await tart.hostDeviceRefusals(required: false)
        XCTAssertEqual(flags, ["--no-audio"])
    }

    func testASealedVMGetsTheFlagsWithoutAsking() async throws {
        let (tart, shell) = try controller(help: help("nothing"))
        let flags = try await tart.hostDeviceRefusals(required: true)
        XCTAssertEqual(flags, ["--no-clipboard", "--no-audio"])
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testATartThatCannotSayGetsTheFlags() async throws {
        let (tart, _) = try controller(help: help("", exitCode: 1))
        let flags = try await tart.hostDeviceRefusals(required: false)
        XCTAssertEqual(flags, ["--no-clipboard", "--no-audio"])
    }
}
