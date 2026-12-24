import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

/// The App section's "Reset kinhin…" flow: the three gates (scope pick, plan
/// confirm, typed word), the preferences wipe for config-scoped resets, and
/// what the delegate is told once it's done.
@MainActor
final class AppResetTests: MainWindowTestCase {
    private var model: AppSectionModel { models.appModel }

    private func showAppSection() {
        tabs.select(.settings)
        _ = model
    }

    private func seedPrefs() {
        model.setLaunchMode(.menuBarOnly)
        model.setAutoStartFleet(true)
    }

    private func stubGates(scope: ResetScope?, planConfirmed: Bool, wordConfirmed: Bool) {
        model.chooseResetScope = { scope }
        model.confirmSandboxForAll = { true }
        model.confirmResetPlan = { _ in planConfirmed }
        model.confirmResetWord = { wordConfirmed }
    }

    func testCancellingTheScopePickerRunsNothing() async {
        showAppSection()
        seedPrefs()
        stubGates(scope: nil, planConfirmed: false, wordConfirmed: false)
        var planned: [ResetScope] = []
        model.resetPlanner = { scope in
            planned.append(scope)
            return try await ResetEverything.plan(
                scope: scope, configURL: self.scratchConfig, supportRoot: self.supportRoot(), host: .macOS())
        }

        model.resetClicked()
        await waitUntil("the flow settles") { !self.model.resetBusy }
        XCTAssertTrue(planned.isEmpty, "a cancelled scope pick must not even build a plan")
        XCTAssertTrue(model.resetLine.text.isEmpty)
        XCTAssertEqual(AppPreferences.launchMode(in: suite), .menuBarOnly, "nothing was cleared")
        XCTAssertTrue(delegate.resetFinishedScopes.isEmpty)
    }

    func testDecliningThePlanRunsNothing() async {
        showAppSection()
        stubGates(scope: .config, planConfirmed: false, wordConfirmed: false)
        var ranPlans: [ResetPlan] = []
        model.resetRunner = { plan in
            ranPlans.append(plan)
            return ResetReport()
        }

        model.resetClicked()
        await waitUntil("the flow settles") { !self.model.resetBusy }
        XCTAssertTrue(ranPlans.isEmpty, "declining the plan must not wipe anything")
        XCTAssertTrue(delegate.resetFinishedScopes.isEmpty)
    }

    func testDecliningTheTypedWordRunsNothing() async {
        showAppSection()
        stubGates(scope: .config, planConfirmed: true, wordConfirmed: false)
        var ranPlans: [ResetPlan] = []
        model.resetRunner = { plan in
            ranPlans.append(plan)
            return ResetReport()
        }

        model.resetClicked()
        await waitUntil("the flow settles") { !self.model.resetBusy }
        XCTAssertTrue(ranPlans.isEmpty, "the typed word is the last gate: no word, no wipe")
        XCTAssertTrue(delegate.resetFinishedScopes.isEmpty)
    }

    func testConfirmedConfigResetClearsPrefsAndTellsTheDelegate() async throws {
        showAppSection()
        seedPrefs()
        let plan = ResetPlan(scope: .config, supportRoot: supportRoot())
        stubGates(scope: .config, planConfirmed: true, wordConfirmed: true)
        model.resetPlanner = { _ in plan }
        var ranPlans: [ResetPlan] = []
        model.resetRunner = { ran in
            ranPlans.append(ran)
            return ResetReport(completed: ["removed config, logs and state"])
        }
        model.fleetController = fleet

        model.resetClicked()
        await waitUntil("the reset finishes") { !self.model.resetBusy && !self.model.resetLine.text.isEmpty }
        XCTAssertEqual(ranPlans, [plan])
        XCTAssertEqual(delegate.resetFinishedScopes, [.config])
        XCTAssertEqual(AppPreferences.launchMode(in: suite), AppPreferences.defaultMode, "prefs were cleared")
        XCTAssertFalse(AppPreferences.autoStartFleet(in: suite))
        XCTAssertEqual(model.launchMode, AppPreferences.defaultMode, "the card re-reads the cleared prefs")
        XCTAssertFalse(model.autoStartFleet)
        XCTAssertEqual(model.resetLine.style, .ok, model.resetLine.text)
    }

