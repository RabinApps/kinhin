import Foundation
import XCTest

/// Trees that resist deletion, for the tests of what removes a run's or a step's files.
extension XCTestCase {
    /// A directory holding what `rm -rf` cannot remove: a `uchg` file, a mode 000 directory, and a link out of it.
    func plant(in directory: URL, outside: URL) throws {
        let files = FileManager.default
        let closed = directory.appendingPathComponent("closed", isDirectory: true)
        try files.createDirectory(at: closed, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: closed.appendingPathComponent("inner"))
        let frozen = directory.appendingPathComponent("frozen")
        try Data("x".utf8).write(to: frozen)
        try Data("keep".utf8).write(to: outside)
        try files.createSymbolicLink(at: directory.appendingPathComponent("link"), withDestinationURL: outside)
        #if canImport(Darwin)
            XCTAssertEqual(chflags(outside.path, UInt32(UF_IMMUTABLE)), 0)
            XCTAssertEqual(chflags(frozen.path, UInt32(UF_IMMUTABLE)), 0)
        #endif
        XCTAssertEqual(chmod(closed.path, 0), 0)
        addTeardownBlock {
            #if canImport(Darwin)
                _ = chflags(outside.path, 0)
                _ = chflags(frozen.path, 0)
            #endif
            _ = chmod(closed.path, 0o700)
        }
    }

    func assertUntouched(_ outside: URL) throws {
        XCTAssertEqual(try String(contentsOf: outside, encoding: .utf8), "keep")
        #if canImport(Darwin)
            var info = stat()
            XCTAssertEqual(stat(outside.path, &info), 0)
            XCTAssertNotEqual(info.st_flags & UInt32(UF_IMMUTABLE), 0, "a link was followed")
        #endif
    }
}
