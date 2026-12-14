import XCTest

@testable import KinhinKit

final class SandboxUserToolsTests: XCTestCase {
    private let account = SandboxUserAccount(
        index: 1, name: "_kinhinsb1", uid: 451, gid: 450, home: "/p/_kinhinsb1", lockFile: "/p/lock")

    private func tools(_ changes: [String: SandboxFileItem] = [:]) -> SandboxUserTools {
        SandboxUserTools(
            item: { path in
                changes[path] ?? SandboxFileItem(kind: .directory, owner: 0, group: 0, mode: 0o755)
            },
            resolve: { $0 == "/usr/local/bin/srt" ? "/usr/local/lib/srt/cli.js" : $0 })
    }

    private func item(_ mode: UInt16, owner: UInt32 = 0, group: UInt32 = 0) -> SandboxFileItem {
        SandboxFileItem(kind: .directory, owner: owner, group: group, mode: mode)
    }

    func testASystemWideInstallIsUsable() {
        XCTAssertNil(tools().problem(with: "/usr/local/bin/node", accounts: [account]))
        XCTAssertNil(tools(["/usr": item(0o1777)]).problem(with: "/usr/local/bin/node", accounts: [account]))
    }

    func testHomeFoldersAndClosedOrWritablePathsAreRefused() {
        XCTAssertNotNil(tools().problem(with: "/Users/me/.n/bin/node", accounts: [account]))
        for (path, change) in [
            ("/usr/local", item(0o750)), ("/usr/local/bin/node", item(0o750)), ("/usr/local", item(0o777)),
            ("/usr/local/bin", item(0o755, owner: 451)), ("/usr/local/lib", item(0o775, group: 450)),
        ] {
            let used = path.hasSuffix("lib") ? "/usr/local/bin/srt" : "/usr/local/bin/node"
            XCTAssertNotNil(tools([path: change]).problem(with: used, accounts: [account]), "\(path) \(change)")
        }
    }

    func testOnlySystemFoldersAreSearched() {
        XCTAssertFalse(SandboxUserTools.systemDirectories.contains { $0.hasPrefix("/Users") || $0.hasPrefix("~") })
        XCTAssertEqual(
            SandboxUserStatus.toolProblems(tools: tools(), locate: { _ in nil }).count, 3)
    }
}
