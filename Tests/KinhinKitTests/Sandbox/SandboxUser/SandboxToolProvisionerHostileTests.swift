import XCTest

@testable import KinhinKit

/// `sudo kinhin sandbox setup` copies programs out of folders the installing user controls: what something running as
/// that user could plant there, or where the copies go, so that root reads or writes a file of its choosing.
final class SandboxToolProvisionerHostileTests: XCTestCase {
    private var root = ""
    private var home: String { "\(root)/home" }
    private var bin: String { "\(root)/local/bin" }
    private var modules: String { "\(root)/local/lib/node_modules" }
    private var copied: String { "\(modules)/@anthropic-ai/sandbox-runtime" }
    private var source: String { "\(home)/lib/srt" }
    private var victim: String { "\(root)/victim" }

    override func setUpWithError() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kh-tools-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = try SandboxToolFiles.resolved(folder.path)
        for name in ["node", "rg"] { try plant("\(home)/bin/\(name)", "#!/bin/sh\n# \(name)\n", mode: 0o755) }
        try plant("\(source)/package.json", #"{"name":"@anthropic-ai/sandbox-runtime"}"#)
        try plant("\(source)/dist/cli.js", "cli", mode: 0o755)
        try plant("\(source)/node_modules/zod/index.js", "zod")
        try link("\(home)/bin/srt", to: "../lib/srt/dist/cli.js")
        try plant(victim, "VICTIM", mode: 0o600)
    }

    override func tearDown() {
        // Scratch directory; a leftover is harmless.
        try? FileManager.default.removeItem(atPath: root)
    }

    private func plant(_ path: String, _ text: String, mode: Int = 0o644) throws {
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try text.write(toFile: path, atomically: true, encoding: .utf8)
        try chmod(path, mode)
    }

