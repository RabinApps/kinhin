import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The instance's own disk on Linux: the commands, with a fake shell and mount table, and a real one where the host has
/// FUSE and `fuse2fs`, which a writer cannot fill past its size.
final class OutsideRunnerFuse2fsTests: XCTestCase {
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
        #if os(Linux)
            if Self.hasFuse {
                await bestEffortAsync("tests", "removing the disk") {
                    try await OutsideRunnerVolume(layout: layout).remove()
                }
            }
        #endif
        scratch.remove()
    }

    private func volume(mountInfo: @escaping @Sendable () throws -> String = { "" }) -> OutsideRunnerVolume {
        OutsideRunnerVolume(layout: layout, shell: shell, host: .linux, mountInfo: mountInfo)
    }

    /// A line of `/proc/self/mountinfo` for a mount of `source` at `point`, written as the kernel writes it.
    private static func line(_ id: Int, _ point: String, type: String = "fuse.ext4", source: String) -> String {
        func escaped(_ text: String) -> String {
            text.replacingOccurrences(of: "\\", with: "\\134").replacingOccurrences(of: " ", with: "\\040")
                .replacingOccurrences(of: "\t", with: "\\011").replacingOccurrences(of: "\n", with: "\\012")
        }
        return "\(id) 1 0:\(id) / \(escaped(point)) rw,nosuid,nodev,relatime - \(type) \(escaped(source)) "
            + "rw,user_id=1000,group_id=1000,default_permissions,allow_other"
    }

    // MARK: - The commands

    /// The size (3 GB less 1/256 and 1 MB), a sparse file of this user's alone, the file system without a journal, and the
    /// mount that root may use too.
    func testCreateMakesASparseExt4ImageAndMountsItAsThisUser() async throws {
        do {
            try await volume().create(limit: 3 << 30)
            XCTFail("a disk that is not there was taken for mounted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("its disk was not mounted"), "\(error)")
        }
        XCTAssertEqual(
            shell.calls,
            [
                [
                    OutsideRunnerVolume.mkfs, "-q", "-F", "-m", "0", "-O", "^has_journal,^resize_inode", "-E",
                    "root_owner=\(geteuid()):\(getegid()),lazy_itable_init=1,nodiscard", layout.image.path,
                ],
                [
                    OutsideRunnerVolume.fuse2fs, layout.image.path, layout.volume.path, "-o",
                    "allow_other,default_permissions,noexec,nosuid,nodev",
                ],
            ])
        var info = stat()
        XCTAssertEqual(lstat(layout.image.path, &info), 0)
        XCTAssertEqual(Int64(info.st_size), (3 << 30) - (3 << 30) / 256 - (1 << 20))
        XCTAssertEqual(info.st_mode & 0o777, 0o600)
        XCTAssertLessThan(Int64(info.st_blocks) * 512, 1 << 20, "not sparse")
        // With nothing mounted on it, the folder takes no writes.
        XCTAssertEqual(lstat(layout.volume.path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o500)
    }

    func testAFailedMountSaysWhy() async throws {
        let refusal = "fusermount3: option allow_other only allowed if 'user_allow_other' is set in /etc/fuse.conf"
        shell.scriptedResponses = [
            .init(whenContains: "fuse2fs", .init(exitCode: 1, stdout: "", stderr: refusal))
        ]
        do {
            try await volume().create(limit: 1 << 30)
            XCTFail("created")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("mounting the runner's disk failed"), "\(error)")
            XCTAssertTrue(error.localizedDescription.contains("user_allow_other"), "\(error)")
        }
    }

    func testAPathWithACommaIsRefused() {
        XCTAssertThrowsError(
            try OutsideRunnerVolume.mountArguments(
                image: URL(fileURLWithPath: "/data/a,b/disk.sparseimage"), volume: URL(fileURLWithPath: "/data/disk")))
        XCTAssertNoThrow(
            try OutsideRunnerVolume.mountArguments(
                image: URL(fileURLWithPath: "/data/a b/disk.sparseimage"), volume: URL(fileURLWithPath: "/data/disk")))
    }

    /// Optional fields, escaped spaces, tabs, newlines and backslashes, and a line that does not read as one.
    func testTheMountTableIsRead() {
        let text = [
            "22 1 8:1 / / rw,relatime shared:1 - ext4 /dev/sda1 rw",
            "35 22 0:31 / /run/user/1000 rw,nosuid,nodev shared:5 master:2 - tmpfs tmpfs rw,size=1G",
            Self.line(
                41, "/home/u/kinhin/outside runners/x/disk", source: "/home/u/kinhin/outside runners/x/a\tb\\c\nd"),
            "garbage",
            "50 1 0:50 / /x rw - ",
            "",
        ].joined(separator: "\n")
        XCTAssertEqual(
            OutsideRunnerVolume.mounts(inMountInfo: text),
            [
                .init(point: "/", type: "ext4", source: "/dev/sda1"),
                .init(point: "/run/user/1000", type: "tmpfs", source: "tmpfs"),
                .init(
                    point: "/home/u/kinhin/outside runners/x/disk", type: "fuse.ext4",
                    source: "/home/u/kinhin/outside runners/x/a\tb\\c\nd"),
            ])
    }

    /// Every mount of the image, the one at `volume` and another, and whatever else is at `volume`: the last mounted
    /// first, lazily when a plain unmount fails, and none of another image.
    func testEveryMountOfTheImageIsUnmounted() async throws {
        let table = Locked(
            [
                Self.line(40, "/elsewhere", source: layout.image.path),
                Self.line(41, "/other", source: layout.image.path + ".old"),
                Self.line(42, layout.volume.path, type: "tmpfs", source: "tmpfs"),
                Self.line(43, layout.volume.path, source: layout.image.path),
            ].joined(separator: "\n"))
        shell.scriptedResponses = [.init(whenContains: "/elsewhere", .init(exitCode: 1, stdout: "", stderr: "busy"))]
        let volume = volume { table.withLock { $0 } }
        let mounted = try await volume.attachments()
        XCTAssertEqual(mounted, ["/elsewhere", layout.volume.path])
        do {
            try await volume.remove()
            XCTFail("removed while mounted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("could not be unmounted"), "\(error)")
        }
        let fusermount = OutsideRunnerVolume.fusermount
        XCTAssertEqual(
            shell.calls,
            [
                [fusermount, "-u", "-q", layout.volume.path], [fusermount, "-u", "-q", layout.volume.path],
                [fusermount, "-u", "-q", "/elsewhere"], [fusermount, "-u", "-z", "-q", "/elsewhere"],
            ])

        table.withLock { $0 = Self.line(41, "/other", source: layout.image.path + ".old") }
        try Data("image".utf8).write(to: layout.image)
        try await volume.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: layout.image.path))
    }

    // MARK: - A real disk

    private static var hasFuse: Bool {
        let tools = [OutsideRunnerVolume.mkfs, OutsideRunnerVolume.fuse2fs, OutsideRunnerVolume.fusermount]
        guard FileManager.default.fileExists(atPath: "/dev/fuse"),
            tools.allSatisfy(FileManager.default.isExecutableFile(atPath:))
        else { return false }
        // Another user than root may ask for `allow_other` only where the host lets it.
        let conf = (try? String(contentsOfFile: "/etc/fuse.conf", encoding: .utf8)) ?? ""  // missing: not allowed
        return geteuid() == 0
            || conf.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == "user_allow_other" }
    }

    private func requireFuse() throws {
        #if !os(Linux)
            throw XCTSkip("fuse2fs makes the disk on Linux")
        #else
            guard Self.hasFuse else { throw XCTSkip("no /dev/fuse, fuse2fs, fusermount3 or mkfs.ext4 here") }
        #endif
    }

    /// Writes past the disk's size, as fast as `dd` can, and as a writer that is gone at once: both fail with ENOSPC
    /// and neither puts more on the host's disk than the size. A removal through the mounted disk is refused, and after
    /// `remove` nothing is mounted.
    func testARealDiskTakesNoMoreThanItsSize() async throws {
        try requireFuse()
        let volume = OutsideRunnerVolume(layout: layout, host: .linux)
        let size: Int64 = 300 << 20
        let clock = ContinuousClock()
        let created = try await clock.measure { try await volume.create(limit: size) }
        let free = try XCTUnwrap(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
        XCTAssertLessThan(free, size)
        var info = stat()
        XCTAssertEqual(lstat(layout.volume.path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o700)
        XCTAssertEqual(info.st_uid, geteuid(), "its top folder is this user's")
        let mounted = try await volume.attachments()
        XCTAssertEqual(mounted, [layout.volume.path])

        // Nothing on it runs, root's programs neither.
        let program = layout.volume.appendingPathComponent("true")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/bin/true"), to: program)
        XCTAssertEqual(chmod(program.path, 0o755), 0)
        XCTAssertEqual(access(program.path, X_OK), -1)
        XCTAssertEqual(errno, EACCES)
        let ran = try await Shell().run(["/bin/sh", "-c", "exec \"$1\"", "sh", program.path], cwd: nil, timeout: 30)
        XCTAssertEqual(ran.exitCode, 126, ran.stderr)
        // Nor through the loader, which maps it executable.
        let loader = ["/lib/ld-linux-aarch64.so.1", "/lib64/ld-linux-x86-64.so.2"].first {
            FileManager.default.isExecutableFile(atPath: $0)
        }
        if let loader {
            let loaded = try await Shell().run([loader, program.path], cwd: nil, timeout: 30)
            XCTAssertNotEqual(loaded.exitCode, 0, "ld.so ran a program from the disk")
        }
        try FileManager.default.removeItem(at: program)

        let fill = layout.volume.appendingPathComponent("fill").path
        let dd = try await Shell().run(
            ["/bin/dd", "if=/dev/zero", "of=\(fill)", "bs=1048576", "count=600"], cwd: nil, timeout: 120)
        XCTAssertFalse(dd.succeeded, "wrote 600 MB onto 300 MB")
        XCTAssertTrue(dd.stderr.contains("No space left on device"), dd.stderr)
        let short = try await Shell().run(
            ["/bin/sh", "-c", "exec /bin/dd if=/dev/zero of=\"$1\" bs=1048576 count=600", "sh", fill + "-2"],
            cwd: nil, timeout: 120)
        XCTAssertFalse(short.succeeded)
        XCTAssertTrue(short.stderr.contains("No space left on device"), short.stderr)
        XCTAssertEqual(lstat(layout.image.path, &info), 0)
        let onTheHost = Int64(info.st_blocks) * 512
        print("disk of \(size) bytes: the image takes \(onTheHost) bytes of the host; create took \(created)")
        XCTAssertLessThanOrEqual(onTheHost, size)
        XCTAssertNotNil(
            OutsideRunnerDiskLimit(folder: layout.root, volume: layout.volume, limit: size, floor: 0).fullMessage())

        // Through the mount, nothing is removed; the folders on it neither.
        XCTAssertThrowsError(try RunDirectory.remove(layout.root)) {
            XCTAssertTrue($0.localizedDescription.contains("a volume is mounted at"), "\($0)")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: fill))

        let removed = try await clock.measure { try await volume.remove() }
        print("remove took \(removed)")
        XCTAssertNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
        let left = try await volume.attachments()
        XCTAssertEqual(left, [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: layout.image.path))
    }

    /// A helper killed with its `fuse2fs` leaves a mount that answers nothing; it is found in the mount table and
    /// unmounted all the same, and nothing lands on the host's disk through the bare folder.
    func testTheMountOfAKilledFuse2fsIsRemoved() async throws {
        try requireFuse()
        let volume = OutsideRunnerVolume(layout: layout, host: .linux)
        try await volume.create(limit: 64 << 20)
        let daemons = try FileManager.default.contentsOfDirectory(atPath: "/proc").compactMap { pid_t($0) }.filter {
            let arguments = (try? Data(contentsOf: URL(fileURLWithPath: "/proc/\($0)/cmdline"))) ?? Data()  // gone
            return String(decoding: arguments, as: UTF8.self).contains("fuse2fs\0\(layout.image.path)\0")
        }
        XCTAssertEqual(daemons.count, 1)
        for pid in daemons { kill(pid, SIGKILL) }
        for _ in 0..<100 where daemons.contains(where: { kill($0, 0) == 0 }) {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertThrowsError(
            try OutsideRunnerVolume.available(at: layout.volume, below: layout.root), "positive control")
        try await volume.remove()
        XCTAssertNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
        if geteuid() != 0 {
            XCTAssertFalse(FileManager.default.createFile(atPath: layout.work.path, contents: Data()))
        }
        // And a new one goes where it was.
        try await volume.create(limit: 64 << 20)
        XCTAssertNotNil(try OutsideRunnerVolume.available(at: layout.volume, below: layout.root))
        try await volume.remove()
    }

    /// Emptying a step's folder in place stops at another file system mounted in it, and changes nothing on it.
    func testEmptyingAShareInPlaceStopsAtAMount() async throws {
        try requireFuse()
        try scratch.makeStepFolders()
        let mount = scratch.shares.runnerWork.appendingPathComponent("build/mounted", isDirectory: true)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        let image = scratch.top.appendingPathComponent("other.img")
        XCTAssertTrue(FileManager.default.createFile(atPath: image.path, contents: nil))
        let handle = try FileHandle(forWritingTo: image)
        try handle.truncate(atOffset: 64 << 20)
        try handle.close()
        for arguments in [
            OutsideRunnerVolume.makeFileSystemArguments(image: image, owner: geteuid(), group: getegid()),
            try OutsideRunnerVolume.mountArguments(image: image, volume: mount),
        ] {
            let result = try await Shell().run(arguments, cwd: nil, timeout: 60)
            XCTAssertTrue(result.succeeded, result.stderr)
        }
        addTeardownBlock {
            // Normally unmounted already.
            _ = try? await Shell().run([OutsideRunnerVolume.fusermount, "-u", "-z", mount.path], cwd: nil, timeout: 60)
        }
        let kept = mount.appendingPathComponent("kept")
        try Data("keep".utf8).write(to: kept)
        XCTAssertEqual(chmod(mount.path, 0o500), 0)

        XCTAssertThrowsError(try scratch.shares.emptyInPlace("build")) {
            XCTAssertTrue($0.localizedDescription.contains("a file system is mounted"), "\($0)")
        }
        XCTAssertEqual(try String(contentsOf: kept, encoding: .utf8), "keep")
        var info = stat()
        XCTAssertEqual(lstat(mount.path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o500, "changed on the other file system")
        let unmounted = try await Shell().run(
            [OutsideRunnerVolume.fusermount, "-u", mount.path], cwd: nil, timeout: 60)
        XCTAssertTrue(unmounted.succeeded, unmounted.stderr)
    }
}
