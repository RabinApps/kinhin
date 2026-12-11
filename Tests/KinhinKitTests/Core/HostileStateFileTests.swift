import XCTest

@testable import KinhinKit

/// State files and support directories are read and written with whatever an attacker (or a bug) left on disk:
/// giant files, FIFOs, symlinks, foreign directories.
final class HostileStateFileTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("kn-hostile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private func quarantined() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.contains(".corrupt-") }
    }

    private func load(_ file: URL, maxBytes: Int = StateFile.maxBytes) -> StateFile.Load<String> {
        StateFile.load(file, component: "test", maxBytes: maxBytes) { String(decoding: $0, as: UTF8.self) }
    }

    // MARK: size cap

    func testASparseOversizedFileIsQuarantinedNotRead() throws {
        let file = dir.appendingPathComponent("fleet.json")
        XCTAssertTrue(FileManager.default.createFile(atPath: file.path, contents: nil))
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(StateFile.maxBytes) + 1)  // sparse: no disk, a huge read
        try handle.close()

        guard case .corrupt(let kept) = load(file) else { return XCTFail("an oversized file must be set aside") }
        XCTAssertTrue(kept.lastPathComponent.hasPrefix("fleet.json.corrupt-"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(try quarantined().count, 1)
    }

    func testAFileAtTheCapStillLoads() throws {
        let file = dir.appendingPathComponent("state.json")
        try Data(repeating: 0x61, count: 1000).write(to: file)
        guard case .loaded(let text) = load(file, maxBytes: 1000) else { return XCTFail("at the cap is allowed") }
        XCTAssertEqual(text.count, 1000)
        try Data(repeating: 0x61, count: 1001).write(to: file)
        guard case .corrupt = load(file, maxBytes: 1000) else { return XCTFail("one byte over is not") }
    }

    func testAFifoAtTheStatePathDoesNotBlockStartup() throws {
        let file = dir.appendingPathComponent("tasks.json")
        XCTAssertEqual(mkfifo(file.path, 0o600), 0)
        guard case .corrupt = load(file) else { return XCTFail("a FIFO is not a state file") }
        XCTAssertEqual(try quarantined().count, 1)
    }

    func testASymlinkToADeviceIsNotReadForEver() throws {
        let file = dir.appendingPathComponent("fleet.json")
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "/dev/zero")
        guard case .corrupt = load(file) else { return XCTFail("a device is not a state file") }
    }

    func testAMissingFileIsStillJustMissing() {
        guard case .missing = load(dir.appendingPathComponent("nothing.json")) else { return XCTFail() }
    }

    func testTheHealingJournalReadOnlyViewIsBoundedToo() throws {
        let file = HealingJournal.fileURL(in: dir)
        XCTAssertTrue(FileManager.default.createFile(atPath: file.path, contents: nil))
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(StateFile.maxBytes) + 1)
        try handle.close()
        XCTAssertTrue(HealingJournal.load(from: file, readOnly: true).events.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "the read-only view moves nothing")
    }

    // MARK: writePrivateFile

    func testWritingThroughASymlinkAtTheFileReplacesTheLinkNotItsTarget() throws {
        let victim = dir.appendingPathComponent("victim.txt")
        try Data("precious".utf8).write(to: victim)
        let file = dir.appendingPathComponent("state.json")
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: victim)

        try Paths.writePrivateFile(Data("new".utf8), to: file)
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "precious")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "new")
        let type = try FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType
        XCTAssertEqual(type, .typeRegular)
    }

    func testAFailedRenameLeavesNoTemporaryFileBehind() throws {
        let file = dir.appendingPathComponent("state.json")
        try FileManager.default.createDirectory(
            at: file.appendingPathComponent("inner"), withIntermediateDirectories: true)
        XCTAssertThrowsError(try Paths.writePrivateFile(Data("x".utf8), to: file))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".tmp") }
        XCTAssertEqual(leftovers, [])
    }

    func testTheTemporaryNameIsNeverReusedSoAPlantedFileCannotCollide() throws {
        // O_EXCL plus a fresh UUID per write: two writes never share a temp file, and a pre-planted entry with the
        // temp prefix is left alone.
        let planted = dir.appendingPathComponent(".state.json.planted.tmp")
        try Data("planted".utf8).write(to: planted)
        let file = dir.appendingPathComponent("state.json")
        for index in 0..<20 { try Paths.writePrivateFile(Data("\(index)".utf8), to: file) }
        XCTAssertEqual(try String(contentsOf: planted, encoding: .utf8), "planted")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "19")
    }

    func testAParentThroughASymlinkToAnOwnDirectoryStillWorks() throws {
        let real = dir.appendingPathComponent("real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let link = dir.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        try Paths.writePrivateFile(Data("ok".utf8), to: link.appendingPathComponent("a.json"))
        XCTAssertEqual(try String(contentsOf: real.appendingPathComponent("a.json"), encoding: .utf8), "ok")
    }

    // MARK: support directories

    func testOwnerPolicy() {
        XCTAssertTrue(Paths.isTrustedOwner(501, effectiveUser: 501))
        XCTAssertTrue(Paths.isTrustedOwner(0, effectiveUser: 501), "a root-owned location is system-managed")
        XCTAssertFalse(Paths.isTrustedOwner(502, effectiveUser: 501), "another user's directory is not private")
        XCTAssertTrue(Paths.isTrustedOwner(502, effectiveUser: 0), "root may use a mounted volume of any owner")
    }

    func testASymlinkedSupportDirectoryToAnOwnDirectoryIsUsedAndTightened() throws {
        let real = dir.appendingPathComponent("elsewhere")
        try FileManager.default.createDirectory(
            at: real, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let link = dir.appendingPathComponent("Kinhin")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        Paths.secureSupportDirectories([link])
        let mode = try FileManager.default.attributesOfItem(atPath: real.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode.map { $0 & 0o777 }, 0o700)
    }

    func testASupportDirectoryThatIsAFileIsRefused() throws {
        let file = dir.appendingPathComponent("state")
        try Data("not a directory".utf8).write(to: file)
        XCTAssertThrowsError(try Paths.createPrivateDirectory(file))
        // Bytes untouched, mode untouched.
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "not a directory")
    }

    func testALooseDirectoryIsTightenedToOwnerOnly() throws {
        let loose = dir.appendingPathComponent("logs")
        try FileManager.default.createDirectory(
            at: loose, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o777])
        Paths.secureSupportDirectories([loose])
        let mode = try FileManager.default.attributesOfItem(atPath: loose.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode.map { $0 & 0o777 }, 0o700)
    }
}
