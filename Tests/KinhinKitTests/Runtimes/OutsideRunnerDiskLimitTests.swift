import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What a step may use of the Mac's disk, and how the VM of one that uses more ends.
/// Free functions: Swift 6.3 on Linux cannot check a `Task` that calls a static member of the test class.
fileprivate func askVM(_ vm: OutsideRunnerVM, _ request: OutsideRunnerRequest) async throws -> String {
    let output = CollectedOutput()
    _ = try await vm.perform(request, output: output)
    return output.text.trimmingCharacters(in: .whitespacesAndNewlines)
}

fileprivate func failureOf(_ vm: OutsideRunnerVM, _ request: OutsideRunnerRequest) async -> String {
    do {
        try await askVM(vm, request)
        return "nothing failed"
    } catch {
        return error.localizedDescription
    }
}

final class OutsideRunnerDiskLimitTests: XCTestCase {
    private static let limit: Int64 = 1 << 20
    private var scratch: OutsideRunnerScratch!
    private var tart: FakeTart!
    private var ssh: FakeSSH!
    private let free = Locked<Int64>(100 << 30)
    /// How often free space was asked for: it stops with the watch.
    private let looks = Locked(0)

    override func setUpWithError() throws {
        // The outside runner is a macOS feature, and these tests lean on how macOS behaves: inodes that are not reused
        // at once, `chflags`, permissions that bind (Linux CI runs as root) and its path limit.
        #if !canImport(Darwin)
            throw XCTSkip("the outside runner is macOS only")
        #endif
        scratch = try OutsideRunnerScratch()
        try scratch.makeStepFolders()
        tart = FakeTart()
        tart.vms = ["base-image": TartVM(name: "base-image", source: "local", status: "stopped")]
        ssh = FakeSSH()
    }

    override func tearDown() { scratch?.remove() }

    private func makeVM(entries: Int = 10_000) -> OutsideRunnerVM {
        let (ssh, free, looks) = (ssh!, free, looks)
        var disk = OutsideRunnerDiskLimit(
            folder: scratch.layout.root, use: .init(bytes: Self.limit, entries: entries), floor: 10 << 30)
        disk.pause = .milliseconds(5)
        disk.spacePause = .milliseconds(5)
        disk.freeSpace = { _ in
            looks.withLock { $0 += 1 }
            let bytes = free.withLock { $0 }
            if bytes < 0 { throw POSIXError(.EIO) }
            return bytes
        }
        return OutsideRunnerVM(
            spec: scratch.spec, shares: scratch.shares,
            tools: .init(
                tart: tart, ssh: { _ in ssh }, disk: disk, imageWindow: .milliseconds(50),
                sshWindow: .milliseconds(50), interval: .milliseconds(5)))
    }

    @discardableResult
    /// Starts a step and returns its VM's address.
    private func start(_ vm: OutsideRunnerVM, _ name: String) async throws -> String {
        try await askVM(vm, .clone(name: name))
        try await askVM(vm, .run(name: name, shares: [scratch.share("build"), scratch.share("cache")]))
        return try await askVM(vm, .ip(name: name))
    }

    private var build: URL { scratch.shares.runnerWork.appendingPathComponent("build") }

    private func write(_ bytes: Int64, to name: String) throws {
        try Data(repeating: 7, count: Int(bytes)).write(to: build.appendingPathComponent(name))
    }

    /// It looks every 5 ms, so a tenth of a second without a look is the end.
    private func assertWatchEnded(line: UInt = #line) async throws {
        for _ in 0..<50 {
            let before = looks.withLock { $0 }
            try await Task.sleep(for: .milliseconds(100))
            if looks.withLock({ $0 }) == before { return }
        }
        XCTFail("still watching", line: line)
    }

    /// Runs a step whose command goes on until it is ended, does `harm` meanwhile and returns what the runner is told.
    private func stepStopped(_ vm: OutsideRunnerVM, _ name: String, by harm: () throws -> Void) async throws -> String {
        let ip = try await start(vm, name)
        ssh.hangingScript = "forever"
        let before = ssh.pinnedExecs.count
        let told = Task { await failureOf(vm, .ssh(ip: ip, command: "forever")) }
        try await waitUntil { self.ssh.pinnedExecs.count > before }
        try harm()
        let message = await told.value
        ssh.hangingScript = nil
        return message
    }

