import Darwin
import Foundation

/// What only Apple's own calls can do, for kinhin's Rust engine. kinhin starts it for each question:
/// docs/plans/rust-flutter/09-macos-helper.md has the protocol and the closed list of what it does.
///
///     kinhin-macos-helper rpc                        answers the one line of JSON on standard input
///     kinhin-macos-helper detach PROGRAM ARGUMENTS…  becomes that program, without launchd
@main
enum HelperMain {
    /// As `kinhin sandbox detach` ends when it cannot start the program.
    static let detachFailed: Int32 = 98
    private static let usage: Int32 = 64

    static func main() {
        exit(run(Array(CommandLine.arguments.dropFirst()), input: .standardInput, output: .standardOutput))
    }

    /// Returns the exit code. After a `detach` that works it does not return.
    static func run(_ arguments: [String], input: FileHandle, output: FileHandle) -> Int32 {
        switch arguments.first {
        case "rpc" where arguments.count == 1:
            output.write(Rpc.answer(to: input.readDataToEndOfFile()))
            return 0
        case "detach":
            complain(Detach.exec(Array(arguments.dropFirst())))
            return detachFailed
        default:
            complain("usage: kinhin-macos-helper rpc | detach PROGRAM ARGUMENTS…")
            return usage
        }
    }

    private static func complain(_ text: String) {
        FileHandle.standardError.write(Data("kinhin-macos-helper: \(text)\n".utf8))
    }
}
