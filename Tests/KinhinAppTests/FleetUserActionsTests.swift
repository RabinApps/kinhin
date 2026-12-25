import AppKit
import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// The alerting wrappers shared by the menu and the Fleet tab: failures are
/// shown (never silent), a declined confirmation does nothing.
@MainActor
final class FleetUserActionsTests: XCTestCase {
    private var fleet: FleetController!
    private var fake: FakeFleetServing!
    private var alertTitles: [String] = []
    private var alerts: [NSAlert] = []
    /// Runs while an alert is "open", as the modal run loop would deliver other events.
    private var whileOpen: () -> Void = {}
    private var answer: NSApplication.ModalResponse = .alertFirstButtonReturn

    override func setUp() async throws {
        try await super.setUp()
        fake = FakeFleetServing()
        fleet = FleetController()
        fleet.service = fake
        fleet.environment.daemonProbe = { false }  // never touch a real daemon socket
        alertTitles = []
        alerts = []
        whileOpen = {}
        answer = .alertFirstButtonReturn
        AlertKit.runModal = { [unowned self] alert in
            alertTitles.append(alert.messageText)
            alerts.append(alert)
            whileOpen()
            return answer
        }
    }

    override func tearDown() async throws {
        AlertKit.runModal = { $0.runModal() }
        whileOpen = {}
        alerts = []
        fleet = nil
        fake = nil
        try await super.tearDown()
    }

