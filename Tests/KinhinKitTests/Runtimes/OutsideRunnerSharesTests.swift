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
        XCTAssertEqual(mounts.folders.map { "\($0.name):\($0.path)" }, ["build:\(work)/build", "cache:\(work)/cache"])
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
        XCTAssertEqual(mounts.folders.map { "\($0.name):\($0.path)" }, ["tmp:\(scratch.layout.guestTemporary.path)"])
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

    // MARK: - What a guest or the runner leaves

    /// Names a guest can give a file: a newline, right-to-left text, a leading dash, the longest name there is, and a
    /// folder nested deeper than a path can name.
    private func plantOddNames(in folder: URL) throws {
        for name in ["new\nline", "\u{202E}gol.exe", "-rf", "--", ".hidden", String(repeating: "n", count: 255)] {
            try Data("x".utf8).write(to: folder.appendingPathComponent(name))
        }
        var fd = systemOpen(folder.path, O_RDONLY | O_DIRECTORY)
        for _ in 0..<120 where fd >= 0 {
            let name = String(repeating: "d", count: 20)
            XCTAssertEqual(mkdirat(fd, name, 0o700), 0)
            let inner = openat(fd, name, O_RDONLY | O_DIRECTORY)
            _ = systemClose(fd)
            fd = inner
        }
        XCTAssertGreaterThanOrEqual(fd, 0)
        _ = systemClose(fd)
    }

    /// A socket file at `url`, whose path may be longer than a socket address: made where the path is short and moved.
    private func socketFile(at url: URL) throws -> Int32 {
        let short = "/tmp/kor-\(UUID().uuidString.prefix(8)).sock"
        let fd = try OutsideRunnerFrame.withAddress(short, systemBind)
        guard rename(short, url.path) == 0 else {
            unlink(short)
            _ = systemClose(fd)
            throw POSIXError(.EIO)
        }
        return fd
    }

    /// Without a deadline a test that hangs on a FIFO would stop the whole suite.
    private func finishes(within seconds: Double, _ work: @escaping @Sendable () -> Void) -> Bool {
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            work()
            done.signal()
        }
        return done.wait(timeout: .now() + seconds) == .success
    }

    func testAStepsFoldersAreDiscardedWhateverItLeftAndNoLinkIsFollowed() async throws {
        var outside: [URL] = []
        for name in ["build", "cache", "artifact", "ssh"] {
            let folder = scratch.shares.runnerWork.appendingPathComponent(name)
            let target = scratch.top.appendingPathComponent("outside-\(name)")
            try plant(in: folder, outside: target)
            try plantOddNames(in: folder)
            outside.append(target)
        }
        let before = ["build", "cache"].map { scratch.shares.inode(of: $0) }
        try scratch.shares.discardStepFolders()
        for name in ["build", "cache", "artifact", "ssh"] {
            let folder = scratch.shares.runnerWork.appendingPathComponent(name)
            XCTAssertEqual(try manager.contentsOfDirectory(atPath: folder.path), [], name)
        }
        #if canImport(Darwin)
            XCTAssertNotEqual(["build", "cache"].map { scratch.shares.inode(of: $0) }, before)
        #else
            // The runner's sandbox has each mounted on itself: they are emptied where they are.
            XCTAssertEqual(["build", "cache"].map { scratch.shares.inode(of: $0) }, before)
        #endif
        XCTAssertFalse(manager.fileExists(atPath: scratch.layout.discarded.path))
        for target in outside { try assertUntouched(target) }
    }

    func testTheGuestsCopyOfTheScriptsGoesWhateverItLeft() async throws {
        _ = try scratch.shares.mounts([scratch.share("tmp")])
        let outside = scratch.top.appendingPathComponent("outside")
        try plant(in: scratch.layout.guestTemporary, outside: outside)
        try plantOddNames(in: scratch.layout.guestTemporary)
        XCTAssertEqual(mkfifo(scratch.layout.guestTemporary.appendingPathComponent("fifo").path, 0o600), 0)
        try scratch.shares.discardTemporaryCopy()
        XCTAssertFalse(manager.fileExists(atPath: scratch.layout.guestTemporary.path))
        try assertUntouched(outside)
    }

    /// The runner's own folder could hold a FIFO or a socket. The copy for the guest fails, and does not wait for a
    /// writer that never comes.
    func testSpecialFilesInTheScriptsFolderFailTheShareWithoutWaiting() throws {
        // How a copy treats a FIFO or a socket is the copy tool's, and the outside runner runs on macOS only.
        #if !canImport(Darwin)
            throw XCTSkip("the outside runner is macOS only")
        #endif
        let tmp = scratch.shares.runnerWork.appendingPathComponent("tmp")
        let fifo = tmp.appendingPathComponent("fifo")
        XCTAssertEqual(mkfifo(fifo.path, 0o600), 0)
        addTeardownBlock {
            // Frees a copy that waits after all.
            let fd = systemOpen(fifo.path, O_WRONLY | O_NONBLOCK)
            if fd >= 0 { _ = systemClose(fd) }
        }
        let (shares, share) = (scratch.shares, scratch.share("tmp"))
        let failed = Locked(false)
        XCTAssertTrue(
            finishes(within: 10) {
                do { _ = try shares.mounts([share]) } catch { failed.withLock { $0 = true } }
            })
        XCTAssertTrue(failed.withLock { $0 })

        try manager.removeItem(at: fifo)
        let socket = try socketFile(at: tmp.appendingPathComponent("socket"))
        defer { _ = systemClose(socket) }
        XCTAssertTrue(finishes(within: 10) { _ = try? shares.mounts([share]) })
        XCTAssertFalse(manager.fileExists(atPath: scratch.layout.guestTemporary.appendingPathComponent("socket").path))
    }

    /// A cache log that is a FIFO, a socket or a folder, one that is far too long, and odd names: nothing waits, and no
    /// more than 4 MB comes back.
    func testTheCacheLogComesBackBoundedWhateverTheGuestMadeOfIt() async throws {
        let tmp = scratch.shares.runnerWork.appendingPathComponent("tmp")
        let names = (1...6).map { "cacheTeardown\($0).log" } + ["cacheTeardown\n-rf.log"]
        for name in names { try Data().write(to: tmp.appendingPathComponent(name)) }
        _ = try scratch.shares.mounts([scratch.share("tmp")])
        let copy = scratch.layout.guestTemporary
        for name in names { try manager.removeItem(at: copy.appendingPathComponent(name)) }
        XCTAssertEqual(mkfifo(copy.appendingPathComponent(names[0]).path, 0o600), 0)
        let socket = try socketFile(at: copy.appendingPathComponent(names[1]))
        defer { _ = systemClose(socket) }
        try manager.createDirectory(at: copy.appendingPathComponent(names[2]), withIntermediateDirectories: false)
        try Data(repeating: 0x41, count: 6 << 20).write(to: copy.appendingPathComponent(names[3]))
        try Data("odd".utf8).write(to: copy.appendingPathComponent(names[6]))
        // The runner's own file is a FIFO nobody reads.
        try manager.removeItem(at: tmp.appendingPathComponent(names[4]))
        XCTAssertEqual(mkfifo(tmp.appendingPathComponent(names[4]).path, 0o600), 0)
        try Data("x".utf8).write(to: copy.appendingPathComponent(names[4]))

        let shares = scratch.shares
        XCTAssertTrue(finishes(within: 10) { shares.returnLogs() })
        func size(_ name: String) -> Int {
            ((try? manager.attributesOfItem(atPath: tmp.appendingPathComponent(name).path))?[.size] as? Int) ?? -1
        }
        XCTAssertEqual(size(names[0]), 0)
        XCTAssertEqual(size(names[1]), 0)
        XCTAssertEqual(size(names[2]), 0)
        XCTAssertEqual(size(names[3]), 4 << 20)
        XCTAssertEqual(size(names[6]), 3)
    }

    // MARK: - No link anywhere, and emptying in place

    /// A link as the last name, or as any folder above it, fails the open; the same path without one opens.
    func testAnOpenWithoutLinksRefusesALinkAnywhereInThePath() throws {
        // `realpath`ed: on macOS the temporary folder is below the link `/var`.
        let base = scratch.layout.root
        let inner = base.appendingPathComponent("a/b", isDirectory: true)
        try manager.createDirectory(at: inner, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: inner.appendingPathComponent("file"))
        try manager.createSymbolicLink(
            at: base.appendingPathComponent("link"), withDestinationURL: base.appendingPathComponent("a"))
        try manager.createSymbolicLink(
            at: inner.appendingPathComponent("last"), withDestinationURL: inner.appendingPathComponent("file"))
        let plain = OutsideRunnerShares.openWithoutLinks(
            inner.appendingPathComponent("file").path, O_RDONLY | O_CLOEXEC)
        XCTAssertGreaterThanOrEqual(plain, 0, "positive control: \(errno)")
        _ = systemClose(plain)
        for path in ["link/b/file", "link/b", "a/b/last"] {
            let fd = OutsideRunnerShares.openWithoutLinks(base.appendingPathComponent(path).path, O_RDONLY | O_CLOEXEC)
            XCTAssertEqual(fd, -1, path)
            XCTAssertEqual(errno, ELOOP, path)
            if fd >= 0 { _ = systemClose(fd) }
        }
    }

    /// Links out of it to a file and to a folder, folders the step closed, a tree deeper than the walk holds folders
    /// open, and names no other tool takes: all gone, the folder itself kept, and nothing a link led to touched.
    func testEmptyingInPlaceKeepsTheFolderAndFollowsNoLink() throws {
        let build = scratch.shares.runnerWork.appendingPathComponent("build", isDirectory: true)
        let before = scratch.shares.inode(of: "build")
        let victim = scratch.top.appendingPathComponent("victim", isDirectory: true)
        try manager.createDirectory(at: victim, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: victim.appendingPathComponent("file"))
        try manager.createSymbolicLink(at: build.appendingPathComponent("to-folder"), withDestinationURL: victim)
        try manager.createSymbolicLink(
            at: build.appendingPathComponent("to-file"), withDestinationURL: victim.appendingPathComponent("file"))
        let closed = build.appendingPathComponent("closed/inner", isDirectory: true)
        try manager.createDirectory(at: closed, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: closed.appendingPathComponent("file"))
        XCTAssertEqual(chmod(closed.path, 0o500), 0)
        XCTAssertEqual(chmod(closed.deletingLastPathComponent().path, 0), 0)
        addTeardownBlock {
            _ = chmod(closed.deletingLastPathComponent().path, 0o700)
            _ = chmod(closed.path, 0o700)
        }
        var fd = systemOpen(build.path, O_RDONLY | O_DIRECTORY)
        for level in 0..<(OutsideRunnerShares.deepest * 3) where fd >= 0 {
            XCTAssertEqual(mkdirat(fd, "d", 0o700), 0)
            let inner = openat(fd, "d", O_RDONLY | O_DIRECTORY)
            _ = systemClose(fd)
            fd = inner
            if level % 50 == 0 { XCTAssertEqual(symlinkat(victim.path, fd, "link"), 0) }
        }
        XCTAssertGreaterThanOrEqual(fd, 0)
        _ = systemClose(fd)
        #if os(Linux)
            // Not UTF-8; macOS's file systems refuse such a name.
            let odd: [CChar] = [0x6f, -1, -2, 0]
            let folder = systemOpen(build.path, O_RDONLY | O_DIRECTORY)
            let file = openat(folder, odd, O_WRONLY | O_CREAT, 0o600)
            XCTAssertGreaterThanOrEqual(file, 0)
            _ = systemClose(file)
            _ = systemClose(folder)
        #endif

        try scratch.shares.emptyInPlace("build")
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: build.path), [])
        XCTAssertEqual(scratch.shares.inode(of: "build"), before)
        XCTAssertEqual(try String(contentsOf: victim.appendingPathComponent("file"), encoding: .utf8), "keep")
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: victim.path), ["file"])
    }

    /// The share folder itself must be reached without a link.
    func testEmptyingInPlaceRefusesALinkedShare() throws {
        let cache = scratch.shares.runnerWork.appendingPathComponent("cache")
        let elsewhere = scratch.top.appendingPathComponent("elsewhere", isDirectory: true)
        try manager.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: elsewhere.appendingPathComponent("file"))
        try manager.removeItem(at: cache)
        try manager.createSymbolicLink(at: cache, withDestinationURL: elsewhere)
        XCTAssertThrowsError(try scratch.shares.emptyInPlace("cache"))
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: elsewhere.path), ["file"])
    }
}
