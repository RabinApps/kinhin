import Foundation
import KinhinKit
import XCTest

@testable import KinhinTestSupport
@testable import kinhin

/// `scripts/eta-replay.sh` against the built `kinhin` binary: the debug-only ETA
/// demo daemon records finished jobs and the script captures the empty, building
/// and final `kinhin eta status --json` payloads.
final class EtaReplayScriptTests: XCTestCase {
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

    private var script: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("scripts/eta-replay.sh")
    }

    private func run(_ arguments: [String]) throws -> RunResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path] + arguments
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

    private func payload(_ name: String, in folder: URL) throws -> ETAStatusPayload {
        let data = try Data(contentsOf: folder.appendingPathComponent("\(name).json"))
        return try JSONDecoder().decode(ETAStatusPayload.self, from: data)
    }

    private func text(_ name: String, in folder: URL) throws -> String {
        try String(contentsOf: folder.appendingPathComponent("\(name).txt"), encoding: .utf8)
    }

    func testReplayCapturesEmptyBuildingAndFinalPayloads() throws {
        try XCTSkipUnless(
            FileManager.default.isExecutableFile(atPath: binary.path), "kinhin is not built beside the tests")
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: script.path), "scripts/eta-replay.sh is missing")
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-eta-replay-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: out) }

        let result = try run(["--bin", binary.path, "--out", out.path, "--tmpdir", "/tmp"])

        XCTAssertEqual(result.status, 0, "\(result.stdout)\n\(result.stderr)")
        XCTAssertTrue(result.stdout.contains("eta replay done"), result.stdout)

        let empty = try payload("00-empty", in: out)
        XCTAssertTrue(empty.enabled)
        XCTAssertFalse(empty.storeBuilt)
        XCTAssertNil(empty.queueClear)
        XCTAssertEqual(empty.samples, 0)
        XCTAssertEqual(empty.minSamples, 20)
        XCTAssertEqual(empty.lookbackDays, 30)
        let emptyText = try text("00-empty", in: out)
        XCTAssertTrue(emptyText.contains("0 of 20 finished jobs recorded"), emptyText)

        let building = try payload("01-building", in: out)
        XCTAssertTrue(building.enabled)
        XCTAssertTrue(building.storeBuilt)
        XCTAssertNil(building.queueClear)
        let buildingSamples = try XCTUnwrap(building.samples)
        XCTAssertGreaterThan(buildingSamples, 0)
        XCTAssertLessThan(buildingSamples, 20)
        XCTAssertEqual(building.minSamples, 20)
        XCTAssertEqual(building.lookbackDays, 30)
        let buildingText = try text("01-building", in: out)
        XCTAssertTrue(buildingText.contains("not enough samples"), buildingText)
        XCTAssertNotNil(
            buildingText.range(of: #"\b[1-9][0-9]* of 20 finished jobs recorded"#, options: .regularExpression),
            buildingText)

        let final = try payload("02-final", in: out)
        XCTAssertTrue(final.enabled)
        XCTAssertTrue(final.storeBuilt)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(final.samples), 20)
        XCTAssertEqual(final.minSamples, 20)
        XCTAssertEqual(final.lookbackDays, 30)
        let clear = try XCTUnwrap(final.queueClear)
        XCTAssertGreaterThanOrEqual(clear.samples, 20)
        XCTAssertGreaterThan(clear.queueDepth, 0)
        XCTAssertGreaterThan(clear.effectiveJobCapacity, 0)
        XCTAssertNotNil(clear.typicalDurationSeconds)
        XCTAssertNotNil(clear.medianDurationSeconds)
        XCTAssertNotNil(clear.estimatedClearSeconds)
        XCTAssertNotNil(clear.confidence, "the replay reports a confidence level for the estimate")
        let finalText = try text("02-final", in: out)
        XCTAssertTrue(finalText.contains("to clear (confidence: "), finalText)
    }
}
