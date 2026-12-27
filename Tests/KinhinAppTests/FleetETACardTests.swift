import AppKit
import SwiftUI
import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// The Fleet tab's "Queue ETA" card: its states and the controller's poll of `etaStatus`.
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

    // MARK: - Info popover

    func testInfoPopoverShowsTheExplanation() async throws {
        _ = NSApplication.shared
        var open = true
        let binding = Binding(get: { open }, set: { open = $0 })
        let host = NSHostingView(rootView: FleetETAHelp(isPresented: binding))
        host.sizingOptions = []
        let window = OffscreenTestWindow(
            contentRect: NSRect(x: 0, y: 0, width: 80, height: 80), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.contentView = host
        window.alphaValue = 0
        let existing = Set(NSApplication.shared.windows.map { ObjectIdentifier($0) })
        window.orderFrontRegardless()
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        defer {
            let extras = NSApplication.shared.windows.filter {
                $0 !== window && !existing.contains(ObjectIdentifier($0))
            }
            for extra in extras { extra.orderOut(nil) }
            window.orderOut(nil)
        }
        window.layoutIfNeeded()
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(500))

        var popoverWindow: NSWindow?
        let deadline = ContinuousClock.now + .seconds(3)
        while popoverWindow == nil, ContinuousClock.now < deadline {
            popoverWindow = NSApplication.shared.windows.first {
                $0 !== window && !existing.contains(ObjectIdentifier($0)) && $0.contentView != nil
            }
            if popoverWindow == nil { try? await Task.sleep(for: .milliseconds(20)) }
        }
        let popover = try XCTUnwrap(popoverWindow, "the info popover did not open")
        let content = try XCTUnwrap(popover.contentView)
        content.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(content.fittingSize.width, 300, "the popover is wide enough for its copy")
        XCTAssertGreaterThan(content.fittingSize.height, 200, "the popover is tall enough for every paragraph")

        let rep = try XCTUnwrap(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: rep)
        let background = rep.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB)
        var textPixels = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 4) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 4) {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), let background else { continue }
                let brightnessDelta = abs(color.brightnessComponent - background.brightnessComponent)
                let alphaDelta = abs(color.alphaComponent - background.alphaComponent)
                if brightnessDelta > 0.25 || alphaDelta > 0.5 { textPixels += 1 }
            }
        }
        XCTAssertGreaterThan(textPixels, 100, "the popover draws its explanation text")
    }

    func testInfoPopoverContentFitsAtItsFixedWidth() {
        let size = NSHostingView(rootView: FleetETAHelpPopover()).fittingSize
        XCTAssertGreaterThan(size.width, 300)
        XCTAssertGreaterThan(size.height, 200, "every paragraph has room in the popover")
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
