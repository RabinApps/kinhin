import Foundation
import XCTest

@testable import KinhinKit

/// `ETAConfidence`: the spread, recency and runtime-mix signals that set the
/// confidence level of a queue-clear estimate.
final class ETAConfidenceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Spread

    func testTightDurationsAreHighSpread() {
        XCTAssertEqual(ETAConfidence.spread([58, 60, 62, 64]), .high)
    }

    func testModerateSpreadIsMedium() {
        // Sorted: 50, 60, 70, 90; median 65; quartiles 55 and 80; ratio 25/65 ≈ 0.38.
        XCTAssertEqual(ETAConfidence.spread([50, 60, 70, 90]), .medium)
    }

    func testWideSpreadIsLow() {
        // Sorted: 10, 20, 100, 200; median 60; quartiles 15 and 150; ratio 2.25.
        XCTAssertEqual(ETAConfidence.spread([10, 20, 100, 200]), .low)
    }

    func testFewerThanTwoSamplesHaveLowSpread() {
        XCTAssertEqual(ETAConfidence.spread([]), .low)
        XCTAssertEqual(ETAConfidence.spread([60]), .low)
    }

    func testNonPositiveMedianHasLowSpread() {
        XCTAssertEqual(ETAConfidence.spread([0, 0, 0, 0]), .low)
    }

    // MARK: - Recency

    func testFreshSampleIsHighRecency() {
        let latest = now.addingTimeInterval(-2 * 86400)
        XCTAssertEqual(ETAConfidence.recency(latestSampleAt: latest, lookbackDays: 30, now: now), .high)
    }

    func testSampleOlderThanAQuarterOfTheWindowIsMediumRecency() {
        let latest = now.addingTimeInterval(-10 * 86400)
        XCTAssertEqual(ETAConfidence.recency(latestSampleAt: latest, lookbackDays: 30, now: now), .medium)
    }

    func testSampleOlderThanHalfTheWindowIsLowRecency() {
        let latest = now.addingTimeInterval(-20 * 86400)
        XCTAssertEqual(ETAConfidence.recency(latestSampleAt: latest, lookbackDays: 30, now: now), .low)
    }

    func testNoSampleIsLowRecency() {
        XCTAssertEqual(ETAConfidence.recency(latestSampleAt: nil, lookbackDays: 30, now: now), .low)
    }

    // MARK: - Runtime mix

    func testCleanRuntimeMixIsHigh() {
        XCTAssertEqual(
            ETAConfidence.runtimeMix(unknownSamples: 0, totalSamples: 20, fallbackRuntimes: []), .high)
    }

    func testAnyUnknownRuntimeSampleIsMedium() {
        XCTAssertEqual(
            ETAConfidence.runtimeMix(unknownSamples: 1, totalSamples: 20, fallbackRuntimes: []), .medium)
    }

    func testMoreThanAQuarterUnknownRuntimeSamplesIsLow() {
        XCTAssertEqual(
            ETAConfidence.runtimeMix(unknownSamples: 6, totalSamples: 20, fallbackRuntimes: []), .low)
    }

    func testFallbackRuntimeIsMedium() {
        XCTAssertEqual(
            ETAConfidence.runtimeMix(unknownSamples: 0, totalSamples: 20, fallbackRuntimes: ["appleContainer"]),
            .medium)
    }

    func testNoSamplesIsLowRuntimeMix() {
        XCTAssertEqual(ETAConfidence.runtimeMix(unknownSamples: 0, totalSamples: 0, fallbackRuntimes: []), .low)
    }

    // MARK: - Combined

    func testComputeIsHighOnlyWhenAllThreeSignalsAreHigh() {
        let latest = now.addingTimeInterval(-3600)
        let confidence = ETAConfidence.compute(
            durations: [58, 60, 62, 64],
            latestSampleAt: latest,
            lookbackDays: 30,
            unknownRuntimeSamples: 0,
            fallbackRuntimes: [],
            now: now)
        XCTAssertEqual(confidence, .high)
    }

    func testComputeTakesTheWeakestSignal() {
        let latest = now.addingTimeInterval(-3600)
        let confidence = ETAConfidence.compute(
            durations: [58, 60, 62, 64],
            latestSampleAt: latest,
            lookbackDays: 30,
            unknownRuntimeSamples: 0,
            fallbackRuntimes: ["tart"],
            now: now)
        XCTAssertEqual(confidence, .medium)

        let wideAndOld = ETAConfidence.compute(
            durations: [10, 20, 100, 200],
            latestSampleAt: now.addingTimeInterval(-20 * 86400),
            lookbackDays: 30,
            unknownRuntimeSamples: 0,
            fallbackRuntimes: [],
            now: now)
        XCTAssertEqual(wideAndOld, .low)
    }
}