    func testDaemonResetKeepsThePrefs() async {
        showAppSection()
        seedPrefs()
        stubGates(scope: .daemon, planConfirmed: true, wordConfirmed: true)
        let plan = ResetPlan(scope: .daemon, supportRoot: supportRoot())
        model.resetPlanner = { _ in plan }
        model.resetRunner = { _ in ResetReport(completed: ["removed the daemon LaunchAgent"]) }

        model.resetClicked()
        await waitUntil("the reset finishes") { !self.model.resetBusy }
        XCTAssertEqual(delegate.resetFinishedScopes, [.daemon])
        XCTAssertEqual(
            AppPreferences.launchMode(in: suite), .menuBarOnly,
            "a daemon reset does not touch the app's preferences")
    }

    func testDaemonResetStopsTheFleetFirst() async {
        showAppSection()
        model.fleetController = fleet
        fake.status.running = true
        stubGates(scope: .daemon, planConfirmed: true, wordConfirmed: true)
        let plan = ResetPlan(scope: .daemon, supportRoot: supportRoot())
        model.resetPlanner = { _ in plan }
        model.resetRunner = { _ in ResetReport(completed: ["removed the daemon LaunchAgent"]) }

        model.resetClicked()
        await waitUntil("the reset finishes") { !self.model.resetBusy }
        XCTAssertTrue(fake.calls.contains("stop"), "the fleet is stopped before the wipe: \(fake.calls)")
    }

    func testConfigResetDoesNotStopTheFleet() async {
        showAppSection()
        model.fleetController = fleet
        stubGates(scope: .config, planConfirmed: true, wordConfirmed: true)
        let plan = ResetPlan(scope: .config, supportRoot: supportRoot())
        model.resetPlanner = { _ in plan }
        model.resetRunner = { _ in ResetReport(completed: ["removed config, logs and state"]) }

        model.resetClicked()
        await waitUntil("the reset finishes") { !self.model.resetBusy }
        XCTAssertFalse(fake.calls.contains("stop"), "a config reset leaves the fleet alone: \(fake.calls)")
    }

    func testAFailedResetIsSurfacedAndNotReportedAsFinished() async {
        showAppSection()
        stubGates(scope: .daemon, planConfirmed: true, wordConfirmed: true)
        let plan = ResetPlan(scope: .daemon, supportRoot: supportRoot())
        model.resetPlanner = { _ in plan }
        model.resetRunner = { _ in throw ResetTestError.deliberate }

        model.resetClicked()
        await waitUntil("the failure lands") { !self.model.resetBusy }
        XCTAssertEqual(model.resetLine.style, .error, model.resetLine.text)
        XCTAssertTrue(delegate.resetFinishedScopes.isEmpty, "a failed reset must not re-bootstrap")
    }

    func testLeftoversAreShownInsteadOfAPlainSuccess() async {
        showAppSection()
        stubGates(scope: .daemon, planConfirmed: true, wordConfirmed: true)
        let plan = ResetPlan(scope: .daemon, supportRoot: supportRoot())
        model.resetPlanner = { _ in plan }
        model.resetRunner = { _ in
            ResetReport(
                completed: ["removed the daemon LaunchAgent"],
                leftBehind: [
                    "could not read the Keychain (locked); stored tokens were not listed and may not be removed"
                ])
        }

        model.resetClicked()
        await waitUntil("the reset finishes") { !self.model.resetBusy && !self.model.resetLine.text.isEmpty }
        XCTAssertEqual(model.resetLine.style, .warn, model.resetLine.text)
        XCTAssertTrue(model.resetLine.text.contains("left behind"), model.resetLine.text)
        XCTAssertTrue(model.resetLine.text.contains("could not read the Keychain"), model.resetLine.text)
        XCTAssertEqual(delegate.resetFinishedScopes, [.daemon], "the reset still ran, so the app re-bootstraps")
    }

    func testPlanningProblemsAreInTheConfirmation() async {
        showAppSection()
        var plan = ResetPlan(scope: .all, supportRoot: supportRoot())
        plan.planningProblems = [
            .init(area: .tart, message: "could not list Tart VMs (boom); VMs and images were not removed")
        ]
        model.chooseResetScope = { .all }
        model.confirmSandboxForAll = { true }
        var shown = ""
        model.confirmResetPlan = { plan in
            shown = plan.describe()
            return false
        }
        model.resetPlanner = { _ in plan }

        model.resetClicked()
        await waitUntil("the flow settles") { !self.model.resetBusy }
        XCTAssertTrue(shown.contains("warning: could not list Tart VMs (boom)"), shown)
    }

