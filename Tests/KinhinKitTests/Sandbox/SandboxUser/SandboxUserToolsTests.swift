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

    /// `srt` runs outside the sandbox as the sandbox user, and so does all it imports.
    func testAWritableModuleThatSrtImportsIsRefused() {
        let package = "/usr/local/lib/srt"
        let folders = [
            package: ["package.json", "cli.js", "node_modules"], "\(package)/node_modules": ["zod", "linked"],
            "\(package)/node_modules/zod": ["index.js"],
        ]
        func problem(_ changes: [String: SandboxFileItem]) -> String? {
            var tools = tools(changes)
            let item = tools.item
            let resolve = tools.resolve
            tools.item = { path in
                path.hasSuffix("package.json") && path != "\(package)/package.json" ? nil : item(path)
            }
            tools.resolve = { $0 == "\(package)/node_modules/linked" ? "/opt/shared/linked" : resolve($0) }
            tools.entries = { folders[$0] ?? [] }
            return tools.problem(withPackageOf: "/usr/local/bin/srt", accounts: [account])
        }
        XCTAssertNil(problem([:]), "control")
        for (path, change) in [
            ("\(package)/node_modules/zod/index.js", item(0o666)), ("\(package)/node_modules/zod", item(0o777)),
            ("\(package)/node_modules/zod/index.js", item(0o644, owner: 451)),
            ("\(package)/node_modules", item(0o775, group: 450)), ("/opt/shared", item(0o777)),
        ] {
            XCTAssertEqual(problem([path: change]), "\(path) can be written by the sandbox users")
            XCTAssertNil(
                tools([path: change]).problem(with: "/usr/local/bin/srt", accounts: [account]),
                "control: looking at the entry file alone misses it")
        }
    }

    /// The same on a real folder, through the calls a run uses.
    func testAWritableModuleOnDiskIsFoundAndTheCheckIsBounded() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kh-srt-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }  // scratch folder
        let module = root.appendingPathComponent("node_modules/zod/index.js")
        try FileManager.default.createDirectory(
            at: module.deletingLastPathComponent(), withIntermediateDirectories: true)
        for file in ["package.json", "cli.js", "node_modules/zod/index.js"] {
            try Data("{}".utf8).write(to: root.appendingPathComponent(file))
        }
        // The temporary directory above is closed to other users, which is not what is tested.
        let above = root.resolvingSymlinksInPath().path
        var tools = SandboxUserTools.live
        tools.unreachable = []
        tools.item = { path in
            above.hasPrefix(path) || "/private\(above)".hasPrefix(path) || path == root.path
                ? SandboxFileItem(kind: .directory, owner: 0, group: 0, mode: 0o755) : SandboxUserTools.live.item(path)
        }
        let script = root.appendingPathComponent("cli.js").path
        XCTAssertNil(tools.problem(withPackageOf: script, accounts: [account]), "control")
        tools.packageLimit = 3
        XCTAssertTrue(try XCTUnwrap(tools.problem(withPackageOf: script, accounts: [])).contains("too many files"))
        tools.packageLimit = 100
        try FileManager.default.setAttributes([.posixPermissions: 0o666], ofItemAtPath: module.path)
        let why = try XCTUnwrap(tools.problem(withPackageOf: script, accounts: [account]))
        XCTAssertTrue(why.hasSuffix("zod/index.js can be written by the sandbox users"), why)
    }

    func testOnlySystemFoldersAreSearched() {
        XCTAssertFalse(SandboxUserTools.systemDirectories.contains { $0.hasPrefix("/Users") || $0.hasPrefix("~") })
        XCTAssertEqual(
            SandboxUserStatus.toolProblems(tools: tools(), locate: { _ in nil }).count, 3)
    }
}
