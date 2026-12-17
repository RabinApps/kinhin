import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What a sandboxed run reads inside the denied folders, and what `allow_read:` may name.
final class SandboxReadRulesTests: XCTestCase {
    private let home = "/Users/me"
    private let support = "/Users/me/Library/Application Support/Kinhin"

    func testToolsOpenTheirInstallFoldersButNeverAHomeFolder() {
        XCTAssertEqual(
            SandboxReadRules.toolRoots(of: ["/Users/me/.n/bin/node"], home: home),
            ["/Users/me/.n/bin", "/Users/me/.n/lib", "/Users/me/.n/libexec", "/Users/me/.n/include"])
        XCTAssertEqual(
            SandboxReadRules.toolRoots(of: ["/Users/me/.homebrew/Cellar/node/24/bin/node"], home: home),
            ["/Users/me/.homebrew"])
        XCTAssertEqual(
            SandboxReadRules.toolRoots(of: ["/Users/me/.npm/srt/dist/cli.js"], home: home),
            ["/Users/me/.npm/srt/dist"])
        // `~/bin/node` opens `~/bin` and not `~`, and `~/node` opens nothing.
        let roots = SandboxReadRules.toolRoots(of: ["/Users/me/bin/node"], home: home)
        XCTAssertTrue(roots.contains("/Users/me/bin"))
        XCTAssertFalse(roots.contains("/Users/me"))
        XCTAssertEqual(SandboxReadRules.toolRoots(of: ["/Users/me/node"], home: home), [])
    }

    func testAllowReadRefusesHomeFoldersKeysAndKinhinsFiles() {
        for path in [
            "/", "/Users", "/users/ME", "/Users/me", "/Users/other", "/Users/me/.ssh", "/Users/me/.SSH/id_ed25519",
            "/Users/me/Library", "/Users/me/Library/Keychains", support, "\(support)/state",
            "/Users/me/Library/Application Support",
        ] {
            XCTAssertNotNil(
                SandboxReadRules.refusal(of: path, home: home, supportDirectory: support, isMacOS: true), path)
        }
        for path in ["/Users/me/Projects", "/Users/me/.cargo/bin", "/Users/other/shared", "/Volumes/Build/sdk"] {
            XCTAssertNil(SandboxReadRules.refusal(of: path, home: home, supportDirectory: support, isMacOS: true), path)
        }
    }

    /// Other spellings macOS takes for the same folder. These decoys do not exist, so only the names are compared.
    func testOtherSpellingsOfARefusedFolderAreRefused() {
        for path in [
            "/System/Volumes/Data", "/System/Volumes", "/System/Volumes/Data/Users",
            "/System/Volumes/Data/Users/me/.ssh", "/system/volumes/data/Users/me", "//Users//me/.ssh",
            "/Users/me//.ssh/",
            "/Users/me/", "/Users/me/.\u{17F}sh", "/User\u{17F}/me", "/Users/me/Library/\u{212A}eychains",
            "/USERS/other",
        ] {
            XCTAssertNotNil(
                SandboxReadRules.refusal(of: path, home: home, supportDirectory: support, isMacOS: true), path)
        }
        let accented = "/Users/jos\u{E9}"
        XCTAssertNotNil(
            SandboxReadRules.refusal(
                of: "/Users/jose\u{301}/.ssh", home: accented, supportDirectory: "/s", isMacOS: true))
        for path in ["/System", "/System/Library", "/System/Volumes/Data/Users/me/Projects", "//opt//sdk"] {
            XCTAssertNil(SandboxReadRules.refusal(of: path, home: home, supportDirectory: support, isMacOS: true), path)
        }
    }

    /// On disk the same folder has names no comparison of text finds: links, also to a folder above, and file IDs.
    func testLinksAndFileIDsOfARefusedFolderAreRefused() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kh-rules-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }  // scratch folder
        let home = root.appendingPathComponent("me").path
        for folder in [".ssh", "Projects", "Library/Keychains"] {
            try FileManager.default.createDirectory(atPath: "\(home)/\(folder)", withIntermediateDirectories: true)
        }
        let links = root.appendingPathComponent("links").path
        try FileManager.default.createDirectory(atPath: links, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: "\(links)/keys", withDestinationPath: "\(home)/.ssh")
        try FileManager.default.createSymbolicLink(atPath: "\(links)/home", withDestinationPath: home)
        func refusal(_ path: String) -> String? {
            SandboxReadRules.refusal(of: path, home: home, supportDirectory: "\(home)/support", isMacOS: true)
        }
        // `support` is not there yet: a name below a link must count too.
        var paths = [
            "\(links)/keys", "\(links)/keys/id", "\(links)/home", "\(links)/home/.ssh", "\(links)/home/support",
        ]
        #if canImport(Darwin)
            var info = stat()
            XCTAssertEqual(stat("\(home)/.ssh", &info), 0)
            paths += ["/.vol/\(info.st_dev)/\(info.st_ino)", "/System/Volumes/Data/private\(home)/.ssh"]
            for path in paths.suffix(2) {
                XCTAssertTrue(FileManager.default.fileExists(atPath: path), "control: \(path) names the folder")
            }
        #endif
        for path in paths { XCTAssertNotNil(refusal(path), path) }
        for path in ["\(links)/home/Projects", "\(home)/Projects"] { XCTAssertNil(refusal(path), path) }
    }

    func testThePolicyDeniesTheUsersFoldersAndKeepsOnlyHarmlessEntries() {
        let host = SandboxHost(
            home: home, darwinTemp: "/var/f/T", darwinCache: "/var/f/C", supportDirectory: support, host: .macOS())
        let directory = SandboxTaskDirectory(root: URL(fileURLWithPath: "\(support)/work/run1"))
        let policy = SandboxPolicy.make(
            .generic, directory: directory, host: host, tools: ["/Users/me/.n/bin/node"],
            allowRead: ["~/Projects/data", "~", "~/.ssh", support])
        for root in ["/Users", "/Volumes", "/private/tmp", "/private/var/tmp", "/private/var/folders"] {
            XCTAssertTrue(policy.unreadable.contains(root), root)
        }
        XCTAssertTrue(policy.readable.contains("/Users/me/Projects/data"))
        XCTAssertTrue(policy.readable.contains("/Users/me/.n/lib"))
        XCTAssertTrue(policy.readable.contains("/var/f/T/xcrun_db"))
        for path in [home, "\(home)/.ssh", support] { XCTAssertFalse(policy.readable.contains(path), path) }
    }

    private func parse(_ paths: [String], isolation: String = "shared", runtime: String? = nil) throws -> [String] {
        var partial = PartialConfig.PartialTask()
        partial.name = "t"
        partial.run = "true"
        partial.isolation = isolation
        partial.runtime = runtime
        partial.allowRead = paths
        return try ConfigLoader.parseTask(partial, key: "tasks[0]").allowRead
    }

    func testAllowReadInTheConfig() throws {
        XCTAssertEqual(try parse(["~/Projects", "/opt/sdk"]), ["~/Projects", "/opt/sdk"])
        for path in ["relative", "~", "/", "~/.ssh", "~/a/../.ssh", "/opt/*", "~other/x"] {
            XCTAssertThrowsError(try parse([path]), path)
        }
        XCTAssertThrowsError(try parse(["/opt/sdk"], isolation: "none"))
        XCTAssertThrowsError(try parse(["/opt/sdk"], isolation: "strict"))
        XCTAssertThrowsError(try parse(["/opt/sdk"], runtime: "tart"))
        XCTAssertNoThrow(try parse(["/opt/sdk"], isolation: "strict", runtime: "sandboxed"))
    }
}
