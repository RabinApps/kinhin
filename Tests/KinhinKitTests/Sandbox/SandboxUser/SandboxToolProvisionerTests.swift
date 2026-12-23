import XCTest

@testable import KinhinKit

/// `SandboxToolProvisioner` copies Node, ripgrep and `srt` to where the sandbox users can read them. The destination
/// directory is searched first, so these tests plant their stand-ins there and never depend on what this Mac has.
final class SandboxToolProvisionerTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-provisioner-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Real paths: /var is a link to /private/var, and a destination below a link is refused.
        root = URL(fileURLWithPath: try SandboxToolFiles.resolved(folder.path), isDirectory: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    var bin: String { root.appendingPathComponent("bin").path }
    var modules: String { root.appendingPathComponent("lib/node_modules").path }
    var package: String { "\(modules)/@anthropic-ai/sandbox-runtime" }

    /// Stands in for root with this user, who owns what is written, and looks in no folder of this Mac.
    func provisioner(searching folders: [String] = []) throws -> SandboxToolProvisioner {
        let system = [bin, modules].map { $0 + "/" }
        return SandboxToolProvisioner(
            paths: .init(systemBin: bin, systemNodeModules: modules), searchDirectories: [bin] + folders,
            files: SandboxToolFiles(owner: getuid(), group: getgid(), installer: getuid()),
            isUsable: { path in
                // Not ignored: a path that does not resolve is not usable.
                guard let real = try? SandboxToolFiles.resolved(path) else { return false }
                return system.contains { real.hasPrefix($0) }
            })
    }

    func plantExecutable(_ path: String, contents: String = "#!/bin/sh\nexit 0\n") throws {
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try contents.write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    }

    func plantPackage(at dir: String, marker: String) throws {
        try FileManager.default.createDirectory(atPath: "\(dir)/dist", withIntermediateDirectories: true)
        try #"{"name":"@anthropic-ai/sandbox-runtime"}"#.write(
            toFile: "\(dir)/package.json", atomically: true, encoding: .utf8)
        try marker.write(toFile: "\(dir)/dist/cli.js", atomically: true, encoding: .utf8)
    }

    func testToolsAlreadyInPlaceAreReturnedAndKeptAsTheyAre() throws {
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

    func testSearchOrderPutsTheSystemBinFirstAndHasNoDuplicatesOrRelativeFolders() {
        let dirs = SandboxToolProvisioner.defaultSearchDirectories(
            .init(systemBin: bin, systemNodeModules: modules), environment: ["PATH": "/x:.:rel/bin:/x:\(bin)"])
        XCTAssertEqual(dirs.first, bin)
        XCTAssertEqual(dirs.count, Set(dirs).count)
        XCTAssertTrue(dirs.contains("/x"))
        XCTAssertFalse(dirs.contains { !$0.hasPrefix("/") }, "\(dirs)")
    }

    /// Homebrew's `bin` holds links such as `../Cellar/node/24/bin/node`.
    func testARelativeHomebrewLinkIsCopiedAsTheProgramItLeadsTo() throws {
        let brew = root.appendingPathComponent("brew").path
        for name in ["node", "rg"] {
            try plantExecutable("\(brew)/Cellar/\(name)/1/bin/\(name)", contents: "#!/bin/sh\necho \(name)\n")
            try FileManager.default.createDirectory(atPath: "\(brew)/bin", withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(
                atPath: "\(brew)/bin/\(name)", withDestinationPath: "../Cellar/\(name)/1/bin/\(name)")
        }
        try plantPackage(at: "\(brew)/lib/srt", marker: "srt")
        try plantExecutable("\(brew)/lib/srt/dist/cli.js")
        try FileManager.default.createSymbolicLink(
            atPath: "\(brew)/bin/srt", withDestinationPath: "../lib/srt/dist/cli.js")

        let provisioner = try provisioner(searching: ["\(brew)/bin"])
        XCTAssertEqual(
            try provisioner.plan(),
            [
                .copyProgram(name: "node", from: "\(brew)/Cellar/node/1/bin/node", to: "\(bin)/node"),
                .copyProgram(name: "rg", from: "\(brew)/Cellar/rg/1/bin/rg", to: "\(bin)/rg"),
                .copyPackage(from: "\(brew)/lib/srt", to: package, link: "\(bin)/srt"),
            ])
        XCTAssertFalse(FileManager.default.fileExists(atPath: bin), "a plan changes nothing")
        _ = try provisioner.provision()

        var info = stat()
        XCTAssertEqual(lstat("\(bin)/node", &info), 0)
        XCTAssertEqual(info.st_mode, S_IFREG | 0o755)
        XCTAssertEqual(try String(contentsOfFile: "\(bin)/node", encoding: .utf8), "#!/bin/sh\necho node\n")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: "\(bin)/srt"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: bin).sorted(), ["node", "rg", "srt"])
    }

    /// The default run keeps an intact install and says the srt check was skipped; `verify` copies the package again
    /// from a source outside the install folder, so the copy on disk is replaced.
    func testVerifyCopiesFromAnotherSourceAndTheDefaultRunSaysWhatWasSkipped() throws {
        try plantExecutable("\(bin)/node", contents: "#!/bin/sh\n# node\n")
        try plantExecutable("\(bin)/rg", contents: "#!/bin/sh\n# rg\n")
        try plantPackage(at: package, marker: "installed")
        try plantExecutable("\(package)/dist/cli.js", contents: "installed")
        try FileManager.default.createSymbolicLink(atPath: "\(bin)/srt", withDestinationPath: "\(package)/dist/cli.js")

        let source = root.appendingPathComponent("src").path
        let sourcePackage = "\(source)/lib/node_modules/@anthropic-ai/sandbox-runtime"
        try plantExecutable("\(source)/bin/node")
        try plantExecutable("\(source)/bin/rg")
        try plantPackage(at: sourcePackage, marker: "source")
        try plantExecutable("\(sourcePackage)/dist/cli.js", contents: "source")
        try FileManager.default.createSymbolicLink(
            atPath: "\(source)/bin/srt", withDestinationPath: "\(sourcePackage)/dist/cli.js")

        let kept = try provisioner(searching: ["\(source)/bin"]).provision(verify: false)
        XCTAssertFalse(kept.copied)
        XCTAssertTrue(kept.fullCheckSkipped)
        XCTAssertEqual(try String(contentsOfFile: "\(package)/dist/cli.js", encoding: .utf8), "installed")

        let checked = try provisioner(searching: ["\(source)/bin"]).provision(verify: true)
        XCTAssertTrue(checked.copied)
        XCTAssertFalse(checked.fullCheckSkipped)
        XCTAssertEqual(try String(contentsOfFile: "\(package)/dist/cli.js", encoding: .utf8), "source")
    }

    /// `verify` never settles for the installed copy: with no source elsewhere it is an error, not a silent keep.
    func testVerifyWithNoSourceElsewhereIsAnErrorNotAKeep() throws {
        try plantExecutable("\(bin)/node")
        try plantExecutable("\(bin)/rg")
        try plantPackage(at: package, marker: "installed")
        try plantExecutable("\(package)/dist/cli.js", contents: "installed")
        try FileManager.default.createSymbolicLink(atPath: "\(bin)/srt", withDestinationPath: "\(package)/dist/cli.js")

        XCTAssertThrowsError(try provisioner().provision(verify: true))
    }
}
