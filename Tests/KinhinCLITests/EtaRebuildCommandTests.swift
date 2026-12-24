import Foundation
import KinhinKit
import XCTest

@testable import KinhinTestSupport
@testable import kinhin

/// `kinhin eta rebuild --yes` against the debug-only ETA demo daemon with no
/// captured finished-job timings: it reports that there is nothing to rebuild.
final class EtaRebuildCommandTests: XCTestCase {
    private struct RunResult {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    private var binary: URL {
        #if os(macOS)
            let products = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        #else
            let products = Bundle.main.bundleURL
        #endif
        return products.appendingPathComponent("kinhin")
    }

    private func run(_ arguments: [String], support: URL) throws -> RunResult {
        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["KINHIN_SUPPORT_DIR": support.path, "KINHIN_TOKEN_STORE": "env"],
            uniquingKeysWith: { _, new in new })
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        try process.runWithClearSignalMask()
        process.waitForExit()
        let stdout = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let stderr = String(decoding: error.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return RunResult(status: process.terminationStatus, stdout: stdout, stderr: stderr)
    }

    private func waitForDaemon(support: URL) throws {
        for _ in 0..<200 {
            if (try? run(["eta", "status", "--json"], support: support))?.status == 0 { return }
            Thread.sleep(forTimeInterval: 0.05)
        }
        XCTFail("the ETA demo daemon did not answer")
    }

    func testRebuildWithNoCapturedTimingsReportsNothingToRebuild() throws {
        try XCTSkipUnless(
            FileManager.default.isExecutableFile(atPath: binary.path), "kinhin is not built beside the tests")
        let support = URL(fileURLWithPath: "/tmp")
            .appendingPathComponent("kinhin-eta-rebuild-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: support) }
        let config = """
            eta:
              enabled: true
              lookback_days: 30
              max_samples: 2000
              min_samples: 20
            # A Linux host refuses a config without one; the demo starts no job.
            docker:
              image: demo
            """
        try config.write(to: support.appendingPathComponent("config.yaml"), atomically: true, encoding: .utf8)

        let daemon = Process()
        daemon.executableURL = binary
        daemon.arguments = ["daemon"]
        daemon.environment = ProcessInfo.processInfo.environment.merging(
            [
                "KINHIN_SUPPORT_DIR": support.path,
                "KINHIN_TOKEN_STORE": "env",
                "KINHIN_ETA_DEMO": "1",
                // Keep the scripted first job far away so the daemon has no captured timings.
                "KINHIN_ETA_DEMO_START_DELAY_MS": "60000",
            ],
            uniquingKeysWith: { _, new in new })
        daemon.standardOutput = FileHandle.nullDevice
        daemon.standardError = FileHandle.nullDevice
        try daemon.runWithClearSignalMask()
        defer {
            if daemon.isRunning { daemon.terminate() }
            daemon.waitUntilExit()
        }
        try waitForDaemon(support: support)

        let expected =
            "nothing to rebuild: no persisted history or forge finished-job durations were found; stored history is unchanged"
        let text = try run(["eta", "rebuild", "--yes"], support: support)
        XCTAssertEqual(text.status, 0, "\(text.stdout)\n\(text.stderr)")
        XCTAssertEqual(text.stdout.trimmingCharacters(in: .whitespacesAndNewlines), expected)

        let json = try run(["eta", "rebuild", "--yes", "--json"], support: support)
        XCTAssertEqual(json.status, 0, "\(json.stdout)\n\(json.stderr)")
        let payload = try JSONDecoder().decode(ETAActionPayload.self, from: Data(json.stdout.utf8))
        XCTAssertEqual(payload.action, "rebuild")
        XCTAssertEqual(payload.result, .nothing)
        XCTAssertEqual(payload.message, expected)
    }
}
