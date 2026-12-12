import XCTest

@testable import KinhinKit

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
            SandboxReadRules.toolRoots(of: ["/Users/me/.npm/srt/dist/cli.js"], home: home), ["/Users/me/.npm/srt/dist"])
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
            XCTAssertNotNil(SandboxReadRules.refusal(of: path, home: home, supportDirectory: support), path)
        }
        for path in ["/Users/me/Projects", "/Users/me/.cargo/bin", "/Users/other/shared", "/Volumes/Build/sdk"] {
            XCTAssertNil(SandboxReadRules.refusal(of: path, home: home, supportDirectory: support), path)
        }
    }

    func testThePolicyDeniesTheUsersFoldersAndKeepsOnlyHarmlessEntries() {
        let host = SandboxHost(home: home, darwinTemp: "/var/f/T", darwinCache: "/var/f/C", supportDirectory: support)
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
