import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class TarFileTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("tar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    private func entries(_ url: URL) throws -> [TarReader.Entry] {
        var reader = TarReader(FileRange(try RandomAccessFile(url)))
        var entries: [TarReader.Entry] = []
        while let entry = try reader.next() { entries.append(entry) }
        return entries
    }

    private func write(_ data: Data) throws -> URL {
        let url = directory.appendingPathComponent(UUID().uuidString)
        try data.write(to: url)
        return url
    }

    /// The archives of the system's own `tar`, in both formats layers come in, with names too long for a plain header.
    func testReadsWhatTarWrites() async throws {
        let long = String(repeating: "a-long-folder-name/", count: 12)
        let source = directory.appendingPathComponent("source")
        try FileManager.default.createDirectory(
            at: source.appendingPathComponent(long), withIntermediateDirectories: true)
        try Data("deep".utf8).write(to: source.appendingPathComponent(long + "file.txt"))
        try Data(repeating: 7, count: 1000).write(to: source.appendingPathComponent("plain"))
        try FileManager.default.createSymbolicLink(
            atPath: source.appendingPathComponent("link").path, withDestinationPath: "/etc/passwd")
        for format in ["pax", "gnu"] {
            let url = directory.appendingPathComponent("\(format).tar")
            let made = try await Shell().run([
                "/usr/bin/env", "tar", "--format", format, "-cf", url.path, "-C", source.path, ".",
            ])
            // macOS's tar has other names for the formats, and no GNU one.
            try XCTSkipUnless(made.succeeded || format == "gnu", made.stderr)
            guard made.succeeded else { continue }
            let entries = try entries(url)
            let files = Dictionary(uniqueKeysWithValues: entries.filter { $0.kind == .file }.map { ($0.path, $0) })
            XCTAssertEqual(try files[long + "file.txt"]?.contents.data(), Data("deep".utf8), format)
            XCTAssertEqual(try files["plain"]?.contents.data(), Data(repeating: 7, count: 1000), format)
            XCTAssertEqual(entries.first { $0.path == "link" }?.kind, .link)
        }
    }

    func testTarReadsWhatIsWritten() async throws {
        let url = directory.appendingPathComponent("made.tar")
        var writer = try TarWriter(creating: url)
        try writer.directory("blobs")
        try writer.file("blobs/a", Data("one".utf8))
        try writer.file("empty", Data())
        try writer.file("b", Data(repeating: 1, count: 512))
        try writer.finish()
        let listed = try await Shell().run(["/usr/bin/env", "tar", "-tf", url.path])
        XCTAssertEqual(listed.outputLines, ["blobs/", "blobs/a", "empty", "b"], listed.stderr)
        XCTAssertEqual(try entries(url).map(\.contents.count), [0, 3, 0, 512])
        XCTAssertThrowsError(try TarWriter(creating: url), "an existing file is not written over")
    }

    /// Over 8 GB the size doesn't fit its field as digits. The header is enough to see that; the file has no contents.
    func testALargeSizeIsWrittenAndReadBack() throws {
        let url = directory.appendingPathComponent("large.tar")
        let size: Int64 = 9_000_000_001
        var writer = try TarWriter(creating: url)
        try writer.beginFile("large", size: size)
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(512 + size + 511))
        try handle.close()
        XCTAssertEqual(try entries(url).map(\.contents.count), [size])
    }

    func testDamagedArchivesAreRefused() throws {
        let good = try ImageArchive.layer([.init(path: "a", text: "hello")])
        XCTAssertEqual(try entries(write(good)).count, 1)
        XCTAssertEqual(try entries(write(good.prefix(1024))).count, 1, "the empty blocks at the end can be missing")
        var flipped = good
        flipped[0] ^= 1
        var negative = good
        negative.replaceSubrange(124..<136, with: Data("-0000000001\0".utf8))
        for (what, data) in [
            ("cut in a header", good.prefix(100)), ("cut in a file", good.prefix(514)), ("a changed name", flipped),
            ("a negative size", negative), ("not a tar", Data(repeating: 65, count: 2048)),
        ] {
            XCTAssertThrowsError(try entries(write(data)), what)
        }
    }

    func testOnlyARegularFileIsRead() throws {
        let link = directory.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "/etc/passwd")
        XCTAssertThrowsError(try RandomAccessFile(link))
        XCTAssertThrowsError(try RandomAccessFile(directory))
        let file = try RandomAccessFile(write(Data([1, 2, 3])))
        XCTAssertThrowsError(try file.read(at: 2, count: 2))
        XCTAssertEqual(try file.read(at: 1, count: 2), Data([2, 3]))
        XCTAssertEqual(FileRange(file).pieces(of: 2).map(\.count), [2, 1])
    }
}
