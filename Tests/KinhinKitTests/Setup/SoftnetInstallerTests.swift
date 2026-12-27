import XCTest

@testable import KinhinKit

/// `kinhin setup repair softnet`: installs softnet with Homebrew when it is missing, then makes it root-owned and
/// setuid through sudo (in the terminal), and does nothing that is already done.
final class SoftnetInstallerTests: XCTestCase {
    private final class Calls: @unchecked Sendable {
        let lock = NSLock()
        var argv: [[String]] = []
        var interactive: [Bool] = []
        func add(_ a: [String], _ i: Bool) {
            lock.lock()
            argv.append(a)
            interactive.append(i)
            lock.unlock()
        }
    }

    func testInstallsThenSetsItUpAsRoot() async throws {
        let calls = Calls()
        let installed = LockedFlag()
        let installer = SoftnetInstaller(
            brew: "/opt/homebrew/bin/brew", find: { installed.value ? "/opt/homebrew/bin/softnet" : nil },
            isSetuidRoot: { _ in false },
            runner: { argv, interactive in
                calls.add(argv, interactive)
                if argv.contains("install") { installed.value = true }
                return 0
            })
        var lines: [String] = []
        try await installer.install { lines.append($0) }
        XCTAssertEqual(calls.argv[0], ["/opt/homebrew/bin/brew", "install", "openai/tools/softnet"])
        XCTAssertEqual(calls.argv[1].prefix(3), ["/usr/bin/sudo", "/usr/sbin/chown", "root"])
        XCTAssertEqual(calls.argv[2].prefix(3), ["/usr/bin/sudo", "/bin/chmod", "u+s"])
        XCTAssertEqual(calls.interactive, [false, true, true], "sudo gets the terminal to ask for the password")
        XCTAssertTrue(lines.last?.contains("softnet is ready") == true)
    }

    func testNothingToDoWhenItIsAlreadySetUp() async throws {
        let calls = Calls()
        let installer = SoftnetInstaller(
            brew: nil, find: { "/opt/homebrew/bin/softnet" }, isSetuidRoot: { _ in true },
            runner: { argv, interactive in
                calls.add(argv, interactive)
                return 0
            })
        try await installer.install { _ in }
        XCTAssertTrue(calls.argv.isEmpty)
    }

    func testWithoutHomebrewItSaysWhatToDo() async {
        let installer = SoftnetInstaller(brew: nil, find: { nil }, isSetuidRoot: { _ in false }, runner: { _, _ in 0 })
        do {
            try await installer.install { _ in }
            XCTFail("needs Homebrew")
        } catch {
            XCTAssertEqual(error as? SoftnetInstaller.Failure, .brewMissing)
        }
    }

    func testAFailedStepStops() async {
        // A path that exists on no machine: install() resolves symlinks, and a real Homebrew softnet would resolve
        // to its Cellar path.
        let installer = SoftnetInstaller(
            brew: nil, find: { "/kinhin-test-missing/bin/softnet" }, isSetuidRoot: { _ in false },
            runner: { _, _ in 1 })
        do {
            try await installer.install { _ in }
            XCTFail("sudo was refused")
        } catch {
            XCTAssertEqual(
                error as? SoftnetInstaller.Failure,
                .commandFailed("/usr/bin/sudo /usr/sbin/chown root /kinhin-test-missing/bin/softnet"))
        }
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var value: Bool {
        get { lock.withLock { flag } }
        set { lock.withLock { flag = newValue } }
    }
}
