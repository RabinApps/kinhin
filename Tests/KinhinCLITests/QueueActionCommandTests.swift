import Foundation
import XCTest

@testable import KinhinTestSupport

/// `kinhin requeue` and `kinhin skip`, run as the built binary so the real argument routing is covered. Each run gets an
/// empty `KINHIN_SUPPORT_DIR`, so there is no daemon socket to reach and nothing can touch the user's fleet.
final class QueueActionCommandTests: XCTestCase {
    private let commands = ["requeue", "skip"]

    func testAForgeWithoutYesOnlyPreviews() throws {
        for command in commands {
            let result = try kinhin([command, "github"])
            XCTAssertEqual(result.status, 0, result.stderr)
            XCTAssertEqual(result.stdout, "would \(command) the queued jobs of 'GitHub' (use --yes to confirm)\n")
        }
    }

    func testYesGoesOnToTheDaemon() throws {
        for command in commands {
            for arguments in [[command, "github", "--yes"], [command, "--yes", "github"]] {
                let result = try kinhin(arguments)
                XCTAssertEqual(result.status, 4, "\(arguments): \(result.stderr)")
                XCTAssertTrue(result.stderr.contains("no daemon running"), "\(arguments): \(result.stderr)")
                XCTAssertEqual(result.stdout, "")
            }
        }
    }

    func testAMissingForgeIsAUsageError() throws {
        for command in commands {
            for arguments in [[command], [command, "--yes"]] {
                let result = try kinhin(arguments)
                XCTAssertEqual(result.status, 2, "\(arguments): \(result.stderr)")
                XCTAssertTrue(
                    result.stderr.contains("usage: kinhin \(command) <forge> [--yes]"),
                    "\(arguments): \(result.stderr)")
            }
        }
    }

    func testAnUnknownForgeIsAUsageError() throws {
        for command in commands {
            let result = try kinhin([command, "sourcehut", "--yes"])
            XCTAssertEqual(result.status, 2, result.stderr)
            XCTAssertTrue(result.stderr.contains("unknown forge 'sourcehut'; available: github"), result.stderr)
        }
    }

    // MARK: - Running the binary

    /// Where SwiftPM put the `kinhin` binary: next to the test bundle.
    private var binary: URL {
        #if os(macOS)
            let products = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        #else
            let products = Bundle.main.bundleURL
        #endif
        return products.appendingPathComponent("kinhin")
    }

    private func kinhin(_ arguments: [String]) throws -> (status: Int32, stdout: String, stderr: String) {
        // It must exist before the run: a missing support directory triggers the pre-rename migration into it.
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        // A leftover temp directory is harmless.
        defer { try? FileManager.default.removeItem(at: support) }

        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["KINHIN_SUPPORT_DIR": support.path, "KINHIN_TOKEN_STORE": "env"], uniquingKeysWith: { _, new in new })
        let output = Pipe()
        let errors = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors
        try process.runWithClearSignalMask()
        // A few lines at most, so reading one pipe to its end cannot fill the other.
        let stdout = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitForExit()
        let text = { (data: Data) in String(decoding: data, as: UTF8.self) }
        return (process.terminationStatus, text(stdout), text(stderr))
    }
}
