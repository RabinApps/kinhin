import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The shared toolchain cache is writable from a guest job when a project sets `share_cache`, so everything in it is
/// attacker-controlled: timestamps, names, links, special files, depth. These tests plant hostile entries and check the
/// host-side code (pruner, cleanup, reset, mount paths) keeps its footing.
final class ToolchainCacheHostileTests: XCTestCase {
    private var base: URL!
    private var cache: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        // Short on purpose: a unix socket path must fit in `sun_path` (104 bytes).
        base = fm.temporaryDirectory.appendingPathComponent("kh-\(UUID().uuidString.prefix(8))", isDirectory: true)
        cache = base.appendingPathComponent("c", isDirectory: true)
        try fm.createDirectory(at: cache, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        // `rm -rf` walks with fts and so survives trees too deep for FileManager.
        let rm = Process()
        rm.executableURL = URL(fileURLWithPath: "/bin/rm")
        rm.arguments = ["-rf", base.path]
        try? rm.run()
        rm.waitUntilExit()
    }

    private let policy30d = ToolchainCachePolicy(autoPrune: true, maxAgeDays: 30, maxGB: 0)

    /// A (sparse) file of `bytes` with the given mtime.
    @discardableResult
    private func plant(_ relative: String, bytes: Int64 = 1, mtime: Date, in root: URL? = nil) throws -> URL {
        let url = (root ?? cache).appendingPathComponent(relative)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let fd = open(url.path, O_WRONLY | O_CREAT, 0o644)
        XCTAssertGreaterThanOrEqual(fd, 0)
        defer { close(fd) }
        if bytes > 0 { XCTAssertEqual(ftruncate(fd, off_t(bytes)), 0) }
        try setMtime(url, mtime)
        return url
    }

    private func setMtime(_ url: URL, _ date: Date) throws {
        var times = [timeval(tv_sec: Int(date.timeIntervalSince1970), tv_usec: 0)] * 2
        // lutimes: the link itself, never its target.
        XCTAssertEqual(lutimes(url.path, &times), 0, "lutimes \(url.path): errno \(errno)")
    }

    private func exists(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0
    }

    // MARK: - 1. Forged timestamps

    func testAFutureDatedFileCannotPinTheCacheBeyondTheSizeCap() throws {
        let tenYears = Date().addingTimeInterval(10 * 365 * 86_400)
        try plant("a/huge1", bytes: 3_000_000_000, mtime: tenYears)
        try plant("a/huge2", bytes: 3_000_000_000, mtime: tenYears)
        let pruner = ToolchainCachePruner(cacheRoot: cache)

        // Two hours on: both really changed more than the grace window ago.
        let report = pruner.prune(
            policy: ToolchainCachePolicy(autoPrune: true, maxAgeDays: 0, maxGB: 4),
            now: Date().addingTimeInterval(2 * 3600))

        XCTAssertLessThanOrEqual(
            report.remainingBytes ?? .max, 4 * 1_073_741_824, "the cap holds against forged mtimes")
        XCTAssertFalse(report.entries.isEmpty)
    }

    func testAFutureDatedFileStillAgesOut() throws {
        let forged = try plant("npm/forged", mtime: Date().addingTimeInterval(10 * 365 * 86_400))
        let pruner = ToolchainCachePruner(cacheRoot: cache)
        // Judged by when it really changed (ctime), it is 40 days old at this `now`.
        _ = pruner.prune(policy: policy30d, now: Date().addingTimeInterval(40 * 86_400))
        XCTAssertFalse(exists(forged))
    }

    func testAFutureDatedFileJustWrittenIsStillInTheGraceWindow() throws {
        let forged = try plant("npm/forged", mtime: Date().addingTimeInterval(10 * 365 * 86_400))
        let report = ToolchainCachePruner(cacheRoot: cache).prune(
            policy: ToolchainCachePolicy(autoPrune: true, maxAgeDays: 1, maxGB: 0))
        XCTAssertTrue(report.entries.isEmpty, "its change time is now, so it may be mid-write")
        XCTAssertTrue(exists(forged))
    }

