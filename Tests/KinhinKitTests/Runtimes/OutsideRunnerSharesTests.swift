import Foundation
import XCTest

@testable import KinhinKit

final class OutsideRunnerSharesTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private let manager = FileManager.default

    override func setUpWithError() throws {
        scratch = try OutsideRunnerScratch()
        try scratch.makeStepFolders()
    }

    override func tearDown() { scratch?.remove() }

    func testTheFiveFoldersAreShared() throws {
        let mounts = try scratch.shares.mounts(["build", "cache"].map(scratch.share))
        let work = scratch.shares.runnerWork.path
        XCTAssertEqual(mounts.specs, ["build:\(work)/build", "cache:\(work)/cache"])
        XCTAssertEqual(mounts.inodes["build"], scratch.shares.inode(of: "build"))
    }

    func testAnyOtherPathIsRefused() throws {
        let link = scratch.layout.linkedWork.path
        let uuid = OutsideRunnerScratch.uuid
        for path in [
            "/Users", link, "\(link)/\(uuid)", "\(link)/\(uuid)/tmp/..", "\(link)/\(uuid)/./tmp",
            "\(link)/\(uuid)/tmp/",
            "\(link)/\(uuid)/build", "\(link)/\(uuid.uppercased())/tmp", scratch.shares.runnerWork.path + "/tmp",
            "\(link)/../spec.json", "",
        ] {
            XCTAssertThrowsError(try scratch.shares.folder(for: .init(name: "tmp", path: path)), path)
        }
    }

    func testALinkInThePathIsRefused() throws {
        let build = scratch.shares.runnerWork.appendingPathComponent("build")
        try manager.removeItem(at: build)
        try manager.createSymbolicLink(at: build, withDestinationURL: scratch.top)
        XCTAssertThrowsError(try scratch.shares.folder(for: scratch.share("build")))

        let runner = scratch.shares.runnerWork
        try manager.moveItem(at: runner, to: scratch.top.appendingPathComponent("moved"))
        try manager.createSymbolicLink(at: runner, withDestinationURL: scratch.top.appendingPathComponent("moved"))
        XCTAssertThrowsError(try scratch.shares.folder(for: scratch.share("cache")))
    }

    func testAFileIsNoFolder() throws {
        let build = scratch.shares.runnerWork.appendingPathComponent("build")
        try manager.removeItem(at: build)
        try Data().write(to: build)
        XCTAssertThrowsError(try scratch.shares.folder(for: scratch.share("build")))
    }

    /// The guest must not be able to rewrite the scripts that run on this Mac.
    func testTheGuestGetsACopyOfTheScripts() throws {
        let script = scratch.shares.runnerWork.appendingPathComponent("tmp/teardown.sh")
        try Data("original".utf8).write(to: script)
        let mounts = try scratch.shares.mounts([scratch.share("tmp")])
        XCTAssertEqual(mounts.specs, ["tmp:\(scratch.layout.guestTemporary.path)"])
        let copy = scratch.layout.guestTemporary.appendingPathComponent("teardown.sh")
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "original")
        try Data("evil".utf8).write(to: copy)
        scratch.shares.returnLogs()
        XCTAssertEqual(try String(contentsOf: script, encoding: .utf8), "original")
    }

    func testFilesThatResistDeletionAreRemoved() throws {
        _ = try scratch.shares.mounts([scratch.share("tmp")])
        let closed = scratch.layout.guestTemporary.appendingPathComponent("closed", isDirectory: true)
        try manager.createDirectory(at: closed, withIntermediateDirectories: true)
        let frozen = closed.appendingPathComponent("frozen")
        try Data("x".utf8).write(to: frozen)
        #if canImport(Darwin)
            XCTAssertEqual(chflags(frozen.path, UInt32(UF_IMMUTABLE)), 0)
        #endif
        XCTAssertEqual(chmod(closed.path, 0), 0)
        addTeardownBlock {
            _ = chmod(closed.path, 0o700)
            #if canImport(Darwin)
                _ = chflags(frozen.path, 0)
            #endif
        }
        try scratch.shares.discardTemporaryCopy()
        XCTAssertFalse(manager.fileExists(atPath: scratch.layout.guestTemporary.path))
    }

    func testOnlyTheCacheLogComesBackAndNeverThroughALink() throws {
        let tmp = scratch.shares.runnerWork.appendingPathComponent("tmp")
        let victim = scratch.top.appendingPathComponent("victim")
        try Data("secret".utf8).write(to: victim)
        for name in ["cacheTeardown1.log", "cacheTeardown3.log"] {
            try Data().write(to: tmp.appendingPathComponent(name))
        }
        _ = try scratch.shares.mounts([scratch.share("tmp")])
        let copy = scratch.layout.guestTemporary
        try Data("packed".utf8).write(to: copy.appendingPathComponent("cacheTeardown1.log"))
        // Read through a link, written through a link, and a file the runner did not make.
        try manager.removeItem(at: copy.appendingPathComponent("cacheTeardown3.log"))
        try manager.createSymbolicLink(
            at: copy.appendingPathComponent("cacheTeardown3.log"), withDestinationURL: victim)
        try manager.createSymbolicLink(at: tmp.appendingPathComponent("cacheTeardown2.log"), withDestinationURL: victim)
        try Data("evil".utf8).write(to: copy.appendingPathComponent("cacheTeardown2.log"))
        try Data("new".utf8).write(to: copy.appendingPathComponent("cacheTeardown4.log"))
        scratch.shares.returnLogs()
        func text(_ name: String) throws -> String {
            try String(contentsOf: tmp.appendingPathComponent(name), encoding: .utf8)
        }
        XCTAssertEqual(try text("cacheTeardown1.log"), "packed")
        XCTAssertEqual(try text("cacheTeardown3.log"), "")
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "secret")
        XCTAssertFalse(manager.fileExists(atPath: tmp.appendingPathComponent("cacheTeardown4.log").path))
    }
}
