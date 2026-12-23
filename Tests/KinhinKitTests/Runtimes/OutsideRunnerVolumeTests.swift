import Foundation
import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The instance's own disk on macOS: the commands, with a fake `hdiutil`, and a real one on this Mac that a writer
/// cannot fill past its size. `OutsideRunnerFuse2fsTests` has Linux's.
final class OutsideRunnerVolumeTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private var shell: FakeShell!
    private var layout: OutsideRunnerLayout { scratch.layout }

    override func setUpWithError() throws {
        scratch = try OutsideRunnerScratch()
        shell = FakeShell()
    }

    override func tearDown() async throws {
        guard let scratch else { return }
        // A real disk a failed test left mounted.
        #if canImport(Darwin)
            await bestEffortAsync("tests", "removing the disk") {
                try await OutsideRunnerVolume(layout: layout).remove()
            }
        #endif
        scratch.remove()
    }

    private func info(_ images: [(path: String, devices: [String])]) throws -> String {
        let plist: [String: Any] = [
            "framework": "1.0",
            "images": images.map { image in
                [
                    "image-path": image.path,
                    "system-entities": image.devices.map { ["dev-entry": $0, "content-hint": "x"] },
                ] as [String: Any]
            },
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        return String(decoding: data, as: UTF8.self)
    }

    func testTheImageIsFoundAmongOthersByItsPath() throws {
        let plist = try info([
            ("/System/Library/AssetsV2/x.dmg", ["/dev/disk6", "/dev/disk6s1"]),
            (layout.image.path, ["/dev/disk12", "/dev/disk12s1", "/dev/disk13", "/dev/disk13s1"]),
            (layout.image.path + ".old", ["/dev/disk14"]),
        ])
        XCTAssertEqual(try OutsideRunnerVolume.devices(of: layout.image, inInfo: Data(plist.utf8)), ["/dev/disk12"])
        XCTAssertEqual(try OutsideRunnerVolume.devices(of: layout.image, inInfo: Data(try info([]).utf8)), [])
        XCTAssertThrowsError(try OutsideRunnerVolume.devices(of: layout.image, inInfo: Data("nonsense".utf8)))
    }

    /// The size (3 GB less 1/64 and 16 MB), the file system, the mount options that keep it out of Finder and honour owners, and the path.
    func testCreateAsksForASparseAPFSDiskAndFailsWhenNothingIsMounted() async throws {
        shell.scriptedResponses = [.init(whenContains: "info", .init(exitCode: 0, stdout: try info([]), stderr: ""))]
        let volume = OutsideRunnerVolume(layout: layout, shell: shell, host: .macOS)
        do {
            try await volume.create(limit: 3 << 30)
            XCTFail("a disk that is not there was taken for mounted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("its disk was not mounted"), "\(error)")
        }
        let hdiutil = shell.calls.filter { $0.first == OutsideRunnerVolume.hdiutil }.map { Array($0.dropFirst()) }
        XCTAssertEqual(hdiutil.first, ["info", "-plist"], "an old disk is detached first")
        XCTAssertTrue(
            hdiutil.contains([
                "create", "-size", "3008m", "-type", "SPARSE", "-fs", "APFS", "-volname",
                "kinhin-\(scratch.spec.id)", layout.image.path,
            ]), "\(hdiutil)")
        XCTAssertTrue(
            hdiutil.contains([
                "attach", "-nobrowse", "-noautoopen", "-noverify", "-owners", "on", "-mountpoint",
                layout.volume.path, layout.image.path,
            ]), "\(hdiutil)")
        // With nothing mounted on it, the folder takes no writes.
        var info = stat()
        XCTAssertEqual(lstat(layout.volume.path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o500)
    }

    func testAFailedCreateSaysWhy() async throws {
        shell.scriptedResponses = [
            .init(whenContains: "info", .init(exitCode: 0, stdout: try info([]), stderr: "")),
            .init(whenContains: "create", .init(exitCode: 1, stdout: "", stderr: "hdiutil: create failed - no space")),
        ]
        var volume = OutsideRunnerVolume(layout: layout, shell: shell, host: .macOS)
        volume.retryDelay = .zero
        do {
            try await volume.create(limit: 1 << 30)
            XCTFail("created")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("making the runner's disk failed"), "\(error)")
            XCTAssertTrue(error.localizedDescription.contains("no space"), "\(error)")
        }
        XCTAssertFalse(shell.calls.contains { $0.contains("attach") })
        XCTAssertEqual(shell.calls.filter { $0.contains("create") }.count, 3, "tried three times, then gave up")
    }

    /// hdiutil sometimes fails once on a busy Mac: the half-made disk is removed and the disk made again.
    func testACreateThatFailsOnceIsTriedAgain() async throws {
        let flaky = FailsOnce(failing: "create", shell: shell)
        shell.scriptedResponses = [.init(whenContains: "info", .init(exitCode: 0, stdout: try info([]), stderr: ""))]
        var volume = OutsideRunnerVolume(layout: layout, shell: flaky, host: .macOS)
        volume.retryDelay = .zero
        do {
            try await volume.create(limit: 1 << 30)
            XCTFail("a disk that is not there was taken for mounted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("its disk was not mounted"), "\(error)")
        }
        let hdiutil = shell.calls.map { $0.dropFirst().first ?? "" }
        XCTAssertEqual(hdiutil.filter { $0 == "create" }.count, 2, "\(hdiutil)")
        XCTAssertEqual(hdiutil.filter { $0 == "attach" }.count, 1, "\(hdiutil)")
        let failed = try XCTUnwrap(hdiutil.firstIndex(of: "create"))
        XCTAssertEqual(hdiutil[failed + 1], "info", "the failed try is undone before the next")
    }

    /// A busy disk is forced off; one that stays attached all the same is an error, not a removal that went fine.
    func testADiskThatStaysAttachedIsAnError() async throws {
        try Data("image".utf8).write(to: layout.image)
        shell.scriptedResponses = [
            .init(
                whenContains: "info",
                .init(
                    exitCode: 0, stdout: try info([(layout.image.path, ["/dev/disk20", "/dev/disk20s1"])]), stderr: "")
            ),
            .init(whenContains: "detach", .init(exitCode: 16, stdout: "", stderr: "Resource busy")),
        ]
        do {
            try await OutsideRunnerVolume(layout: layout, shell: shell, host: .macOS).remove()
            XCTFail("removed")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("could not be unmounted"), "\(error)")
        }
        let detaches = shell.calls.filter { $0.contains("detach") }.map { Array($0.dropFirst()) }
        XCTAssertEqual(
            detaches, [["detach", "-quiet", "/dev/disk20"], ["detach", "-quiet", "-force", "/dev/disk20"]])
        XCTAssertTrue(FileManager.default.fileExists(atPath: layout.image.path), "deleted while attached")
    }

    func testRemovingWhatIsNotThereIsNothing() async throws {
        shell.scriptedResponses = [.init(whenContains: "info", .init(exitCode: 0, stdout: try info([]), stderr: ""))]
        try await OutsideRunnerVolume(layout: layout, shell: shell, host: .macOS).remove()
        XCTAssertFalse(shell.calls.contains { $0.contains("detach") })
    }

    // MARK: - A real disk

    /// Writes past the disk's size, as fast as `dd` can, and as a writer that is gone at once: neither puts more on this
    /// Mac's disk than the size. A removal through the mounted disk is refused, and after `remove` nothing is attached.
    func testARealDiskTakesNoMoreThanItsSize() async throws {
        #if !canImport(Darwin)
            throw XCTSkip("disk images are macOS only")
        #else
            let volume = OutsideRunnerVolume(layout: layout)
            let size: Int64 = 300 << 20
            let clock = ContinuousClock()
            let created = try await clock.measure { try await volume.create(limit: size) }
            let free = try XCTUnwrap(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
            XCTAssertLessThan(free, size)
            var info = stat()
            XCTAssertEqual(lstat(layout.volume.path, &info), 0)
            XCTAssertEqual(info.st_mode & 0o777, 0o700)
            XCTAssertEqual(info.st_uid, geteuid(), "owners are honoured")

            let fill = layout.volume.appendingPathComponent("fill").path
            let dd = try await Shell().run(
                ["/bin/dd", "if=/dev/zero", "of=\(fill)", "bs=1048576", "count=600"], cwd: nil, timeout: 120)
            XCTAssertFalse(dd.succeeded, "wrote 600 MB onto 300 MB")
            XCTAssertTrue(dd.stderr.contains("No space left on device"), dd.stderr)
            // A short writer: it is gone before anyone could look.
            let short = try await Shell().run(
                ["/bin/sh", "-c", "exec /bin/dd if=/dev/zero of=\"$1\" bs=1048576 count=600", "sh", fill + "-2"],
                cwd: nil, timeout: 120)
            XCTAssertFalse(short.succeeded)
            let onTheMac = try allocated(layout.image)
            print("disk of \(size) bytes: the image takes \(onTheMac) bytes of this Mac; create took \(created)")
            XCTAssertLessThanOrEqual(onTheMac, size)
            XCTAssertNotNil(
                OutsideRunnerDiskLimit(
                    folder: layout.root, volume: layout.volume, limit: size, floor: 0
                ).fullMessage())

            // Through the mount, nothing is removed; the folders on it neither.
            XCTAssertThrowsError(try RunDirectory.remove(layout.root)) {
                XCTAssertTrue($0.localizedDescription.contains("a volume is mounted at"), "\($0)")
            }
            XCTAssertThrowsError(try RunDirectory.remove(layout.volume))
            XCTAssertTrue(FileManager.default.fileExists(atPath: fill))
            XCTAssertTrue(FileManager.default.fileExists(atPath: layout.image.path))

            let removed = try await clock.measure { try await volume.remove() }
            print("remove took \(removed)")
            XCTAssertNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
            let attached = try await volume.attachments()
            XCTAssertEqual(attached, [])
            XCTAssertFalse(FileManager.default.fileExists(atPath: layout.image.path))
            try RunDirectory.remove(layout.root)
        #endif
    }

    /// A volume unmounted by itself leaves the image attached; it is found and detached all the same.
    func testAnUnmountedVolumesImageIsDetached() async throws {
        #if !canImport(Darwin)
            throw XCTSkip("disk images are macOS only")
        #else
            let volume = OutsideRunnerVolume(layout: layout)
            try await volume.create(limit: 64 << 20)
            let unmounted = try await Shell().run(["/sbin/umount", layout.volume.path], cwd: nil, timeout: 60)
            XCTAssertTrue(unmounted.succeeded, unmounted.stderr)
            XCTAssertNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
            let stillAttached = try await volume.attachments()
            XCTAssertEqual(stillAttached.count, 1, "positive control: still attached")
            // Nothing lands on this Mac's disk through the bare folder.
            XCTAssertFalse(FileManager.default.createFile(atPath: layout.work.path, contents: Data()))
            try await volume.remove()
            let attached = try await volume.attachments()
            XCTAssertEqual(attached, [])
            // And a new one goes where it was.
            try await volume.create(limit: 64 << 20)
            XCTAssertNotNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
            try await volume.remove()
        #endif
    }

    private func allocated(_ file: URL) throws -> Int64 {
        var info = stat()
        guard lstat(file.path, &info) == 0 else { throw POSIXError(.ENOENT) }
        return Int64(info.st_blocks) * 512
    }
}

/// Answers the first call whose argv contains `failing` with exit 1, then hands every call to `shell`.
private final class FailsOnce: ShellRunning {
    private let failing: String
    private let shell: FakeShell
    private let failed = Mutex(false)

    init(failing: String, shell: FakeShell) {
        self.failing = failing
        self.shell = shell
    }

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        let fail =
            argv.contains(failing)
            && failed.withLock { done in
                defer { done = true }
                return !done
            }
        let result = try await shell.run(argv, cwd: cwd, timeout: timeout)
        return fail ? ShellResult(exitCode: 1, stdout: "", stderr: "hdiutil: create failed - Resource busy") : result
    }
}
