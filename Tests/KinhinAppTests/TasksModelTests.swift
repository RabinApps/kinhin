import XCTest

@testable import KinhinKit
@testable import kinhin_app

@MainActor
final class TasksModelTests: XCTestCase {
    private var root: URL!
    private var config: URL!
    private var model: TasksModel!

    override func setUp() async throws {
        try await super.setUp()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-tasks-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        config = root.appendingPathComponent("config.yaml")
        try """
        accounts:
          - name: github
            forge: github
            scope: "acme/demo"
        labels: [a]

        """.write(to: config, atomically: true, encoding: .utf8)
        model = TasksModel()
        model.configURL = config
        model.store = TaskStore(root: root.appendingPathComponent("tasks"))
        model.daemonProbe = { true }
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        model = nil
        try await super.tearDown()
    }

    private func add(_ name: String, mode: TaskRunMode = .sandboxed) async {
        model.newTask()
        model.form?.name = name
        model.form?.command = "true"
        model.form?.mode = mode
        await model.addTask()
    }

    func testAnEmptyConfigHasNoTasks() async {
        await model.reload()
        XCTAssertTrue(model.hasLoaded)
        XCTAssertTrue(model.rows.isEmpty)
        XCTAssertNil(model.configError)
    }

    func testAddedTasksRunTheWayTheSheetSaid() async {
        await add("boxed")
        await add("open", mode: .unisolated)
        XCTAssertNil(model.form, "a saved task closes the sheet")
        XCTAssertEqual(model.rows.map(\.task.runMode), [.sandboxed, .unisolated])
    }

    func testADuplicateNameKeepsTheSheetUpWithTheReason() async {
        await add("one")
        await add("one")
        XCTAssertNotNil(model.form?.saveError)
        XCTAssertEqual(model.rows.count, 1)
    }

    func testTheRunModeFollowsTheExecutor() {
        XCTAssertEqual(TaskDefinition(name: "a", run: "true").runMode, .virtualMachine)
        XCTAssertEqual(TaskDefinition(name: "a", run: "true", runtime: .container).runMode, .virtualMachine)
        XCTAssertEqual(TaskDefinition(name: "a", run: "true", runtime: .sandboxed).runMode, .sandboxed)
        XCTAssertEqual(TaskDefinition(name: "a", run: "true", runtime: .docker).runMode, .unavailable)
    }

    func testAVMTaskFromTheSheetNamesNoRuntime() throws {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "true"
        form.mode = .virtualMachine
        XCTAssertEqual(try form.definition().runMode, .virtualMachine)
        XCTAssertNil(try form.definition().runtime)
    }

    func testTheSheetDefaultsToWhatATaskWithNoRuntimeGets() {
        XCTAssertEqual(NewTaskForm().mode, TaskDefinition(name: "a", run: "true").runMode)
    }

    func testFormValidation() {
        let form = NewTaskForm()
        XCTAssertFalse(form.canAdd, "empty")
        form.name = "job"
        form.command = "true"
        XCTAssertTrue(form.canAdd)
        XCTAssertEqual(form.upcoming(count: 3).count, 3)
        form.cron = "0 2 * *"
        XCTAssertNotNil(form.problem)
        XCTAssertFalse(form.canAdd)
        XCTAssertTrue(form.upcoming().isEmpty)
        form.cron = "0 2 * * *"
        form.mode = .unisolated
        XCTAssertFalse(form.canAdd, "needs consent")
        form.consent = true
        XCTAssertTrue(form.canAdd)
    }

    func testRunNowLeavesARequestAndDisablingStopsTheSchedule() async {
        await add("job")
        await model.runNow("job")
        await model.setEnabled("job", false)
        let requests = await model.store.drainTriggers()
        XCTAssertEqual(requests.map(\.task), ["job"])
        XCTAssertEqual(model.rows.first?.enabled, false)
        XCTAssertNil(model.rows.first?.nextRun)
    }

    func testSelectingATaskLoadsItsLastRunAndStatsCountIt() async throws {
        await add("job")
        let run = TaskRunRecord(
            id: "r1", task: "job", trigger: .catchUp, startedAt: Date(), endedAt: Date(), status: .failed, exitCode: 1)
        try await model.store.upsert(run)
        try await model.store.writeLog((1...600).map { "line \($0)" }.joined(separator: "\n"), runID: "r1")
        await model.reload()
        XCTAssertEqual(model.stats.failed, 1)
        XCTAssertEqual(model.missedRun?.id, "r1")
        model.select("job")
        await model.reload()
        XCTAssertEqual(model.shownRun?.id, "r1")
        XCTAssertTrue(model.detail.logTruncated)
        XCTAssertTrue(model.detail.log.hasSuffix("line 600"))
    }

    func testAStoppedDaemonIsReported() async {
        model.daemonProbe = { false }
        await model.reload()
        XCTAssertFalse(model.daemonRunning)
    }

    func testTheStatusMenuListsTasksAndOpensThem() async {
        await add("job")
        let delegate = AppDelegate()
        let menu = delegate.buildMenu()
        delegate.menu = menu
        delegate.applyTaskMenu(to: menu, model: model)
        delegate.applyTaskMenu(to: menu, model: model)
        let titles = menu.items.map(\.title)
        XCTAssertEqual(titles.filter { $0 == "Open Tasks…" }.count, 1, "rebuilding replaces the block")
        XCTAssertEqual(menu.items.first { $0.title == "Run Task" }?.submenu?.items.map(\.title), ["job"])
    }
}
