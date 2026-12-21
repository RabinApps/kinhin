import Foundation
import XCTest

@testable import KinhinKit

final class OutsideRunnerDiskUseTests: XCTestCase {
    private let manager = FileManager.default
    private var top: URL!
    private var folder: URL { top.appendingPathComponent("measured", isDirectory: true) }

    override func setUpWithError() throws {
        // The outside runner is a macOS feature, and these tests lean on how macOS behaves: inodes that are not reused
        // at once, `chflags`, permissions that bind (Linux CI runs as root) and its path limit.
        #if !canImport(Darwin)
            throw XCTSkip("the outside runner is macOS only")
        #endif
        top = manager.temporaryDirectory.appendingPathComponent("kinhin-disk-use-\(UUID().uuidString)")
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { if let top { try RunDirectory.remove(top) } }

    private func write(_ kilobytes: Int, to path: String) throws {
        let file = top.appendingPathComponent(path)
        try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 7, count: kilobytes * 1024).write(to: file)
    }

    private func measure(limitKB: Int = 1 << 20) -> OutsideRunnerDiskUse.Finding {
        OutsideRunnerDiskUse(bytes: Int64(limitKB) * 1024).measure(folder)
    }

    private func measuredKB() throws -> Int {
        guard case .within(let bytes) = measure() else {
            XCTFail("\(measure())")
            return -1
        }
        return Int(bytes / 1024)
    }

    func testItAddsUpFilesInEveryFolder() throws {
        try write(256, to: "measured/a")
        try write(256, to: "measured/b c/\u{e9}/d")
        XCTAssertTrue((512..<640).contains(try measuredKB()))
        guard case .tooLarge(let bytes) = measure(limitKB: 300) else { return XCTFail("\(measure(limitKB: 300))") }
        XCTAssertGreaterThan(bytes, 300 * 1024)
    }

    func testASparseFileCountsForWhatItHolds() throws {
        try write(64, to: "measured/sparse")
        let file = try FileHandle(forWritingTo: folder.appendingPathComponent("sparse"))
        try file.truncate(atOffset: 8 << 30)
        try file.close()
        XCTAssertLessThan(try measuredKB(), 1024)
    }

    func testHardLinksCountOnce() throws {
        try write(256, to: "measured/a")
        for index in 0..<4 {
            try manager.linkItem(
                at: folder.appendingPathComponent("a"), to: folder.appendingPathComponent("link\(index)"))
        }
        XCTAssertTrue((256..<384).contains(try measuredKB()))
    }

    func testLinksAreNotFollowed() throws {
        try write(1024, to: "outside/big")
        for (name, target) in [("folder", "../outside"), ("file", "../outside/big"), ("loop", "."), ("gone", "none")] {
            try manager.createSymbolicLink(
                atPath: folder.appendingPathComponent(name).path, withDestinationPath: target)
        }
        XCTAssertLessThan(try measuredKB(), 128)
        // Nor when the folder itself was exchanged for one.
        let link = top.appendingPathComponent("link")
        try manager.createSymbolicLink(at: link, withDestinationURL: folder)
        guard case .unreadable = OutsideRunnerDiskUse(bytes: 1 << 30).measure(link) else { return XCTFail("followed") }
    }

    func testTooManyFilesOrFoldersEndTheCount() throws {
        for index in 0..<20 { try write(0, to: "measured/\(index)/file") }
        XCTAssertEqual(OutsideRunnerDiskUse(bytes: 1 << 30, entries: 39).measure(folder), .tooManyFiles)
        XCTAssertEqual(OutsideRunnerDiskUse(bytes: 1 << 30, folders: 19).measure(folder), .tooManyFiles)
        guard case .within = OutsideRunnerDiskUse(bytes: 1 << 30, entries: 40, folders: 20).measure(folder) else {
            return XCTFail("within both")
        }
    }

    func testWhatCannotBeReadIsNotTakenForEmpty() throws {
        try write(64, to: "measured/closed/file")
        let closed = folder.appendingPathComponent("closed").path
        // Without the first the names cannot be listed, without the second the sizes cannot be asked.
        for mode: mode_t in [0o300, 0o600] {
            XCTAssertEqual(chmod(closed, mode), 0)
            guard case .unreadable = measure() else { return XCTFail("\(String(mode, radix: 8)) was missed") }
        }
        // A file that cannot be opened has a size all the same.
        XCTAssertEqual(chmod(closed, 0o700), 0)
        XCTAssertEqual(chmod(closed + "/file", 0), 0)
        XCTAssertGreaterThanOrEqual(try measuredKB(), 64)
        try manager.removeItem(at: folder)
        guard case .unreadable = measure() else { return XCTFail("a folder that is not there was measured") }
    }

    /// Deeper than a path can name: found, and still removed.
    func testAVeryDeepFolderIsNotMissed() throws {
        let name = String(repeating: "d", count: 200)
        var parent = systemOpen(folder.path, O_RDONLY | O_DIRECTORY)
        for _ in 0..<8 {
            XCTAssertEqual(mkdirat(parent, name, 0o700), 0)
            let next = openat(parent, name, O_RDONLY | O_DIRECTORY)
            _ = systemClose(parent)
            parent = next
        }
        _ = systemClose(parent)
        guard case .unreadable = measure() else { return XCTFail("\(measure())") }
        try RunDirectory.remove(folder)
        XCTAssertFalse(manager.fileExists(atPath: folder.path))
    }

    func testFilesThatComeAndGoDoNotDisturbIt() async throws {
        try write(256, to: "measured/stays")
        let (folder, done) = (folder, Locked(false))
        let churn = Task.detached {
            let manager = FileManager.default
            var round = 0
            while !done.withLock({ $0 }) {
                round += 1
                let parent = folder.appendingPathComponent("churn\(round % 7)")
                try manager.createDirectory(
                    at: parent.appendingPathComponent("a/b"), withIntermediateDirectories: true)
                for index in 0..<10 { try Data([1]).write(to: parent.appendingPathComponent("a/\(index)")) }
                try manager.removeItem(at: parent)
            }
        }
        for _ in 0..<200 {
            guard case .within(let bytes) = measure() else {
                XCTFail("\(measure())")
                break
            }
            XCTAssertGreaterThanOrEqual(bytes, 256 * 1024)
        }
        done.withLock { $0 = true }
        try await churn.value
    }
}
