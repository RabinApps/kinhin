import XCTest

@testable import KinhinKit
@testable import kinhin_app

@MainActor
final class SandboxUserReadinessTests: XCTestCase {
    private let missingTool = "srt is not installed where the sandbox users can reach it"

    private func notInstalled(tools: [String] = []) -> SandboxUserReadiness {
        SandboxUserReadiness(
            status: SandboxUserStatus(installed: false, ok: false, fix: SandboxUserStatus.installCommand),
            toolProblems: tools)
    }

    func testAMacWithoutTheUsersGetsTheInstallCommandAndWhatElseIsMissing() {
        let readiness = notInstalled(tools: [missingTool])
        XCTAssertEqual(readiness.state, .notInstalled)
        XCTAssertEqual(readiness.status.fix, SandboxUserStatus.installCommand)
        XCTAssertEqual(readiness.problems, [missingTool])
    }

    func testAnInstalledPoolIsReadyOnlyWithoutProblemsAndDoesNotRepeatTheTools() {
        let ready = SandboxUserReadiness(status: SandboxUserStatus(installed: true, ok: true))
        XCTAssertEqual(ready.state, .ready)
        XCTAssertTrue(ready.problems.isEmpty)

        let unreachable = SandboxUserReadiness(
            status: SandboxUserStatus(installed: true, ok: false, problems: ["cannot reach srt"]),
            toolProblems: [missingTool])
        XCTAssertEqual(unreachable.state, .needsAttention)
        XCTAssertEqual(unreachable.problems, ["cannot reach srt"])
    }

    func testAnUntrustedManifestNeedsAttentionAndOffersNoCommand() {
        let readiness = SandboxUserReadiness(
            status: SandboxUserStatus(installed: false, ok: false, problems: ["not trusted"]))
        XCTAssertEqual(readiness.state, .needsAttention)
        XCTAssertNil(readiness.status.fix)
    }

    func testTheSheetAndTheIsolationPageShowWhatTheProbeFound() async {
        let found = notInstalled()
        let tasks = TasksModel()
        tasks.sandboxUserProbe = { found }
        tasks.newTask()
        XCTAssertNil(tasks.form?.sandboxUser, "not looked for until Sandboxed is chosen")
        await tasks.form?.checkSandboxUser()
        XCTAssertEqual(tasks.form?.sandboxUser, found)

        let isolation = IsolationModel()
        isolation.sandboxUserProbe = { found }
        await isolation.checkSandboxUser()
        XCTAssertEqual(isolation.sandboxUser, found)
    }

    func testTheTwoSandboxesAreToldApart() {
        let separate = TaskDefinition(name: "a", run: "true", runtime: .sandboxed)
        let yours = TaskDefinition(name: "b", run: "true", runtime: .sandboxed, isolation: .shared)
        XCTAssertEqual(TaskText.badge(separate), "Sandbox user")
        XCTAssertEqual(TaskText.badge(yours), "Sandbox (you)")
        XCTAssertNotEqual(TaskText.tone(separate), TaskText.tone(yours))
        let vm = TaskDefinition(name: "c", run: "true")
        XCTAssertEqual(TaskText.badge(vm), TaskText.badge(.virtualMachine))
    }

    func testASandboxedTaskFromTheSheetRunsAsTheSandboxUser() throws {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "true"
        form.mode = .sandboxed
        XCTAssertEqual(try form.definition().sandboxAccount, .separate)
    }
}
