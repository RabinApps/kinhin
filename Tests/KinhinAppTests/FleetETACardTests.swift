import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// The Fleet tab's "Queue-clear ETA" card: its states and the controller's poll of `etaStatus`.
@MainActor
final class FleetETACardTests: XCTestCase {
    private func ready(
        samples: Int = 24, minSamples: Int? = 20, lookbackDays: Int? = 30, queueDepth: Int = 3,
        capacity: Int = 8, estimate: Double? = 3 * 78 / 8, confidence: ETAConfidence? = .high
    ) -> ETAStatus {
        ETAStatus(
            enabled: true, storeBuilt: true,
            queueClear: QueueClearETA(
                samples: samples, typicalDurationSeconds: 78, medianDurationSeconds: 72, queueDepth: queueDepth,
                effectiveJobCapacity: capacity, estimatedClearSeconds: estimate, confidence: confidence),
            samples: samples, minSamples: minSamples, lookbackDays: lookbackDays)
    }

    func testNoCardWithoutAnEtaStatus() {
        XCTAssertNil(FleetETACardInfo(status: nil))
    }

    func testOffStateSaysHowToTurnItOn() throws {
        let info = try XCTUnwrap(
            FleetETACardInfo(
                status: ETAStatus(enabled: false, storeBuilt: false, queueClear: nil, samples: 0, minSamples: 20)))
        XCTAssertEqual(info.state, .off)
        XCTAssertEqual(info.subtitle, "Off")
        XCTAssertEqual(info.body, "Set eta.enabled: true in config.yaml to record finished-job timings.")
        XCTAssertNil(info.headline)
        XCTAssertNil(info.hint)
    }

    func testEmptyStateSaysNoJobsRecordedYet() throws {
        let info = try XCTUnwrap(
            FleetETACardInfo(
                status: ETAStatus(
                    enabled: true, storeBuilt: false, queueClear: nil, samples: 0, minSamples: 20, lookbackDays: 30)))
        XCTAssertEqual(info.state, .empty)
        XCTAssertEqual(info.subtitle, "Store empty")
        XCTAssertEqual(info.body, "No finished jobs recorded yet. Timings appear as jobs finish.")
        XCTAssertNil(info.headline)
        XCTAssertNil(info.hint)
    }

    func testBuildingStateShowsProgressTowardMinSamples() throws {
        let info = try XCTUnwrap(
            FleetETACardInfo(
                status: ETAStatus(
                    enabled: true, storeBuilt: true, queueClear: nil, samples: 12, minSamples: 20, lookbackDays: 30)))
        XCTAssertEqual(info.state, .building)
        XCTAssertEqual(info.subtitle, "Building samples")
        XCTAssertEqual(info.headline, "12 of 20 finished jobs recorded")
        XCTAssertEqual(info.hint, "The estimate appears once 20 finished jobs are recorded.")
        XCTAssertNil(info.body)
    }

    func testBuildingStateFallsBackWhenTheDaemonDoesNotReportTheMinimum() throws {
        let info = try XCTUnwrap(
            FleetETACardInfo(
                status: ETAStatus(enabled: true, storeBuilt: true, queueClear: nil, samples: 12)))
        XCTAssertEqual(info.state, .building)
        XCTAssertEqual(info.headline, "12 finished jobs recorded")
        XCTAssertEqual(info.hint, "The estimate appears once enough finished jobs are recorded.")
    }

    func testReadyStateShowsTheEstimateAndDurationSummary() throws {
        let info = try XCTUnwrap(FleetETACardInfo(status: ready()))
        XCTAssertEqual(info.state, .ready)
        XCTAssertEqual(info.subtitle, "From 24 finished jobs · last 30 days")
        XCTAssertEqual(info.headline, "≈ 29s to clear 3 queued jobs")
        XCTAssertEqual(info.hint, "Mean 1m 18s · median 1m 12s · 8 job slots")
        XCTAssertEqual(info.confidence, "High confidence")
        XCTAssertNil(info.body)
    }

    func testConfidenceIndicatorReflectsTheEstimateLevel() throws {
        XCTAssertEqual(try XCTUnwrap(FleetETACardInfo(status: ready(confidence: .low))).confidence, "Low confidence")
        XCTAssertEqual(
            try XCTUnwrap(FleetETACardInfo(status: ready(confidence: .medium))).confidence, "Medium confidence")
        XCTAssertNil(
            try XCTUnwrap(FleetETACardInfo(status: ready(confidence: nil))).confidence,
            "an older daemon without a confidence field shows no indicator")
    }

    func testOtherStatesHaveNoConfidenceIndicator() throws {
        let off = try XCTUnwrap(
            FleetETACardInfo(status: ETAStatus(enabled: false, storeBuilt: false, queueClear: nil)))
        let building = try XCTUnwrap(
            FleetETACardInfo(status: ETAStatus(enabled: true, storeBuilt: true, queueClear: nil, samples: 12)))
        XCTAssertNil(off.confidence)
        XCTAssertNil(building.confidence)
    }

    func testReadyStateOmitsTheLookbackWindowWhenUnknown() throws {
        let info = try XCTUnwrap(FleetETACardInfo(status: ready(lookbackDays: nil)))
        XCTAssertEqual(info.subtitle, "From 24 finished jobs")
    }

    func testReadyStateWithAnEmptyQueueSaysThereIsNothingToClear() throws {
        let info = try XCTUnwrap(FleetETACardInfo(status: ready(queueDepth: 0, estimate: nil)))
        XCTAssertEqual(info.state, .ready)
        XCTAssertEqual(info.headline, "Queue is empty — nothing to clear")
        XCTAssertEqual(info.hint, "Mean 1m 18s · median 1m 12s · 8 job slots")
    }

    func testControllerPollsEtaStatusWhileRunningAndClearsItWhenUnavailable() async {
        let controller = FleetController()
        let fake = FakeFleetServing()
        var status = FleetStatus()
        status.running = true
        fake.status = status
        let eta = ready()
        fake.etaStatusResult = eta
        controller.service = fake

        await controller.refresh()
        XCTAssertEqual(controller.etaStatus, eta)
        XCTAssertEqual(FleetETACardInfo(status: controller.etaStatus)?.state, .ready)

        fake.etaStatusResult = nil
        await controller.refresh()
        XCTAssertNil(controller.etaStatus, "a backend without an ETA store hides the card")
    }

    func testControllerSkipsEtaStatusWhenTheFleetIsStopped() async {
        let controller = FleetController()
        let fake = FakeFleetServing()
        fake.status = FleetStatus()
        fake.etaStatusResult = ready()
        controller.service = fake

        await controller.refresh()
        XCTAssertNil(controller.etaStatus)
    }
}
