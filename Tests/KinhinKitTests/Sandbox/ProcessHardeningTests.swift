import XCTest

@testable import KinhinKit

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// `kinhin` marks itself restricted, which hides its environment from other processes of the same user.
final class ProcessHardeningTests: XCTestCase {
    func testMarkingSetsTheRestrictedFlag() throws {
        #if !os(macOS)
            throw XCTSkip("csops is macOS only")
        #else
            ProcessHardening.markRestricted()
            XCTAssertTrue(ProcessHardening.isRestricted)
        #endif
    }

    #if os(macOS)
        /// The arguments and environment of `pid`, as `KERN_PROCARGS2` gives them to any process of this user.
        private func procargs(of pid: pid_t) -> String {
            var name: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
            var size = 1_048_576
            var buffer = [UInt8](repeating: 0, count: size)
            guard sysctl(&name, 3, &buffer, &size, nil, 0) == 0 else { return "" }
            return String(decoding: buffer.prefix(size), as: UTF8.self)
        }
    #endif

    /// A process always gets its own environment from `KERN_PROCARGS2`, restricted or not, so this shows what is left
    /// for another process to read where System Integrity Protection is off.
    func testMarkingErasesTheEnvironmentTheProcessStartedWith() throws {
        #if !os(macOS)
            throw XCTSkip("KERN_PROCARGS2 is macOS only")
        #else
            let path = try XCTUnwrap(ProcessInfo.processInfo.environment["PATH"])
            ProcessHardening.markRestricted()
            XCTAssertFalse(procargs(of: getpid()).contains("PATH=\(path)"))
            XCTAssertEqual(ProcessInfo.processInfo.environment["PATH"], path, "the process keeps its environment")
        #endif
    }

    /// Another test (or anything) that calls `setenv` on a variable moves it out of the block the process started
    /// with, and the kernel still reports the original. The full serial run failed on exactly this, because an
    /// earlier test had changed `PATH`.
    func testMarkingErasesAVariableThatWasChangedAfterStartup() throws {
        #if !os(macOS)
            throw XCTSkip("KERN_PROCARGS2 is macOS only")
        #else
            let path = try XCTUnwrap(ProcessInfo.processInfo.environment["PATH"])
            setenv("PATH", path + ":/kinhin-test-extra", 1)
            setenv("PATH", path, 1)
            defer { setenv("PATH", path, 1) }
            ProcessHardening.markRestricted()
            XCTAssertFalse(procargs(of: getpid()).contains("PATH=\(path)"))
            XCTAssertEqual(ProcessInfo.processInfo.environment["PATH"], path)
        #endif
    }

    /// Erasing the environment others can read must leave kinhin's own copy: `PATH`, tokens and `KINHIN_*` settings.
    /// It needs a fresh process, because this one's test setup has called `setenv`, which moves `environ` off the stack.
    func testARunningKinhinStillReadsItsOwnEnvironment() throws {
        #if !os(macOS)
            throw XCTSkip("csops is macOS only")
        #else
            let binary = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("kinhin")
            try XCTSkipUnless(
                FileManager.default.isExecutableFile(atPath: binary.path), "kinhin is not built beside the tests")
            let support = TaskTestDates.temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: support) }  // scratch directory
            let logs = support.appendingPathComponent("logs")
            try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
            try Data("line from the relocated log\n".utf8).write(to: logs.appendingPathComponent("kinhin.log"))
            let process = Process()
            process.executableURL = binary
            process.arguments = ["logs"]
            // Shells started from a Mac app have the second one. When it is missing, CoreFoundation adds it at launch
            // with `setenv`, which hides the bug this is about.
            process.environment = ["KINHIN_SUPPORT_DIR": support.path, "__CF_USER_TEXT_ENCODING": "0x1F5:0x0:0x0"]
            let output = Pipe()
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            let printed = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            // Not the output itself: without the variable it is this Mac's real log.
            XCTAssertTrue(printed.contains("line from the relocated log"), "KINHIN_SUPPORT_DIR was not seen")
        #endif
    }

    /// The built `kinhin`, started with a decoy variable.
    func testTheEnvironmentOfARunningKinhinCannotBeRead() throws {
        #if !os(macOS)
            throw XCTSkip("csops is macOS only")
        #else
            let binary = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("kinhin")
            try XCTSkipUnless(
                FileManager.default.isExecutableFile(atPath: binary.path), "kinhin is not built beside the tests")
            let support = TaskTestDates.temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: support) }  // scratch directory
            let process = Process()
            process.executableURL = binary
            // Waits for requests on stdin until it is closed.
            process.arguments = ["mcp"]
            process.environment = ["KINHIN_SUPPORT_DIR": support.path, "DECOY": "DECOY-ENVIRONMENT"]
            let input = Pipe()
            let output = Pipe()
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            defer {
                process.terminate()
                process.waitUntilExit()
            }
            // An answer shows it is past startup. The padding fills the server's 64 KiB read, so it answers while stdin
            // stays open.
            let ping = #"{"jsonrpc":"2.0","id":1,"method":"ping"}"# + "\n"
            _ = signal(SIGPIPE, SIG_IGN)
            try input.fileHandleForWriting.write(contentsOf: Data((ping + String(repeating: " ", count: 65_536)).utf8))
            XCTAssertFalse(output.fileHandleForReading.availableData.isEmpty)
            let seen = procargs(of: process.processIdentifier)
            XCTAssertTrue(seen.contains("mcp"), "positive control: the arguments are readable")
            XCTAssertFalse(seen.contains("DECOY-ENVIRONMENT"))
        #endif
    }
}
