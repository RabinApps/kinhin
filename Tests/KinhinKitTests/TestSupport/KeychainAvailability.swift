import Foundation
import XCTest

/// Tests that write to the real Keychain need a default keychain. A user without one, such as an isolated `kinhin-rN`
/// runner user (made with `dscl`, never logged in), has no login keychain, and there `SecItemAdd` blocks forever
/// instead of failing, so those tests skip rather than hang the suite. CI gives such a user a scratch keychain
/// (".github/workflows/ci.yml", "Give the runner user a keychain"), so the tests still run there.
enum KeychainAvailability {
    static func skipUnlessDefaultKeychainExists() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["default-keychain"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        // `security default-keychain` prints the path in quotes, indented.
        let path = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"")))
        guard process.terminationStatus == 0, !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
            throw XCTSkip("this user has no default keychain, so a Keychain write would block instead of failing")
        }
    }
}