    private func waitUntil(_ message: String, _ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            if ContinuousClock.now > deadline { return XCTFail("timed out: \(message)") }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    func testStartFailureIsAlertedAndClearsPending() async {
        fake.commandError = RPCError.timeout
        fleet.userStart(openSetup: {})
        XCTAssertEqual(fleet.pendingFleetAction, .start, "pending is set before the task runs")
        await waitUntil("alert") { !alertTitles.isEmpty }
        XCTAssertEqual(alertTitles, ["Couldn't start the fleet"])
        await waitUntil("pending clears") { fleet.pendingFleetAction == nil }
    }

    func testStopFailureIsAlerted() async {
        fake.commandError = RPCError.timeout
        fleet.userStop()
        await waitUntil("alert") { alertTitles.count == 2 }
        XCTAssertEqual(alertTitles, ["Stop the fleet?", "Couldn't stop the fleet"])
    }

    func testPauseAndResumeFailuresNameTheAttempt() async {
        fake.commandError = RPCError.timeout
        fleet.userSetPaused(true)
        await waitUntil("pause alert") { alertTitles.count == 2 }
        fleet.userSetPaused(false)
        await waitUntil("resume alert") { alertTitles.count == 3 }
        XCTAssertEqual(alertTitles, ["Pause the fleet?", "Couldn't pause the fleet", "Couldn't resume the fleet"])
    }

    // MARK: - Confirming Stop and Pause

    /// Lets any task an action wrongly started reach the fake.
    private func settle() async { try? await Task.sleep(for: .milliseconds(50)) }

    func testAcceptedStopIsSentAndItsConfirmationIsDestructive() async throws {
        fleet.userStop()
        XCTAssertEqual(fleet.pendingFleetAction, .stop)
        await waitUntil("stop") { fake.calls.contains("stop") }
        await waitUntil("pending clears") { fleet.pendingFleetAction == nil }
        XCTAssertEqual(alertTitles, ["Stop the fleet?"])
        let alert = try XCTUnwrap(alerts.first)
        XCTAssertEqual(
            alert.informativeText,
            "This removes every runner and cancels any job running on one. To let running jobs finish, pause the fleet instead."
        )
        XCTAssertEqual(alert.buttons.map(\.title), ["Stop Fleet", "Cancel"])
        XCTAssertEqual(alert.buttons.first?.hasDestructiveAction, true)
    }

    func testAcceptedPauseIsSentAndItsConfirmationIsNotDestructive() async throws {
        fleet.userSetPaused(true)
        await waitUntil("pause") { fake.calls.contains("setPaused(true)") }
        XCTAssertEqual(alertTitles, ["Pause the fleet?"])
        let alert = try XCTUnwrap(alerts.first)
        XCTAssertEqual(alert.informativeText, "Running jobs finish, but no new ones start until you resume.")
        XCTAssertEqual(alert.buttons.map(\.title), ["Pause Fleet", "Cancel"])
        XCTAssertEqual(alert.buttons.first?.hasDestructiveAction, false)
    }

    func testDeclinedStopAndPauseSendNothingAndLeaveNothingPending() async {
        answer = .alertSecondButtonReturn
        fleet.userStop()
        XCTAssertNil(fleet.pendingFleetAction)
        fleet.userSetPaused(true)
        XCTAssertNil(fleet.pendingFleetAction)
        await settle()
        XCTAssertEqual(alertTitles, ["Stop the fleet?", "Pause the fleet?"], "no failure alert after Cancel")
        XCTAssertEqual(fake.calls, [])
    }

    func testResumeDoesNotAsk() async {
        fleet.userSetPaused(false)
        await waitUntil("resume") { fake.calls.contains("setPaused(false)") }
        XCTAssertEqual(alertTitles, [])
    }

    func testStopAndPauseDoNotAskWhileACommandRuns() async {
        fleet.pendingFleetAction = .start
        fleet.userStop()
        fleet.userSetPaused(true)
        await settle()
        XCTAssertEqual(alertTitles, [])
        XCTAssertEqual(fake.calls, [])
        XCTAssertEqual(fleet.pendingFleetAction, .start)
    }

    func testACommandThatStartsWhileTheAlertIsOpenIsNotOverlapped() async {
        whileOpen = { [unowned self] in fleet.pendingFleetAction = .start }
        fleet.userStop()
        XCTAssertEqual(alertTitles, ["Stop the fleet?", "Couldn't stop the fleet"], "a yes is never dropped silently")
        fleet.pendingFleetAction = nil
        fleet.userSetPaused(true)
        await settle()
        XCTAssertEqual(alertTitles.suffix(2), ["Pause the fleet?", "Couldn't pause the fleet"])
        XCTAssertEqual(fake.calls, [])
        XCTAssertEqual(fleet.pendingFleetAction, .start, "the running command keeps its pending state")
    }

    func testASecondConfirmationNeverStacksOnAnOpenOne() async {
        answer = .alertSecondButtonReturn
        whileOpen = { [unowned self] in
            fleet.userStop()
            fleet.userSetPaused(true)
            fleet.userDeleteVM(id: "kinhin-vm-9")
        }
        fleet.userStop()
        fleet.userSetPaused(true)
        fleet.userDeleteVM(id: "kinhin-vm-9")
        await settle()
        XCTAssertEqual(
            alertTitles, ["Stop the fleet?", "Pause the fleet?", "Delete kinhin-vm-9?"],
            "each asks once, and asking works again after an alert closes")
        XCTAssertEqual(fake.calls, [])
    }

    func testIntentsDoNotAsk() async throws {
        let bridge = AppFleetIntentBridge(controller: fleet)
        try await bridge.setPaused(true)
        try await bridge.stopFleet()
        XCTAssertTrue(fake.calls.contains("setPaused(true)") && fake.calls.contains("stop"))
        XCTAssertEqual(alertTitles, [])
    }

    // MARK: - Deleting a VM

    func testDeleteFailureIsAlertedWithTheVMName() async {
        fake.commandError = RPCError.timeout
        fleet.userDeleteVM(id: "kinhin-vm-9")
        await waitUntil("failure alert") { alertTitles.contains("Couldn't delete kinhin-vm-9") }
        XCTAssertEqual(alertTitles.first, "Delete kinhin-vm-9?", "the confirmation comes first")
    }

    func testDeclinedDeleteConfirmationDeletesNothingAndStaysQuiet() async {
        answer = .alertSecondButtonReturn
        fleet.userDeleteVM(id: "kinhin-vm-9")
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(alertTitles, ["Delete kinhin-vm-9?"])
        XCTAssertFalse(fake.calls.contains("deleteVM(kinhin-vm-9)"))
    }

    // MARK: - No backend

    func testStartWithoutABackendOpensSetupWithoutAnAlert() {
        fleet.service = nil
        var openedSetup = 0
        fleet.userStart(openSetup: { openedSetup += 1 })
        XCTAssertEqual(openedSetup, 1)
        XCTAssertNil(fleet.pendingFleetAction)
        XCTAssertTrue(alertTitles.isEmpty)
    }

    func testStopWithoutABackendAlertsNotSetUp() async {
        fleet.service = nil
        fleet.userStop()
        await waitUntil("alert") { !alertTitles.isEmpty }
        XCTAssertEqual(alertTitles, ["Couldn't stop the fleet"], "nothing to stop, so nothing to confirm")
    }

    func testPauseWithoutABackendAlertsNotSetUp() async {
        fleet.service = nil
        fleet.userSetPaused(true)
        await waitUntil("alert") { !alertTitles.isEmpty }
        XCTAssertEqual(alertTitles, ["Couldn't pause the fleet"], "nothing to pause, so nothing to confirm")
    }
}
