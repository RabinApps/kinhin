import Foundation
import XCTest

/// The helper as kinhin starts it, and processes in real sandboxes that `sandbox-exec` makes.
struct HelperProgram {
    private final class Marker {}

    static func path() throws -> String {
        let folder = Bundle(for: Marker.self).bundleURL.deletingLastPathComponent()
        let path = folder.appendingPathComponent("kinhin-macos-helper").path
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: path), "no built helper at \(path)")
        return path
    }

    struct Output {
        let code: Int32
        let text: String
        let errors: String
    }

    static func run(_ program: String, _ arguments: [String], input: String = "") throws -> Output {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        let (stdin, stdout, stderr) = (Pipe(), Pipe(), Pipe())
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        let text = String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let errors = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return Output(code: process.terminationStatus, text: text, errors: errors)
    }
}