    private func chmod(_ path: String, _ mode: Int) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: path)
    }

    private func link(_ path: String, to target: String) throws {
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: target)
    }

    private func provisioner(installer: uid_t = getuid()) -> SandboxToolProvisioner {
        SandboxToolProvisioner(
            paths: .init(systemBin: bin, systemNodeModules: modules), searchDirectories: ["\(home)/bin"],
            files: SandboxToolFiles(owner: getuid(), group: getgid(), installer: installer), isUsable: { _ in false })
    }

    private func assertRefused(
        _ words: String, installer: uid_t = getuid(), file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertThrowsError(try provisioner(installer: installer).provision(), file: file, line: line) { error in
            XCTAssertTrue(
                error.localizedDescription.contains(words), error.localizedDescription, file: file, line: line)
        }
    }

    private func mode(_ path: String) -> mode_t {
        var info = stat()
        return lstat(path, &info) == 0 ? info.st_mode : 0
    }

    /// The control for every refusal below: what they change one thing of is copied.
    func testAnHonestInstallIsCopiedOpenToAllAndWritableByItsOwnerOnly() throws {
        try link("\(source)/node_modules/.bin/zod", to: "../zod/index.js")
        try chmod("\(source)/node_modules/zod/index.js", 0o664)
        _ = try provisioner().provision()
        XCTAssertEqual(mode("\(bin)/node"), S_IFREG | 0o755)
        XCTAssertEqual(mode("\(copied)/dist/cli.js"), S_IFREG | 0o755)
        XCTAssertEqual(mode("\(copied)/node_modules/zod/index.js"), S_IFREG | 0o644)
        XCTAssertEqual(mode("\(copied)/node_modules"), S_IFDIR | 0o755)
        XCTAssertEqual(
            try String(contentsOfFile: "\(copied)/node_modules/.bin/zod", encoding: .utf8), "zod", "a link inside stays"
        )
        XCTAssertEqual(try String(contentsOfFile: "\(bin)/srt", encoding: .utf8), "cli")
        // Once more, over itself.
        _ = try provisioner().provision()
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: "\(modules)/@anthropic-ai"), ["sandbox-runtime"])
    }

    // MARK: - Planted sources

    /// Root can read every file; the copy is readable by everyone.
    func testAFileTheInstallerCannotReadIsNotPublished() throws {
        try FileManager.default.removeItem(atPath: "\(home)/bin/node")
        try link("\(home)/bin/node", to: victim)
        try chmod(victim, 0o700)
        // The file belongs to this process's user, so another user installs: to them it is closed.
        let stranger = getuid() + 1
        for path in [root, home, "\(home)/bin"] { try chmod(path, 0o755) }
        let files = SandboxToolFiles(owner: getuid(), group: getgid(), installer: stranger)
        XCTAssertThrowsError(try files.source("\(home)/bin/node"))
        // The temporary folders above are closed to the stranger already, so the file is judged by itself too.
        var info = stat()
        XCTAssertEqual(lstat(victim, &info), 0)
        XCTAssertThrowsError(try files.checkSource(info, victim))
        XCTAssertNoThrow(try SandboxToolFiles(installer: getuid()).source("\(home)/bin/node"), "control")
        XCTAssertFalse(FileManager.default.fileExists(atPath: "\(bin)/node"))
    }

    func testAPipeOrAFolderAsAProgramIsRefused() throws {
        try FileManager.default.removeItem(atPath: "\(home)/bin/rg")
        XCTAssertEqual(mkfifo("\(home)/bin/rg", 0o755), 0)
        assertRefused("is not a regular file")
        try FileManager.default.removeItem(atPath: "\(home)/bin/rg")
        try plant("\(home)/bin/rg", "x", mode: 0o777)
        assertRefused("can be changed by every user")
    }

    func testLinksOutOfThePackageAreRefused() throws {
        let planted = "\(source)/node_modules/zod/extra"
        // The last one goes up from where another link leads, not from where it is written.
        try link("\(source)/up", to: ".")
        for target in [victim, "../../../../../victim", "../../up/../../victim"] {
            try link(planted, to: target)
            assertRefused("is a link out of the package")
            XCTAssertFalse(FileManager.default.fileExists(atPath: copied))
            try FileManager.default.removeItem(atPath: planted)
        }
        try FileManager.default.removeItem(atPath: "\(source)/node_modules/zod")
        try link("\(source)/node_modules/zod", to: "\(root)")
        assertRefused("is a link out of the package")
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: "\(modules)/@anthropic-ai"), [], "nothing is left over")
    }

    func testAPipeInThePackageIsRefused() throws {
        XCTAssertEqual(mkfifo("\(source)/dist/pipe", 0o644), 0)
        assertRefused("is not a file, a folder or a link")
    }

    /// A wrapper script in a home folder that happens to hold a `package.json` would have the whole home copied.
    func testAnotherPackageAboveAWrapperIsNotCopied() throws {
        try FileManager.default.removeItem(atPath: "\(home)/bin/srt")
        try plant("\(home)/bin/srt", "#!/bin/sh\n", mode: 0o755)
        try plant("\(home)/package.json", #"{"name":"my-dotfiles"}"#)
        assertRefused("is not in the package @anthropic-ai/sandbox-runtime")
    }

    func testAPackageLargerThanExpectedIsNotCopied() throws {
        var provisioner = provisioner()
        provisioner.files.maxBytes = 64
        try plant("\(source)/big", String(repeating: "x", count: 100))
        XCTAssertThrowsError(try provisioner.provision())
        provisioner.files.maxBytes = 1 << 20
        provisioner.files.maxEntries = 3
        XCTAssertThrowsError(try provisioner.provision())
        XCTAssertFalse(FileManager.default.fileExists(atPath: copied))
    }

    // MARK: - Planted destinations

    /// A link where a copy goes is replaced: neither its target's contents nor its mode change.
    func testLinksAtTheDestinationsAreReplacedNotFollowed() throws {
        let folder = "\(root)/victim-folder"
        try plant("\(folder)/kept", "VICTIM", mode: 0o600)
        for name in ["node", "rg", "srt"] { try link("\(bin)/\(name)", to: victim) }
        try link(copied, to: folder)
        for name in ["node", "rg"] { try link("\(bin)/.\(name).\(getpid()).tmp", to: victim) }

        _ = try provisioner().provision()

        XCTAssertEqual(try String(contentsOfFile: victim, encoding: .utf8), "VICTIM")
        XCTAssertEqual(mode(victim), S_IFREG | 0o600)
        XCTAssertEqual(try String(contentsOfFile: "\(folder)/kept", encoding: .utf8), "VICTIM")
        XCTAssertEqual(mode("\(bin)/node"), S_IFREG | 0o755)
        XCTAssertEqual(mode(copied), S_IFDIR | 0o755)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: bin).sorted(), ["node", "rg", "srt"])
    }

    func testAFolderOnTheWayThatIsALinkOrOpenToAllIsRefused() throws {
        let elsewhere = "\(root)/elsewhere"
        try FileManager.default.createDirectory(atPath: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: "\(root)/local", withIntermediateDirectories: true)
        try link(bin, to: elsewhere)
        assertRefused("is a link or not a folder")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: elsewhere), [])

        try FileManager.default.removeItem(atPath: bin)
        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
        try chmod(bin, 0o777)
        assertRefused("can be changed by every user")
        // As `/usr/local/bin` is with Homebrew on an Intel Mac: the installing user's own.
        try chmod(bin, 0o755)
        XCTAssertNoThrow(try provisioner().provision())
    }

    func testOnlyLinksThatStayInThePackageCount() {
        for (target, depth, inside) in [
            ("../zod/index.js", 1, true), ("./a/b", 0, true), ("../x", 0, false), ("../../x", 1, false),
            ("/etc/passwd", 5, false), ("a/../../x", 3, false), ("", 0, false), ("..", 1, true),
        ] {
            XCTAssertEqual(SandboxToolFiles.staysInside(target, depth: depth), inside, target)
        }
    }

    // MARK: - Libraries

    #if canImport(Darwin)
        /// Homebrew's Node loads a library from Homebrew's own folder: a copy of the program alone would not start.
        func testAProgramThatNeedsLibrariesOfItsOwnIsNotCopied() throws {
            let (system, _) = try SandboxToolFiles(installer: getuid()).source("/bin/ls")
            XCTAssertEqual(SandboxToolLibraries.foreign(in: system), [], "a universal system program")
            var program = Data()
            func word(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { program.append(contentsOf: $0) } }
            let library = Data("@rpath/libnode.147.dylib".utf8) + Data(count: 8)
            for value: UInt32 in [0xfeed_facf, 0x0100_000c, 0, 2, 1, UInt32(24 + library.count), 0, 0] { word(value) }
            for value: UInt32 in [0xc, UInt32(24 + library.count), 24, 0, 0, 0] { word(value) }
            program += library
            try program.write(to: URL(fileURLWithPath: "\(home)/bin/node"))
            assertRefused("needs @rpath/libnode.147.dylib")
            XCTAssertFalse(FileManager.default.fileExists(atPath: bin), "nothing is copied")
        }
    #endif
}