    func testResetIsIgnoredWhileOneIsRunning() async {
        showAppSection()
        stubGates(scope: .config, planConfirmed: true, wordConfirmed: true)
        let plan = ResetPlan(scope: .config, supportRoot: supportRoot())
        model.resetPlanner = { _ in plan }
        let gate = Locked(false)
        model.resetRunner = { _ in
            // Hold the wipe until the second click has been attempted.
            while !gate.withLock({ $0 }) {
                try? await Task.sleep(for: .milliseconds(5))  // released by the test below
            }
            return ResetReport()
        }

        model.resetClicked()
        await waitUntil("the reset is busy") { self.model.resetBusy }
        model.resetClicked()  // ignored: busy
        gate.withLock { $0 = true }
        await waitUntil("the reset finishes") { !self.model.resetBusy }
        XCTAssertEqual(delegate.resetFinishedScopes, [.config], "exactly one reset ran")
    }

    // MARK: - Settings → Sandbox

    func testSandboxUninstallAsksFirstAndACancelChangesNothing() async {
        let readiness = SandboxUserReadiness(status: SandboxUserStatus(installed: true, ok: true))
        model.sandboxCard.probe = { readiness }
        model.sandboxCard.confirmUninstall = { false }
        let calls = Locked(0)
        model.sandboxCard.uninstaller = { calls.withLock { $0 += 1 } }
        showAppSection()
        await model.sandboxCard.refresh()
        XCTAssertEqual(model.sandboxCard.readiness, readiness)

        model.sandboxCard.uninstall()
        await waitUntil("the cancel is handled") { !self.model.sandboxCard.busy }
        XCTAssertEqual(calls.withLock { $0 }, 0, "a declined confirmation runs nothing")
        XCTAssertTrue(model.sandboxCard.line.text.isEmpty)
    }

    func testSandboxUninstallConfirmsReportsSuccessAndRefreshes() async {
        let installed = SandboxUserReadiness(status: SandboxUserStatus(installed: true, ok: true))
        let removed = SandboxUserReadiness(
            status: SandboxUserStatus(installed: false, ok: false, fix: SandboxUserStatus.installCommand))
        let gone = Locked(false)
        model.sandboxCard.probe = { gone.withLock { $0 } ? removed : installed }
        model.sandboxCard.confirmUninstall = { true }
        let calls = Locked(0)
        model.sandboxCard.uninstaller = {
            calls.withLock { $0 += 1 }
            gone.withLock { $0 = true }
        }
        showAppSection()
        await model.sandboxCard.refresh()
        XCTAssertEqual(model.sandboxCard.readiness, installed)

        model.sandboxCard.uninstall()
        await waitUntil("the uninstall finishes") {
            !self.model.sandboxCard.busy && !self.model.sandboxCard.line.text.isEmpty
        }
        XCTAssertEqual(calls.withLock { $0 }, 1)
        XCTAssertEqual(model.sandboxCard.line.style, .ok)
        XCTAssertEqual(model.sandboxCard.readiness, removed, "the card looks again after removing")
    }

    func testASecondSandboxUninstallClickIsIgnoredAndAFailureIsShown() async {
        let installed = SandboxUserReadiness(status: SandboxUserStatus(installed: true, ok: true))
        let gate = Locked(false)
        let confirms = Locked(0)
        let calls = Locked(0)
        model.sandboxCard.probe = { installed }
        model.sandboxCard.confirmUninstall = {
            confirms.withLock { $0 += 1 }
            return true
        }
        model.sandboxCard.uninstaller = {
            calls.withLock { $0 += 1 }
            while !gate.withLock({ $0 }) {
                try? await Task.sleep(for: .milliseconds(5))
            }
            throw ResetTestError.deliberate
        }
        showAppSection()
        await model.sandboxCard.refresh()

        model.sandboxCard.uninstall()
        await waitUntil("the uninstall is busy") { self.model.sandboxCard.busy }
        model.sandboxCard.uninstall()
        gate.withLock { $0 = true }
        await waitUntil("the failure lands") {
            !self.model.sandboxCard.busy && !self.model.sandboxCard.line.text.isEmpty
        }
        XCTAssertEqual(confirms.withLock { $0 }, 1, "the busy click never asks again")
        XCTAssertEqual(calls.withLock { $0 }, 1)
        XCTAssertEqual(model.sandboxCard.line.style, .error)
        XCTAssertTrue(model.sandboxCard.line.text.contains("Sandbox uninstall failed"), model.sandboxCard.line.text)
    }

    private func supportRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-apptest-\(UUID().uuidString)")
    }
}

private enum ResetTestError: Error { case deliberate }
