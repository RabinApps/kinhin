import AppKit
import SwiftUI
import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// The redesigned Diagnostics panes, Settings page and their sheets: each state renders to a non-empty layout, and the
/// copy and tones the design fixes stay put.
@MainActor
final class DiagnosticsSettingsViewsTests: MainWindowTestCase {
    private func fittingSize<V: View>(_ view: V, width: CGFloat = 640) -> CGSize {
        let host = NSHostingView(rootView: view.frame(width: width))
        return host.fittingSize
    }

    private func event(_ id: String, _ outcome: HealingEvent.Outcome) -> HealingEvent {
        HealingEvent(
            id: id, signal: HealingSignal(kind: .diskPressure, detail: "disk full"),
            remediation: Remediation(.pruneImages), source: .advisor, outcome: outcome, detail: "detail of \(id)",
            explanation: "because")
    }

    // MARK: - Health and Healing

    func testHealthPaneRendersRowsAndTheReCheckButton() {
        let model = DiagnosticsModel.previewModel()
        XCTAssertFalse(model.isChecking)
        XCTAssertGreaterThan(fittingSize(DiagnosticsView(model: model)).height, 100)
    }

    func testEveryHealingOutcomeHasItsTone() {
        let tones: [HealingEvent.Outcome: Chip.Tone] = [
            .pending: .warn, .surfaced: .error, .running: .accent, .succeeded: .ok, .resolved: .ok, .failed: .error,
            .dismissed: .neutral, .expired: .neutral,
        ]
        for (outcome, tone) in tones {
            let item = HealingPresentation.Item(event("e", outcome))
            XCTAssertEqual(item.chipTone, tone, "\(outcome)")
        }
    }

    func testHealingCardRendersEveryGroupTheOffStateAndTheQuietState() {
        let busy = HealingPresentation(
            HealingSnapshot(
                enabled: true, automatic: true, advisor: "Claude Haiku",
                events: [event("a", .pending), event("b", .surfaced), event("c", .running), event("d", .succeeded)]))
        let off = HealingPresentation(HealingSnapshot(enabled: false, automatic: false, advisor: nil, events: []))
        let quiet = HealingPresentation(HealingSnapshot(enabled: true, automatic: true, advisor: nil, events: []))
        for healing in [busy, off, quiet] {
            let view = HealingSectionView(healing: healing, busyIDs: ["a"], approve: { _ in }, dismiss: { _ in })
            XCTAssertGreaterThan(fittingSize(view).height, 40)
        }
        XCTAssertTrue(quiet.isQuiet)
        XCTAssertGreaterThan(
            fittingSize(HealingSectionView(healing: busy, busyIDs: [], approve: { _ in }, dismiss: { _ in })).height,
            fittingSize(HealingSectionView(healing: quiet, busyIDs: [], approve: { _ in }, dismiss: { _ in })).height,
            "the groups add rows")
    }

    // MARK: - Panes and sheets

    func testLogsToolsContainersAndBenchmarksPanesRender() {
        let logs = models.ensureLogsModel()
        XCTAssertGreaterThan(fittingSize(LogsPane(model: logs, openFolder: {})).height, 50)
        XCTAssertGreaterThan(fittingSize(ToolsPane(testWorkflow: {}, makeVideo: {})).height, 100)
        if let containers = models.containersModel {
            XCTAssertGreaterThan(fittingSize(ContainersView(model: containers)).height, 50)
        }
        if let benchmarks = models.benchmarksModel {
            XCTAssertGreaterThan(fittingSize(BenchmarksView(model: benchmarks)).height, 50)
        }
    }

    func testSheetsRender() {
        XCTAssertGreaterThan(fittingSize(SponsorSheet(close: {}), width: 380).height, 100)
        XCTAssertGreaterThan(
            fittingSize(WorkflowTestView(model: WorkflowTestModel(), onClose: {}), width: 620).height, 100)
        XCTAssertGreaterThan(fittingSize(VideosView(model: VideosModel(), onClose: {}), width: 640).height, 100)
    }

    // MARK: - Settings

    func testLaunchModesReadAsTheDesignNamesThem() {
        XCTAssertEqual(LaunchMode.mainWindowAndMenuBar.label, "Window + menu bar")
        XCTAssertEqual(LaunchMode.mainWindowOnly.label, "Window only")
        XCTAssertEqual(LaunchMode.menuBarOnly.label, "Menu bar only")
    }

    func testSettingsPageRendersWithTheDaemonAndResetStates() {
        let view = AppSectionView(
            model: models.appModel, telemetry: models.telemetryModel, alerts: models.alertsModel,
            relay: models.relayModel, openSupport: {})
        XCTAssertGreaterThan(fittingSize(view, width: 720).height, 200)
    }

    func testAlertWebhookSheetRendersAddAndEdit() {
        models.alertsModel.beginAdd()
        XCTAssertNotNil(models.alertsModel.draft)
        XCTAssertGreaterThan(fittingSize(AlertWebhookSheet(model: models.alertsModel), width: 480).height, 100)
        models.alertsModel.cancelDraft()
    }

    /// Every event name fits on one line: a wrapped name makes its checkbox taller than "All event types" above it.
    func testAlertWebhookSheetKeepsEachEventTypeOnOneLine() async throws {
        models.alertsModel.beginAdd()
        models.alertsModel.draft?.allEvents = false
        let frames = try await accessibilityFrames(
            in: AlertWebhookSheet(model: models.alertsModel), size: NSSize(width: 480, height: 700))
        let line = try XCTUnwrap(frames["alerts-sheet-all-events"]).height
        for kind in AlertsModel.selectableKinds {
            let frame = try XCTUnwrap(frames["alerts-sheet-event-\(kind.rawValue)"], kind.rawValue)
            XCTAssertEqual(frame.height, line, accuracy: 2, "\(kind.rawValue) wraps")
        }
    }

    /// The frames of a view's identified elements, hosted offscreen. SwiftUI builds its accessibility tree only while
    /// an assistive client asks for it, which `AXEnhancedUserInterface` stands in for.
    private func accessibilityFrames(in view: some View, size: NSSize) async throws -> [String: NSRect] {
        // By selector: the attribute has no replacement in the NSAccessibility protocol, and the call is deprecated.
        func setEnhanced(_ on: Bool) {
            _ = NSApplication.shared.perform(
                NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: NSNumber(value: on),
                with: "AXEnhancedUserInterface")
        }
        setEnhanced(true)
        defer { setEnhanced(false) }
        let host = NSHostingView(rootView: view)
        let hostWindow = NSWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        hostWindow.contentView = host
        hostWindow.layoutIfNeeded()
        let deadline = Date().addingTimeInterval(10)
        while (host.accessibilityChildren() ?? []).isEmpty, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        var frames: [String: NSRect] = [:]
        // A lazy grid or a scroll view nests its elements one level deeper, so the whole tree is walked.
        var pending = host.accessibilityChildren() ?? []
        while let next = pending.popLast() {
            pending += (next as AnyObject).accessibilityChildren?() ?? []
            guard let element = next as? any NSAccessibilityElementProtocol,
                let identifier = element.accessibilityIdentifier?(), !identifier.isEmpty
            else { continue }
            frames[identifier] = element.accessibilityFrame()
        }
        return frames
    }
}
