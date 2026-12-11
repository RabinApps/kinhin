import XCTest

@testable import KinhinKit

final class RotatingLogFileTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-log-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private func read(_ name: String) -> String? {
        try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
    }

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path)
    }

    func testAppendsWithoutRotatingUnderTheCap() throws {
        let log = try RotatingLogFile(url: dir.appendingPathComponent("kinhin.log"), maxBytes: 100, keep: 2)
        try log.append(Data("one\n".utf8))
        try log.append(Data("two\n".utf8))
        XCTAssertEqual(read("kinhin.log"), "one\ntwo\n")
        XCTAssertFalse(exists("kinhin.log.1"))
    }

    func testRotatesWhenTheCapIsExceeded() throws {
        let log = try RotatingLogFile(url: dir.appendingPathComponent("kinhin.log"), maxBytes: 10, keep: 2)
        try log.append(Data("aaaaaa\n".utf8))  // 7 bytes
        try log.append(Data("bbbbbb\n".utf8))  // would reach 14 > 10, rotate first
        XCTAssertEqual(read("kinhin.log.1"), "aaaaaa\n")
        XCTAssertEqual(read("kinhin.log"), "bbbbbb\n")
    }

    func testKeepsOnlyTheConfiguredNumberOfArchives() throws {
        let log = try RotatingLogFile(url: dir.appendingPathComponent("kinhin.log"), maxBytes: 5, keep: 2)
        for name in ["first", "second", "third", "fourth"] {
            try log.append(Data("\(name)\n".utf8))
        }
        XCTAssertEqual(read("kinhin.log"), "fourth\n")
        XCTAssertEqual(read("kinhin.log.1"), "third\n")
        XCTAssertEqual(read("kinhin.log.2"), "second\n")
        XCTAssertFalse(exists("kinhin.log.3"), "the oldest archive must be dropped")
    }

    func testResumesSizeFromAnExistingFile() throws {
        let path = dir.appendingPathComponent("kinhin.log")
        try Data("existing existing\n".utf8).write(to: path)  // 18 bytes
        let log = try RotatingLogFile(url: path, maxBytes: 20, keep: 1)
        try log.append(Data("new\n".utf8))  // 22 > 20
        XCTAssertEqual(read("kinhin.log.1"), "existing existing\n")
        XCTAssertEqual(read("kinhin.log"), "new\n")
    }

    func testSingleLineLargerThanTheCapIsStillWritten() throws {
        let log = try RotatingLogFile(url: dir.appendingPathComponent("kinhin.log"), maxBytes: 4, keep: 1)
        try log.append(Data("far longer than four bytes\n".utf8))
        XCTAssertEqual(read("kinhin.log"), "far longer than four bytes\n")
    }

    func testOpenFailureThrowsInsteadOfBeingSwallowed() {
        let missingDirectory = dir.appendingPathComponent("nope/kinhin.log")
        XCTAssertThrowsError(try RotatingLogFile(url: missingDirectory))
    }

    // MARK: hostile filesystem

    func testSymlinkPlantedAtTheLogPathIsNotFollowed() throws {
        let victim = dir.appendingPathComponent("victim.txt")
        try Data("precious\n".utf8).write(to: victim)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: victim.path)
        let path = dir.appendingPathComponent("kinhin.log")
        try FileManager.default.createSymbolicLink(at: path, withDestinationURL: victim)
        XCTAssertThrowsError(try RotatingLogFile(url: path))
        XCTAssertEqual(read("victim.txt"), "precious\n", "the victim must not be written")
        let mode = try FileManager.default.attributesOfItem(atPath: victim.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o644, "the victim's permissions must not be changed")
    }

    func testTwoWritersToOneFileDoNotOverwriteEachOther() throws {
        let path = dir.appendingPathComponent("kinhin.log")
        let first = try RotatingLogFile(url: path)
        let second = try RotatingLogFile(url: path)
        try first.append(Data("first-1\n".utf8))
        try second.append(Data("second-1\n".utf8))
        try first.append(Data("first-2\n".utf8))
        XCTAssertEqual(read("kinhin.log"), "first-1\nsecond-1\nfirst-2\n")
    }

    func testLoggingRecoversWhenTheArchiveCannotBeRemoved() throws {
        #if !canImport(Darwin)
            throw XCTSkip("needs chflags")
        #else
            let path = dir.appendingPathComponent("kinhin.log")
            // An immutable file squatting on the oldest archive makes the rotation fail on its first step.
            let squatter = dir.appendingPathComponent("kinhin.log.1")
            try Data("old\n".utf8).write(to: squatter)
            XCTAssertEqual(chflags(squatter.path, UInt32(UF_IMMUTABLE)), 0)
            defer { _ = chflags(squatter.path, 0) }
            let log = try RotatingLogFile(url: path, maxBytes: 10, keep: 1)
            try log.append(Data("aaaaaa\n".utf8))
            XCTAssertNoThrow(try log.append(Data("bbbbbb\n".utf8)))  // rotation fails; must not wedge
            XCTAssertNoThrow(try log.append(Data("cccccc\n".utf8)))
            XCTAssertTrue(read("kinhin.log")?.hasSuffix("cccccc\n") == true)
            XCTAssertLessThanOrEqual(read("kinhin.log")?.count ?? 0, 14, "the cap still holds")
            let mode = try FileManager.default.attributesOfItem(atPath: path.path)[.posixPermissions] as? Int
            XCTAssertEqual(mode.map { $0 & 0o777 }, 0o600)
        #endif
    }

    func testLoggingRecoversWhenTheDirectoryIsReadOnlyDuringRotation() throws {
        let path = dir.appendingPathComponent("kinhin.log")
        let log = try RotatingLogFile(url: path, maxBytes: 10, keep: 1)
        try log.append(Data("aaaaaa\n".utf8))
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path) }
        guard access(dir.path, W_OK) != 0 else { throw XCTSkip("running with privileges that ignore directory modes") }
        XCTAssertNoThrow(try log.append(Data("bbbbbb\n".utf8)))
        XCTAssertNoThrow(try log.append(Data("cccccc\n".utf8)))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        XCTAssertTrue(read("kinhin.log")?.contains("cccccc") == true)
    }
}
