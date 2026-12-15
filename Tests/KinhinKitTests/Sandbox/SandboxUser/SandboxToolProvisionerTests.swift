import XCTest

@testable import KinhinKit

/// `SandboxToolProvisioner` copies Node, ripgrep and `srt` to where the sandbox users can read them. The destination
/// directory is searched first, so these tests plant their stand-ins there and never depend on what this Mac has.
final class SandboxToolProvisionerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-provisioner-\(UUID().uuidString)", isDirectory: true)
            .resolvingSymlinksInPath()  // the provisioner compares real paths, and /var is a link to /private/var
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    private var bin: String { root.appendingPathComponent("bin").path }
    private var modules: String { root.appendingPathComponent("lib/node_modules").path }

    private func provisioner() -> SandboxToolProvisioner {
        SandboxToolProvisioner(paths: .init(systemBin: bin, systemNodeModules: modules))
    }

    private func plantExecutable(_ path: String, contents: String = "#!/bin/sh\nexit 0\n") throws {
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try contents.write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    }

    private func plantPackage(at dir: String, marker: String) throws {
        try FileManager.default.createDirectory(atPath: "\(dir)/dist", withIntermediateDirectories: true)
        try "{}".write(toFile: "\(dir)/package.json", atomically: true, encoding: .utf8)
        try marker.write(toFile: "\(dir)/dist/cli.js", atomically: true, encoding: .utf8)
    }

    func testToolsAlreadyInPlaceAreReturnedAndKeptAsTheyAre() throws {
        let package = "\(modules)/@anthropic-ai/sandbox-runtime"
        try plantExecutable("\(bin)/node", contents: "#!/bin/sh\n# node\n")
        try plantExecutable("\(bin)/rg", contents: "#!/bin/sh\n# rg\n")
        try plantPackage(at: package, marker: "installed")
        try FileManager.default.createSymbolicLink(atPath: "\(bin)/srt", withDestinationPath: "\(package)/dist/cli.js")
        try plantExecutable("\(package)/dist/cli.js")

        let tools = try provisioner().provision()

        XCTAssertEqual(tools, .init(node: "\(bin)/node", ripgrep: "\(bin)/rg", srt: "\(bin)/srt"))
        XCTAssertEqual(try String(contentsOfFile: "\(bin)/node", encoding: .utf8), "#!/bin/sh\n# node\n")
        XCTAssertEqual(
            try FileManager.default.destinationOfSymbolicLink(atPath: "\(bin)/srt"), "\(package)/dist/cli.js")
    }

    func testSrtPackageFromAnotherFolderIsCopiedAsRealFilesAndLinked() throws {
        // `srt` is found in the system bin as a link into a package under somebody's home, which the sandbox
        // users cannot read: the whole package must land under the system node_modules, not stay linked.
        let home = root.appendingPathComponent("home/pkg").path
        try plantPackage(at: home, marker: "from home")
        try plantExecutable("\(home)/dist/cli.js")
        try plantExecutable("\(bin)/node")
        try plantExecutable("\(bin)/rg")
        try FileManager.default.createSymbolicLink(atPath: "\(bin)/srt", withDestinationPath: "\(home)/dist/cli.js")

        let tools = try provisioner().provision()

        let copied = "\(modules)/@anthropic-ai/sandbox-runtime"
        XCTAssertEqual(tools.srt, "\(bin)/srt")
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: "\(bin)/srt"), "\(copied)/dist/cli.js")
        XCTAssertTrue(FileManager.default.fileExists(atPath: "\(copied)/package.json"))
        var isLink = false
        let attributes = try FileManager.default.attributesOfItem(atPath: "\(copied)/package.json")
        isLink = attributes[.type] as? FileAttributeType == .typeSymbolicLink
        XCTAssertFalse(isLink, "the package is copied, never linked into a home directory")
    }

    func testAnOlderCopyOfThePackageIsReplaced() throws {
        let home = root.appendingPathComponent("home/pkg").path
        try plantPackage(at: home, marker: "new")
        try plantExecutable("\(home)/dist/cli.js", contents: "new")
        try plantExecutable("\(bin)/node")
        try plantExecutable("\(bin)/rg")
        try FileManager.default.createSymbolicLink(atPath: "\(bin)/srt", withDestinationPath: "\(home)/dist/cli.js")
        let copied = "\(modules)/@anthropic-ai/sandbox-runtime"
        try plantPackage(at: copied, marker: "old")
        try "stale".write(toFile: "\(copied)/stale.txt", atomically: true, encoding: .utf8)

        _ = try provisioner().provision()

        XCTAssertEqual(try String(contentsOfFile: "\(copied)/dist/cli.js", encoding: .utf8), "new")
        XCTAssertFalse(FileManager.default.fileExists(atPath: "\(copied)/stale.txt"))
    }

    func testSearchOrderPutsTheSystemBinFirstAndHasNoDuplicates() {
        let dirs = SandboxToolProvisioner(
            paths: .init(systemBin: bin, systemNodeModules: modules), extraDirectories: [bin]
        )
        .searchDirectories
        XCTAssertEqual(dirs.first, bin)
        XCTAssertEqual(dirs.count, Set(dirs).count)
    }
}