    func testEffectiveModifiedRule() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let past = now.addingTimeInterval(-86_400)
        typealias P = ToolchainCachePruner
        XCTAssertEqual(P.effectiveModified(mtime: past, ctime: now, now: now), past)
        XCTAssertEqual(
            P.effectiveModified(mtime: now.addingTimeInterval(60), ctime: now, now: now), now.addingTimeInterval(60),
            "a minute of skew is believed")
        let far = now.addingTimeInterval(86_400 * 3650)
        XCTAssertEqual(P.effectiveModified(mtime: far, ctime: past, now: now), past)
        XCTAssertEqual(P.effectiveModified(mtime: far, ctime: far, now: now), now, "ctime is capped at now")
        XCTAssertEqual(P.effectiveModified(mtime: far, ctime: nil, now: now), now)
    }

    // MARK: - 2. Other deleters never follow links

    /// Plants every flavor of link a guest could leave, all pointing at `victimDir` / `victimFile`.
    private func plantLinks(victimDir: URL, victimFile: URL) throws {
        try fm.createSymbolicLink(at: cache.appendingPathComponent("leaf-link"), withDestinationURL: victimFile)
        try fm.createSymbolicLink(at: cache.appendingPathComponent("dir-link"), withDestinationURL: victimDir)
        try fm.createDirectory(at: cache.appendingPathComponent("sub/deep"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(
            at: cache.appendingPathComponent("sub/deep/dir-link"), withDestinationURL: victimDir)
        try fm.createSymbolicLink(
            at: cache.appendingPathComponent("sub/leaf-link"), withDestinationURL: victimFile)
    }

    private func makeVictims() throws -> (dir: URL, file: URL, inner: URL) {
        let dir = base.appendingPathComponent("victim", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let inner = dir.appendingPathComponent("precious.txt")
        try Data("keep".utf8).write(to: inner)
        let file = base.appendingPathComponent("victim.txt")
        try Data("keep".utf8).write(to: file)
        return (dir, file, inner)
    }

    func testCleanupPlanExecuteNeverFollowsPlantedLinks() async throws {
        let victims = try makeVictims()
        try plantLinks(victimDir: victims.dir, victimFile: victims.file)
        try Data(count: 10).write(to: cache.appendingPathComponent("blob"))
        let plan = CleanupPlan(vms: [], images: [], cacheBytes: 10)

        try await plan.execute(tart: nil, cacheRoot: cache)

        XCTAssertTrue(exists(victims.inner), "a directory behind a link survives")
        XCTAssertTrue(exists(victims.file), "a file behind a link survives")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: cache.path), [], "the cache itself is emptied")
    }

    func testPrunerNeverFollowsPlantedLinks() throws {
        let victims = try makeVictims()
        try plantLinks(victimDir: victims.dir, victimFile: victims.file)
        let old = Date().addingTimeInterval(-90 * 86_400)
        for link in ["leaf-link", "dir-link", "sub/deep/dir-link", "sub/leaf-link"] {
            try setMtime(cache.appendingPathComponent(link), old)
        }

        let pruner = ToolchainCachePruner(cacheRoot: cache)
        _ = pruner.prune(policy: policy30d)

        XCTAssertTrue(exists(victims.inner))
        XCTAssertTrue(exists(victims.file))
        for link in ["leaf-link", "dir-link", "sub/deep/dir-link", "sub/leaf-link"] {
            XCTAssertFalse(exists(cache.appendingPathComponent(link)), "old link \(link) is pruned as a leaf")
        }
    }

    func testResetEverythingNeverFollowsPlantedLinks() async throws {
        let support = base.appendingPathComponent("support", isDirectory: true)
        let cacheDir = support.appendingPathComponent(ToolchainCacheMount.hostDirectoryName, isDirectory: true)
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let victims = try makeVictims()
        try fm.createSymbolicLink(at: cacheDir.appendingPathComponent("dir-link"), withDestinationURL: victims.dir)
        try fm.createSymbolicLink(at: cacheDir.appendingPathComponent("leaf-link"), withDestinationURL: victims.file)
        try fm.createDirectory(at: cacheDir.appendingPathComponent("x/y"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(
            at: cacheDir.appendingPathComponent("x/y/dir-link"), withDestinationURL: victims.dir)
        try Data(count: 10).write(to: cacheDir.appendingPathComponent("blob"))
        let config = support.appendingPathComponent("config.yaml")
        try "accounts: []\n".write(to: config, atomically: true, encoding: .utf8)

        // A fake tart and a throwaway Keychain service: `tart: nil` meant the user's real tart (every `kinhin-*` VM it
        // listed was stopped and deleted) and the wipe emptied the user's real Keychain tokens (issue #240).
        KeychainTokenStore.serviceOverride = "com.kinhin.runner.tests.\(UUID().uuidString)"
        defer {
            _ = try? KeychainTokenStore.deleteAll(service: KeychainTokenStore.service)
            KeychainTokenStore.serviceOverride = nil
        }
        let tart = FakeTart()
        let plan = try await ResetEverything.plan(
            scope: .all, configURL: config, supportRoot: support, isDaemonAlive: { false }, tart: tart,
            keychainAccounts: { [] }, host: .macOS())
        _ = try await ResetEverything.execute(
            plan, tart: tart, shell: FakeShell(), stopFleet: {}, uninstallDaemon: {}, ensureDirs: {})

        XCTAssertTrue(exists(victims.inner))
        XCTAssertTrue(exists(victims.file))
        XCTAssertFalse(exists(cacheDir.appendingPathComponent("dir-link")))
    }

    // MARK: - 3. Scope names stay inside the cache

    func testHostileScopesStayInsideTheCacheRoot() throws {
        let root = base.appendingPathComponent("scoped", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let hostile = [
            "../x", "..", ".", "/abs", "/", "a/../b", "a/b", "", " ", "x\0y", "x\ny", "a:b", "a,b", "..\u{2215}x",
            String(repeating: "a", count: 4000),
        ]
        for scope in hostile {
            let dir = ToolchainCacheMount.hostDirectory(scope: scope, in: root)
            XCTAssertEqual(
                dir.standardizedFileURL.deletingLastPathComponent().path, root.standardizedFileURL.path,
                "scope \(scope.debugDescription) must be exactly one level below the root, got \(dir.path)")
            let name = dir.lastPathComponent
            XCTAssertFalse(name.isEmpty || name == "." || name == "..", "\(scope.debugDescription) → \(name)")
            XCTAssertFalse(name.contains(":"), "a colon would split the mount spec")
            XCTAssertFalse(name.contains(","))
            XCTAssertFalse(name.unicodeScalars.contains { $0.value < 0x20 })
        }
        // Nothing was created beside the root by "../x".
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: base.path).sorted().contains("x"), false)
    }

    func testOrdinaryScopesKeepTheirNameAndDistinctScopesStayDistinct() {
        let root = base.appendingPathComponent("scoped2", isDirectory: true)
        let key = "acme-widgets-1a2b3c4d5e6f"
        XCTAssertEqual(ToolchainCacheMount.hostDirectory(scope: key, in: root).lastPathComponent, key)
        XCTAssertNotEqual(
            ToolchainCacheMount.hostDirectory(scope: "a/b", in: root).lastPathComponent,
            ToolchainCacheMount.hostDirectory(scope: "a_b", in: root).lastPathComponent,
            "two different scopes never collapse into one directory")
        XCTAssertEqual(ToolchainCacheMount.hostDirectory(scope: nil, in: root).path, root.path)
    }

    // MARK: - 4. toolchain_cache_path

    private func parseCachePath(_ value: String) throws -> String? {
        let yaml = """
            accounts:
              - name: github
                forge: github
                scope: "acme/widgets"
            toolchain_cache_path: \(value)
            """
        return try ConfigLoader.parse(yaml, host: .macOS()).storage.toolchainCachePath
    }

    func testToolchainCachePathRejectsWhatCannotBeMounted() {
        let bad = [
            "\"/Volumes/A:B/cache\"", "\"/a/b:ro\"", "\"/a/../b\"", "\"/a/./b\"", "relative/path", "\"~/c\"",
            "\"/a/b\\nc\"", "\"/a/b\\0c\"", "\"/a/b\\rc\"", "\"\"", "\"/\"", "\"/a\\u2028b\"",
        ]
        for value in bad {
            XCTAssertThrowsError(try parseCachePath(value), "\(value) must be rejected")
        }
    }

    func testToolchainCachePathAcceptsSpacesAndCommas() throws {
        XCTAssertEqual(try parseCachePath("\"/Volumes/My Disk/cache,v2\""), "/Volumes/My Disk/cache,v2")
    }

    func testOtherStoragePathsMayStillContainColons() throws {
        let yaml = "accounts:\n  - name: github\n    forge: github\n    scope: \"a/b\"\ntart_home: \"/a:b/tart\"\n"
        XCTAssertEqual(try ConfigLoader.parse(yaml, host: .macOS()).storage.tartHome, "/a:b/tart")
    }

    // MARK: - 5. Robustness

    func testTensOfThousandsOfTinyFilesPruneWithoutTrouble() throws {
        let old = Date().addingTimeInterval(-90 * 86_400)
        for d in 0..<50 {
            let dir = cache.appendingPathComponent("d\(d)", isDirectory: true)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            for f in 0..<400 {
                let path = dir.appendingPathComponent("f\(f)").path
                let fd = open(path, O_WRONLY | O_CREAT, 0o644)
                XCTAssertGreaterThanOrEqual(fd, 0)
                close(fd)
                var times = [timeval(tv_sec: Int(old.timeIntervalSince1970), tv_usec: 0)] * 2
                utimes(path, &times)
            }
        }
        let report = ToolchainCachePruner(cacheRoot: cache).prune(policy: policy30d)
        XCTAssertEqual(report.entries.count, 20_000)
        XCTAssertEqual(report.failedCount, 0)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: cache.path), [], "emptied directories go too")
    }

    func testAVeryDeepTreeDoesNotCrashOrHangThePruner() throws {
        // 2000 levels is far past PATH_MAX as a path; build it with directory descriptors instead.
        var fd = open(cache.path, O_RDONLY | O_DIRECTORY)
        XCTAssertGreaterThanOrEqual(fd, 0)
        var levels = 0
        for _ in 0..<600 {
            guard mkdirat(fd, "d", 0o755) == 0 else { break }
            let next = openat(fd, "d", O_RDONLY | O_DIRECTORY)
            close(fd)
            guard next >= 0 else { fd = -1; break }
            fd = next
            levels += 1
        }
        if fd >= 0 { close(fd) }
        try XCTSkipIf(levels < 500, "the OS refused to build a deep tree (\(levels) levels)")
        try plant("shallow-old", mtime: Date().addingTimeInterval(-90 * 86_400))

        let finished = expectation(description: "prune returns")
        let result = Locked<ToolchainPruneReport?>(nil)
        let root = cache!, policy = policy30d
        Thread.detachNewThread {
            // Deep nesting may exhaust the path-based walk; what matters is that it ends and keeps working.
            let report = ToolchainCachePruner(cacheRoot: root).prune(policy: policy)
            result.withLock { $0 = report }
            finished.fulfill()
        }
        wait(for: [finished], timeout: 60)
        XCTAssertNotNil(result.withLock { $0 })
        XCTAssertFalse(exists(cache.appendingPathComponent("shallow-old")), "the rest of the cache is still pruned")
    }

    func testFifosSocketsAndHardlinksNeitherHangNorBreakTheWalk() throws {
        let old = Date().addingTimeInterval(-90 * 86_400)
        let fifo = cache.appendingPathComponent("fifo")
        XCTAssertEqual(mkfifo(fifo.path, 0o644), 0)
        try setMtime(fifo, old)

        let sock = cache.appendingPathComponent("s")
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(sock.path.utf8)
        try XCTSkipIf(pathBytes.count >= MemoryLayout.size(ofValue: addr.sun_path), "temp path too long for a socket")
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in pathBytes.enumerated() { raw[i] = b }
        }
        let s = hostileUnixSocket()
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                hostileBind(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        XCTAssertEqual(bound, 0)
        close(s)
        try setMtime(sock, old)

        // A hardlink to a file outside the cache: unlinking the link must leave the outside file intact.
        let outside = base.appendingPathComponent("outside.txt")
        try Data("keep".utf8).write(to: outside)
        XCTAssertEqual(link(outside.path, cache.appendingPathComponent("hard").path), 0)
        try setMtime(outside, old)  // link and target share one inode, so this ages both

        let finished = expectation(description: "prune returns")
        let root = cache!, policy = policy30d
        Thread.detachNewThread {
            _ = ToolchainCachePruner(cacheRoot: root).prune(policy: policy)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 30)

        XCTAssertFalse(exists(fifo))
        XCTAssertFalse(exists(sock))
        XCTAssertFalse(exists(cache.appendingPathComponent("hard")))
        XCTAssertEqual(try String(contentsOf: outside, encoding: .utf8), "keep")
    }

    func testASparseHugeFileIsCountedByItsLogicalSize() throws {
        let tb: Int64 = 1 << 40
        try plant("sparse", bytes: tb, mtime: Date().addingTimeInterval(-90 * 86_400))
        let pruner = ToolchainCachePruner(cacheRoot: cache)
        XCTAssertEqual(pruner.totalBytes(), tb, "the cap is on logical size; a sparse file cannot hide")
        XCTAssertEqual(pruner.prune(policy: policy30d).freedBytes, tb)
    }

    func testARootThatIsASymlinkIsNotWalked() throws {
        // Documented behavior: the walk does not follow a link at the root (`toolchain_cache_path` should name the
        // directory itself), so such a cache is simply not pruned, never mis-pruned.
        let real = base.appendingPathComponent("real", isDirectory: true)
        try plant("npm/old", mtime: Date().addingTimeInterval(-90 * 86_400), in: real)
        let linkRoot = base.appendingPathComponent("linkroot")
        try fm.createSymbolicLink(at: linkRoot, withDestinationURL: real)
        let report = ToolchainCachePruner(cacheRoot: linkRoot).prune(policy: policy30d)
        XCTAssertTrue(report.entries.isEmpty, "a root that is itself a link is not walked: nothing is pruned")
        XCTAssertTrue(exists(real.appendingPathComponent("npm/old")), "and nothing behind it is touched")
        XCTAssertTrue(exists(linkRoot))
    }

    // MARK: - 6. Rewritten between the walk and the delete

    func testAFileRewrittenAfterTheWalkIsNotDeleted() throws {
        let file = try plant("npm/pkg", bytes: 100, mtime: Date().addingTimeInterval(-90 * 86_400))
        let pruner = ToolchainCachePruner(cacheRoot: cache)
        var leaves: [ToolchainCachePruner.Leaf] = []
        pruner.collectLeaves(at: cache, into: &leaves, now: Date())
        let walked = try XCTUnwrap(leaves.first)

        // A job rewrites it: same name, new contents, fresh mtime.
        try Data(repeating: 7, count: 100).write(to: file)

        XCTAssertThrowsError(try pruner.removeWithoutFollowingLinks(file, isDirectory: false, expecting: walked)) {
            XCTAssertTrue($0 is ToolchainCachePruner.ChangedSinceWalk)
        }
        XCTAssertTrue(exists(file))
    }

    func testAnUnchangedFileIsDeletedWhenItsSnapshotMatches() throws {
        let file = try plant("npm/pkg", bytes: 100, mtime: Date().addingTimeInterval(-90 * 86_400))
        let pruner = ToolchainCachePruner(cacheRoot: cache)
        var leaves: [ToolchainCachePruner.Leaf] = []
        pruner.collectLeaves(at: cache, into: &leaves, now: Date())
        try pruner.removeWithoutFollowingLinks(file, isDirectory: false, expecting: try XCTUnwrap(leaves.first))
        XCTAssertFalse(exists(file))
    }
}

private func * (lhs: [timeval], rhs: Int) -> [timeval] { Array(repeating: lhs[0], count: rhs) }
