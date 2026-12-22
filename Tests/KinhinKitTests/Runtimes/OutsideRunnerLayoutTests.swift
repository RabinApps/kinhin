import Foundation
import XCTest

@testable import KinhinKit

/// Where the link to an instance's folder goes on Linux: a folder of this user's alone, the same for every process.
final class OutsideRunnerLayoutTests: XCTestCase {
    private var top: URL!
    private var runtimes: URL { top.appendingPathComponent("run-user", isDirectory: true) }
    private var temporary: URL { top.appendingPathComponent("tmp", isDirectory: true) }
    private let user = geteuid()

    override func setUpWithError() throws {
        // Short and without a space: a candidate with one is passed over.
        top = URL(fileURLWithPath: "/tmp/kor-layout-\(UUID().uuidString.prefix(8))", isDirectory: true)
        for folder in [runtimes, temporary] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    override func tearDown() {
        // Scratch; a leftover is harmless.
        try? FileManager.default.removeItem(at: top)
    }

    private func folder(_ name: String, mode: mode_t = 0o700) throws -> String {
        let url = top.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        XCTAssertEqual(chmod(url.path, mode), 0)
        return url.path
    }

    private func linkDirectory(_ environment: [String: String]) throws -> String {
        try OutsideRunnerLayout.linuxLinkDirectory(
            environment: environment, user: user, runtimes: runtimes, temporary: temporary
        ).path
    }

    func testTheRuntimeFolderIsTakenWhenItIsTheUsersAlone() throws {
        let runtime = try folder("xdg")
        XCTAssertEqual(try linkDirectory(["XDG_RUNTIME_DIR": runtime]), runtime)
    }

    /// Without the variable, or with one that names no folder of this user's alone, systemd's own folder for the user,
    /// so that a process started with `sudo -u` arrives where the daemon did.
    func testSystemdsFolderIsTheNextChoice() throws {
        let systemd = try folder("run-user/\(user)")
        XCTAssertEqual(try linkDirectory([:]), systemd)
        let open = try folder("open", mode: 0o755)
        let spaced = try folder("with space")
        try FileManager.default.createSymbolicLink(
            atPath: top.appendingPathComponent("link").path, withDestinationPath: systemd)
        for runtime in [open, spaced, top.appendingPathComponent("link").path, "relative", "/nowhere/\(UUID())"] {
            XCTAssertEqual(try linkDirectory(["XDG_RUNTIME_DIR": runtime]), systemd, runtime)
        }
    }

    func testOtherwiseAFolderInTmpIsMadeAndFoundAgain() throws {
        let made = try linkDirectory([:])
        XCTAssertEqual(made, temporary.appendingPathComponent("kinhin-\(user)").path)
        var info = stat()
        XCTAssertEqual(lstat(made, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o700)
        XCTAssertEqual(info.st_uid, user)
        XCTAssertEqual(try linkDirectory([:]), made)
    }

    /// A folder in `/tmp` that another could write, or a link put in its place, is refused, not used or replaced.
    func testAFolderInTmpThatIsNotTheUsersAloneIsRefused() throws {
        let fallback = temporary.appendingPathComponent("kinhin-\(user)")
        try FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: false)
        XCTAssertEqual(chmod(fallback.path, 0o777), 0)
        XCTAssertThrowsError(try linkDirectory([:]))
        try FileManager.default.removeItem(at: fallback)
        let elsewhere = try folder("elsewhere")
        try FileManager.default.createSymbolicLink(atPath: fallback.path, withDestinationPath: elsewhere)
        XCTAssertThrowsError(try linkDirectory([:]))
        try FileManager.default.removeItem(at: fallback)
        try Data().write(to: fallback)
        XCTAssertThrowsError(try linkDirectory([:]))
    }

    /// Two processes, or two layouts of one instance, arrive at the same link.
    func testOneInstanceHasOneLink() throws {
        let scratch = try OutsideRunnerScratch()
        defer { scratch.remove() }
        let again = try OutsideRunnerLayout(directory: scratch.layout.root)
        XCTAssertEqual(again.link, scratch.layout.link)
        XCTAssertFalse(scratch.layout.link.path.contains(" "))
        XCTAssertLessThan(scratch.layout.link.path.utf8.count + "/control/broker".utf8.count, 104)
    }
}