    func testAStepOverTheLimitIsStoppedOnceAndTheNextOneRuns() async throws {
        let vm = makeVM()
        var stops = 0
        let message = try await stepStopped(vm, "a") {
            stops = tart.stopCalls.count
            try write(2 * Self.limit, to: "big")
        }
        XCTAssertTrue(message.contains("over the limit of 0.0 GB (vm.disk_gb)"), message)
        // All done before the runner hears of it: it would go on with the files and make the next step's folders.
        XCTAssertEqual(tart.stopCalls.count, stops + 1)
        XCTAssertEqual(tart.forceStopCalls, [scratch.spec.id], "no time to go on writing")
        XCTAssertNil(tart.vms[scratch.spec.id])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: build.path), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.layout.discarded.path))
        try await assertWatchEnded()

        // The rest of that step gets no VM.
        let again = await failureOf(vm, .run(name: "a", shares: []))
        XCTAssertEqual(again, message)
        let address = await failureOf(vm, .ip(name: "a"))
        XCTAssertEqual(address, message)
        XCTAssertEqual(tart.runCalls.count, 1)
        try await askVM(vm, .stop(name: "a"))
        try await askVM(vm, .delete(names: ["a"]))
        XCTAssertEqual(tart.stopCalls.count, stops + 1)

        try scratch.makeStepFolders()
        let ip = try await start(vm, "b")
        try await askVM(vm, .ssh(ip: ip, command: "true"))
        try await askVM(vm, .delete(names: ["b"]))
        XCTAssertEqual(tart.runCalls.count, 2)
        XCTAssertEqual(tart.forceStopCalls.count, 1, "a step that ends by itself shuts its VM down")
        try await assertWatchEnded()
    }

    func testAStepUnderTheLimitIsLeftAlone() async throws {
        let vm = makeVM()
        let ip = try await start(vm, "a")
        try write(Self.limit / 2, to: "file")
        let before = looks.withLock { $0 }
        try await waitUntil { self.looks.withLock { $0 } > before + 5 }
        try await askVM(vm, .ssh(ip: ip, command: "true"))
        XCTAssertNotNil(tart.vms[scratch.spec.id])
        try await askVM(vm, .delete(names: ["a"]))
        XCTAssertTrue(FileManager.default.fileExists(atPath: build.appendingPathComponent("file").path))
        try await assertWatchEnded()
    }

    func testTheCloneOfAStepOverTheLimitLeavesNoBuild() async throws {
        let vm = makeVM()
        try await askVM(vm, .list)
        for name in ["u_clone", "u_build"] { try await askVM(vm, .clone(name: name)) }
        let message = try await stepStopped(vm, "u_clone") { try write(2 * Self.limit, to: "big") }
        try await askVM(vm, .delete(names: ["u_clone"]))
        let build = await failureOf(vm, .run(name: "u_build", shares: []))
        XCTAssertEqual(build, message)
        XCTAssertEqual(tart.runCalls.count, 1)
    }

    func testLowSpaceStopsTheStepAndBootsNoOther() async throws {
        let vm = makeVM()
        let message = try await stepStopped(vm, "a") { free.withLock { $0 = 9 << 30 } }
        XCTAssertTrue(message.contains("9.0 GB of free disk space, less than the 10.0 GB to keep"), message)
        try scratch.makeStepFolders()
        try await askVM(vm, .delete(names: ["a"]))
        try await askVM(vm, .clone(name: "b"))
        try await askVM(vm, .run(name: "b", shares: [scratch.share("build")]))
        let refused = await failureOf(vm, .ip(name: "b"))
        XCTAssertEqual(refused, message)
        XCTAssertEqual(tart.runCalls.count, 1)

        free.withLock { $0 = 11 << 30 }
        try scratch.makeStepFolders()
        try await askVM(vm, .delete(names: ["b"]))
        _ = try await start(vm, "c")
        XCTAssertEqual(tart.runCalls.count, 2)
        await vm.removeEverything()
    }

    func testWhatCannotBeMeasuredStopsTheStep() async throws {
        let vm = makeVM()
        let message = try await stepStopped(vm, "a") { free.withLock { $0 = -1 } }
        XCTAssertTrue(message.contains("cannot be measured"), message)
        XCTAssertNil(tart.vms[scratch.spec.id])
    }

    func testTooManyFilesStopTheStep() async throws {
        let vm = makeVM(entries: 100)
        let message = try await stepStopped(vm, "a") { for index in 0..<100 { try write(0, to: "\(index)") } }
        XCTAssertTrue(message.contains("more files on this Mac than the limit of 100"), message)
    }

    /// Files that resist deletion must not stay on the disk either.
    func testLockedFilesOfAStoppedStepAreRemoved() async throws {
        let vm = makeVM()
        let message = try await stepStopped(vm, "a") {
            let closed = build.appendingPathComponent("closed")
            try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: false)
            try write(2 * Self.limit, to: "closed/big")
            XCTAssertEqual(chmod(closed.path, 0), 0)
        }
        XCTAssertTrue(message.contains("stopped, because"), message)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: build.path), [])
    }

    func testAVMThatDoesNotGoAtOnceIsDeletedAllTheSame() async throws {
        let vm = makeVM()
        _ = try await stepStopped(vm, "a") {
            tart.failNext("delete", stderr: "busy")
            try write(2 * Self.limit, to: "big")
        }
        XCTAssertNil(tart.vms[scratch.spec.id])
    }

    /// The runner may be making the next step's folders by then.
    func testALimitPassedWhileTheVMIsDeletedTouchesNoFiles() async throws {
        let vm = makeVM()
        _ = try await start(vm, "a")
        tart.blockNextStop()
        let deleted = Task { try await askVM(vm, .delete(names: ["a"])) }
        await tart.waitUntilStopParked()
        try write(2 * Self.limit, to: "big")
        try await assertWatchEnded()
        tart.releaseStop()
        _ = try await deleted.value
        try scratch.makeStepFolders()
        try write(1024, to: "next")
        _ = try await start(vm, "b")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: build.path), ["next"])
        XCTAssertNotNil(tart.vms[scratch.spec.id])
        await vm.removeEverything()
    }

    func testClosingEndsTheWatch() async throws {
        let vm = makeVM()
        _ = try await start(vm, "a")
        await vm.close()
        try await assertWatchEnded()
    }

    func testTheLimitsComeFromTheFleetsSettings() throws {
        func limit(_ diskGB: Int?, _ reserve: Int?) throws -> OutsideRunnerDiskLimit {
            let scratch = try OutsideRunnerScratch(diskGB: diskGB)
            defer { scratch.remove() }
            var spec = scratch.spec
            spec.reserveDiskGB = reserve
            return OutsideRunnerDiskLimit(spec, folder: scratch.layout.root)
        }
        let set = try limit(120, 25)
        XCTAssertEqual([set.use.bytes, set.floor], [120 << 30, 25 << 30])
        let unset = try limit(nil, nil)
        XCTAssertEqual([unset.use.bytes, unset.floor], [50 << 30, 10 << 30])
        XCTAssertGreaterThan(try OutsideRunnerDiskLimit.free(at: scratch.layout.root), 0)
    }
}
