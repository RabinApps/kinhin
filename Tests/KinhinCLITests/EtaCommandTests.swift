import Foundation
import KinhinKit
import XCTest

@testable import KinhinTestSupport
@testable import kinhin

/// The `kinhin eta` command with no daemon running: a subprocess against a
/// private support directory with no daemon socket.
final class EtaCommandTests: XCTestCase {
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

    private func run(_ arguments: [String]) throws -> RunResult {
        try XCTSkipUnless(
            FileManager.default.isExecutableFile(atPath: binary.path), "kinhin is not built beside the tests")
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-eta-cli-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: support) }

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

    // MARK: - status

    func testStatusWithoutDaemonExitsNeedsAttentionAndEmitsJSON() throws {
        let result = try run(["eta", "status", "--json"])

        XCTAssertEqual(result.status, CLIExit.needsAttention.rawValue)
        let payload = try JSONDecoder().decode(ETAStatusPayload.self, from: Data(result.stdout.utf8))
        XCTAssertFalse(payload.enabled)
        XCTAssertFalse(payload.storeBuilt)
        XCTAssertNil(payload.queueClear)
        XCTAssertEqual(payload.error, "no daemon running")
    }

    func testStatusWithoutDaemonPrintsTheHint() throws {
        let result = try run(["eta", "status"])

        XCTAssertEqual(result.status, CLIExit.needsAttention.rawValue)
        XCTAssertTrue(result.stdout.contains("no daemon running"), result.stdout)
    }

    func testQuietStatusWithoutDaemonPrintsNothingAndStillExitsNeedsAttention() throws {
        let result = try run(["eta", "status", "--quiet"])

        XCTAssertEqual(result.status, CLIExit.needsAttention.rawValue)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "")
    }

    func testStatusLineShowsEmptySampleProgress() {
        let payload = ETAStatusPayload(
            enabled: true, storeBuilt: false, queueClear: nil, samples: 0, minSamples: 20, lookbackDays: 30)

        XCTAssertEqual(
            EtaCommand.etaStatusLine(payload),
            "ETA: enabled, store not built, 0 of 20 finished jobs recorded, not enough samples for an estimate")
    }

    func testStatusLineShowsBuildingSampleProgress() {
        let payload = ETAStatusPayload(
            enabled: true, storeBuilt: true, queueClear: nil, samples: 12, minSamples: 20, lookbackDays: 30)

        XCTAssertEqual(
            EtaCommand.etaStatusLine(payload),
            "ETA: enabled, store built, 12 of 20 finished jobs recorded, not enough samples for an estimate")
    }

    func testStatusLineFallsBackWhenSampleFieldsAreAbsent() {
        let payload = ETAStatusPayload(enabled: true, storeBuilt: true, queueClear: nil)

        XCTAssertEqual(
            EtaCommand.etaStatusLine(payload),
            "ETA: enabled, store built, not enough samples for an estimate")
    }

    func testStatusLineRoundsTheEstimateAndShowsConfidence() {
        let payload = ETAStatusPayload(
            enabled: true, storeBuilt: true,
            queueClear: QueueClearPayload(
                samples: 20, typicalDurationSeconds: 74.35, medianDurationSeconds: 71, queueDepth: 5,
                effectiveJobCapacity: 8, estimatedClearSeconds: 46.46875, confidence: .high),
            samples: 20, minSamples: 20, lookbackDays: 30)

        XCTAssertEqual(
            EtaCommand.etaStatusLine(payload),
            "ETA: 20 samples, 74.35 s typical, 71.0 s median — queue: 5 jobs, capacity: 8 jobs, 46.5 s to clear (confidence: high)"
        )
    }

    func testStatusLineOmitsConfidenceWhenTheDaemonDoesNotReportIt() {
        let payload = ETAStatusPayload(
            enabled: true, storeBuilt: true,
            queueClear: QueueClearPayload(
                samples: 20, typicalDurationSeconds: 74, medianDurationSeconds: 71, queueDepth: 5,
                effectiveJobCapacity: 8, estimatedClearSeconds: 46.25, confidence: nil),
            samples: 20, minSamples: 20, lookbackDays: 30)

        XCTAssertEqual(
            EtaCommand.etaStatusLine(payload),
            "ETA: 20 samples, 74.0 s typical, 71.0 s median — queue: 5 jobs, capacity: 8 jobs, 46.25 s to clear")
    }

    func testQueueClearPayloadRoundsTheEstimateAndKeepsConfidence() throws {
        let clear = QueueClearETA(
            samples: 20, typicalDurationSeconds: 74.35, medianDurationSeconds: 71, queueDepth: 5,
            effectiveJobCapacity: 8, estimatedClearSeconds: 46.46875, confidence: .low)

        let payload = EtaCommand.queueClearPayload(clear)

        XCTAssertEqual(payload.estimatedClearSeconds, 46.5)
        XCTAssertEqual(payload.confidence, .low)
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(QueueClearPayload.self, from: data)
        XCTAssertEqual(decoded, payload)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["confidence"] as? String, "low")
    }

    // MARK: - clear and rebuild

    func testClearWithoutConfirmationSaysWhatItWouldDo() throws {
        let result = try run(["eta", "clear", "--json"])

        XCTAssertEqual(result.status, 0)
        let payload = try JSONDecoder().decode(ETAActionPayload.self, from: Data(result.stdout.utf8))
        XCTAssertEqual(payload.action, "clear")
        XCTAssertEqual(payload.result, .would)
        XCTAssertTrue(payload.message.contains("--yes"), payload.message)
    }

    func testRebuildWithoutConfirmationSaysWhatItWouldDo() throws {
        let result = try run(["eta", "rebuild"])

        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.stdout.contains("would rebuild"), result.stdout)
    }

    func testConfirmedClearWithoutDaemonFailsWithRuntimeExit() throws {
        let result = try run(["eta", "clear", "--json", "--yes"])

        XCTAssertEqual(result.status, CLIExit.runtime.rawValue)
        let document = try JSONDecoder().decode(ErrorDocument.self, from: Data(result.stdout.utf8))
        XCTAssertEqual(document.code, CLIExit.runtime.rawValue)
        XCTAssertTrue(document.error.contains("no daemon running"), document.error)
    }

    func testConfirmedRebuildWithoutDaemonFailsWithRuntimeExit() throws {
        let result = try run(["eta", "rebuild", "--json", "--yes"])

        XCTAssertEqual(result.status, CLIExit.runtime.rawValue)
        let document = try JSONDecoder().decode(ErrorDocument.self, from: Data(result.stdout.utf8))
        XCTAssertTrue(document.error.contains("no daemon running"), document.error)
    }

    func testUnknownSubcommandIsAUsageError() throws {
        let result = try run(["eta", "bogus"])

        XCTAssertEqual(result.status, CLIExit.usage.rawValue)
        XCTAssertTrue(result.stderr.contains("unknown subcommand 'bogus'"), result.stderr)
    }
}
