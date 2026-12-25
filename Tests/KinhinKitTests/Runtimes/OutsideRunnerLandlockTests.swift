import Foundation
import XCTest

@testable import KinhinKit

/// `__outside-runner-exec`'s options, and the loader it must let run.
final class OutsideRunnerLandlockTests: XCTestCase {
    func testTheOptionsComeBackAsGiven() throws {
        let rules = OutsideRunnerLandlock(
            execute: ["/bin/sh", "/a b/jdk"], write: ["/w"], read: ["/usr/lib", "/etc"], ports: [61_443])
        let command = ["/bin/sh", "-c", "exec \"$@\"", "sh", "--exec", "/x", "--"]
        let parsed = try OutsideRunnerLandlock.parse(rules.arguments + ["--"] + command)
        XCTAssertEqual(parsed.rules, rules)
        XCTAssertEqual(parsed.command, command, "what follows -- is the command, options and all")
        XCTAssertEqual(try OutsideRunnerLandlock.parse(["--", "/bin/true"]).rules, OutsideRunnerLandlock())
    }

    func testWhatCannotBeReadIsRefused() {
        for bad in [
            [], ["/bin/true"], ["--"], ["--", "true"], ["--exec", "/x"], ["--exec"],
            ["--exec", "relative", "--", "/x"],
            ["--exec", "/a\nb", "--", "/x"], ["--read", "/a\u{7F}", "--", "/x"], ["--tcp", "0", "--", "/x"],
            ["--tcp", "70000", "--", "/x"], ["--tcp", "http", "--", "/x"], ["--other", "/x", "--", "/x"],
            ["--exec", "--", "/x"], ["--", "/x", "a\u{0}b"],
        ] {
            XCTAssertThrowsError(try OutsideRunnerLandlock.parse(bad), "\(bad)") {
                XCTAssertTrue($0 is OutsideRunnerRequest.Refused, "\($0)")
            }
        }
    }

    /// Fail closed: where the kernel has no Landlock, as on a Mac, nothing is restricted and nothing runs.
    func testNoLandlockMeansNoStart() throws {
        guard OutsideRunnerLandlock.abi == nil else { throw XCTSkip("this kernel has Landlock") }
        XCTAssertThrowsError(try OutsideRunnerLandlock(read: ["/"]).enforce()) {
            XCTAssertTrue($0 is OutsideRunnerLandlock.Unavailable, "\($0)")
        }
        XCTAssertEqual(OutsideRunnerExecCommand.run(["--", "/usr/bin/true"]), 1)
    }

    func testTheInterpreterOfAnELFProgram() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-elf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }  // scratch; a leftover is harmless
        let loader = "/lib64/ld-linux-x86-64.so.2"
        let program = folder.appendingPathComponent("program")
        try Self.elf(interpreter: loader).write(to: program)
        XCTAssertEqual(OutsideRunnerLandlock.interpreter(of: program.path), loader)
        let script = folder.appendingPathComponent("script")
        try Data("#!/bin/sh\n".utf8).write(to: script)
        XCTAssertNil(OutsideRunnerLandlock.interpreter(of: script.path))
        XCTAssertNil(OutsideRunnerLandlock.interpreter(of: folder.appendingPathComponent("missing").path))
        var truncated = Self.elf(interpreter: loader)
        truncated.removeLast(40)
        try truncated.write(to: program)
        XCTAssertNil(OutsideRunnerLandlock.interpreter(of: program.path))
        #if os(Linux)
            XCTAssertNotNil(OutsideRunnerLandlock.interpreter(of: "/bin/sh"), "this host's own shell")
        #endif
    }

    /// A 64-bit little-endian ELF header, one `PT_INTERP` entry and its path.
    private static func elf(interpreter: String) -> Data {
        func bytes(_ value: UInt64, _ count: Int) -> [UInt8] { (0..<count).map { UInt8((value >> (8 * $0)) & 0xFF) } }
        let name = Array(interpreter.utf8) + [0]
        var header = [0x7F, 0x45, 0x4C, 0x46, 2, 1, 1] + [UInt8](repeating: 0, count: 57)
        header.replaceSubrange(32..<40, with: bytes(64, 8))  // e_phoff
        header.replaceSubrange(54..<56, with: bytes(56, 2))  // e_phentsize
        header.replaceSubrange(56..<58, with: bytes(1, 2))  // e_phnum
        var entry = bytes(3, 4) + [UInt8](repeating: 0, count: 52)
        entry.replaceSubrange(8..<16, with: bytes(120, 8))  // p_offset
        entry.replaceSubrange(32..<40, with: bytes(UInt64(name.count), 8))  // p_filesz
        return Data(header + entry + name)
    }
}
