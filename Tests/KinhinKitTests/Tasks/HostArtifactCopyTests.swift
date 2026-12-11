import XCTest

@testable import KinhinKit

/// kinhin copies a host task's artifacts outside any sandbox, while processes the task left behind may still be
/// changing the working directory.
final class HostArtifactCopyTests: XCTestCase {
    private var base = URL(fileURLWithPath: "/")
    private var work: URL { base.appendingPathComponent("work", isDirectory: true) }
    private var outside: URL { base.appendingPathComponent("outside", isDirectory: true) }
    private var destination: URL { base.appendingPathComponent("artifacts", isDirectory: true) }

    override func setUpWithError() throws {
        base = TaskTestDates.temporaryDirectory()
        for directory in [work, outside] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: base)
    }

    private func collect(into destination: URL) async throws -> [String] {
        let execution = HostTaskExecution(
            output: AsyncStream { $0.finish() }, process: Task { 0 }, workDirectory: work, scratch: work)
        return try await execution.collectArtifacts(matching: ["*"], into: destination)
    }

    func testCopiesAreOwnerOnlyAndCarryNoFlags() async throws {
        let source = work.appendingPathComponent("out/locked.txt")
        try FileManager.default.createDirectory(
            at: source.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: source)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: source.path)
        #if canImport(Darwin)
            XCTAssertEqual(chflags(source.path, UInt32(UF_IMMUTABLE)), 0)
            defer { _ = chflags(source.path, 0) }
        #endif

        let copied = try await collect(into: destination)

        XCTAssertEqual(copied, ["out/locked.txt"])
        let copy = destination.appendingPathComponent("out/locked.txt")
        defer {
            #if canImport(Darwin)
                _ = chflags(copy.path, 0)
            #endif
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: copy.path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
        XCTAssertNotEqual(attributes[.immutable] as? Bool, true, "an artifact must stay deletable")
        XCTAssertEqual(try Data(contentsOf: copy), Data("x".utf8))
    }

    func testALinkInTheDestinationIsNotWrittenThrough() async throws {
        let source = work.appendingPathComponent("sub/f.txt")
        try FileManager.default.createDirectory(
            at: source.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: destination.appendingPathComponent("sub"), withDestinationURL: outside)

        // Refusing is an error; what matters is that nothing lands behind the link.
        _ = try? await collect(into: destination)

        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.appendingPathComponent("f.txt").path))
    }

    #if canImport(Darwin)
        /// A left-behind process swaps a directory for a link out of the work directory while kinhin collects.
        func testADirectorySwappedForALinkWhileCollectingLeaksNothing() async throws {
            let directory = work.appendingPathComponent("d")
            let link = base.appendingPathComponent("link")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for index in 0..<50 {
                try Data("fine".utf8).write(to: directory.appendingPathComponent("\(index)"))
                try Data("decoy-secret".utf8).write(to: outside.appendingPathComponent("\(index)"))
            }
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
            let (from, to) = (link.path, directory.path)
            let swapper = Task.detached {
                while !Task.isCancelled { _ = renamex_np(from, to, UInt32(RENAME_SWAP)) }
            }

            var leaked = 0
            for round in 0..<200 where leaked == 0 {
                let target = base.appendingPathComponent("round-\(round)", isDirectory: true)
                // A swap can make one round fail; only what was copied matters.
                _ = try? await collect(into: target)
                let walker = FileManager.default.enumerator(atPath: target.path)
                while let name = walker?.nextObject() as? String {
                    if (try? Data(contentsOf: target.appendingPathComponent(name))) == Data("decoy-secret".utf8) {
                        leaked += 1
                    }
                }
            }
            swapper.cancel()
            await swapper.value

            XCTAssertEqual(leaked, 0)
        }
    #endif
}
