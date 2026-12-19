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

    func testAFailedAddDoesNotSaveTypedSecret() async throws {
        await add("one")
        let saved = Locked<[(String, String)]>([])
        model.saveSecret = { value, item in saved.withLock { $0.append((value, item)) } }
        model.secretExists = { _ in false }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.name = "one"
        form.command = "true"
        form.secretRows = [.init(name: "API_TOKEN", item: "report-token", value: "typed")]

        await model.addTask()

        XCTAssertNotNil(model.form)
        XCTAssertNotNil(form.saveError)
        XCTAssertTrue(saved.withLock { $0.isEmpty }, "a duplicate name must not save the secret")
    }

    func testTheRunModeFollowsTheExecutor() {
        XCTAssertEqual(TaskDefinition(name: "a", run: "true").runMode, .virtualMachine)
        XCTAssertEqual(TaskDefinition(name: "a", run: "true", runtime: .container).runMode, .virtualMachine)
        XCTAssertEqual(TaskDefinition(name: "a", run: "true", runtime: .sandboxed).runMode, .sandboxed)
        XCTAssertEqual(TaskDefinition(name: "a", run: "true", runtime: .docker).runMode, .unavailable)
        let docker = TaskDefinition(name: "a", run: "true", runtime: .docker, isolation: .shared)
        XCTAssertEqual(docker.runMode, .dockerContainer)
        XCTAssertNotEqual(TaskText.badge(docker), TaskText.badge(.virtualMachine))
    }

    func testAVMTaskFromTheSheetRunsInATartVMUnlessTheSheetSaysContainer() throws {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "true"
        form.mode = .virtualMachine
        XCTAssertEqual(try form.definition().runMode, .virtualMachine)
        XCTAssertEqual(try form.definition().runtime, .tart, "the runtime picker starts on Tart")
        form.runtime = .container
        form.image = "kinhin-ci-linux"
        XCTAssertEqual(try form.definition().runtime, .container)
        XCTAssertEqual(try form.definition().image, "kinhin-ci-linux")
    }

    func testDockerIsSavedSoThatThisMacRunsIt() throws {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "true"
        form.runtime = .container
        form.mode = .dockerContainer
        XCTAssertTrue(form.canAdd, form.problem ?? "")
        var task = try form.definition()
        XCTAssertEqual(task.runtime, .docker)
        XCTAssertEqual(task.isolation, .shared)
        XCTAssertEqual(task.runMode, .dockerContainer)
        XCTAssertNil(task.image)
        form.image = " node:24 "
        task = try form.definition()
        XCTAssertEqual(task.image, "node:24")
    }

    func testAnAnalysisForDockerSelectsDockerAndLeavesTheVMRuntimeAlone() throws {
        for isolation in [TaskIsolation.shared, .strict] {
            let form = NewTaskForm()
            form.apply(
                TaskAnalysis(
                    source: "/tmp/a.sh", name: "a", run: "true", runtime: .docker, image: "node:24",
                    isolation: isolation, profile: .generic, network: [], timeout: 600, languages: [], tools: [],
                    warnings: []))
            XCTAssertEqual(form.mode, .dockerContainer)
            XCTAssertEqual(form.runtime, .tart, "the VM picker has no Docker choice")
            XCTAssertEqual(try form.definition().runMode, .dockerContainer)
            form.mode = .virtualMachine
            XCTAssertEqual(try form.definition().runtime, .tart)
        }
    }

    func testInspectHTTPSIsSavedOnlyForASandboxedTaskWithAHost() throws {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "true"
        form.mode = .sandboxed
        form.inspectTLS = true
        XCTAssertFalse(form.canInspectTLS, "no host to inspect")
        XCTAssertFalse(try form.definition().inspectTLS, "a ticked box without a host must not make the task invalid")
        form.network = "api.example.com"
        XCTAssertTrue(form.canInspectTLS)
        XCTAssertTrue(try form.definition().inspectTLS)
        form.network = ""
        form.profile = .node
        XCTAssertTrue(try form.definition().inspectTLS, "the node profile brings its registry")
        form.mode = .virtualMachine
        XCTAssertFalse(try form.definition().inspectTLS, "only the sandbox inspects")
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

    // MARK: - Analyze and check

    private func analysis(_ path: String) -> TaskAnalysis {
        TaskAnalysis(
            source: path, name: "deploy", run: "echo hi", runtime: .container, image: "kinhin-ci-linux",
            isolation: .strict, profile: .node, network: [], timeout: 1_800, languages: ["Shell"],
            tools: [.init(command: "npm", spec: "node@22", verify: "node --version", source: "the script")],
            warnings: ["a warning"])
    }

    func testChoosingASourceFillsTheSheetIn() async throws {
        let file = root.appendingPathComponent("deploy.sh")
        try "#!/bin/bash\nnpm test\n".write(to: file, atomically: true, encoding: .utf8)
        let proposed = analysis(file.path)
        model.pickSource = { file }
        model.analyze = { url in
            guard url == file else { throw TaskError.unreadableSource(url, .readFailed(detail: "wrong file")) }
            return proposed
        }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        await model.chooseSource(for: form)

        XCTAssertEqual(form.name, "deploy")
        XCTAssertEqual(form.command, "echo hi")
        XCTAssertEqual(form.mode, .virtualMachine)
        XCTAssertEqual(form.runtime, .container)
        XCTAssertEqual(form.image, "kinhin-ci-linux")
        XCTAssertEqual(form.timeoutMinutes, 30)
        XCTAssertEqual(form.analysis?.tools.map(\.command), ["npm"])
        XCTAssertFalse(form.isAnalyzing)
        XCTAssertNil(form.analysisError)
        XCTAssertEqual(try form.definition().run, "echo hi")
    }

    func testAFailedAnalysisKeepsTheSheetOpenWithTheReason() async throws {
        let root = self.root!
        model.pickSource = { root }
        model.analyze = { url in throw TaskError.unsupportedSource(url, .binary) }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        await model.chooseSource(for: form)
        XCTAssertNotNil(form.analysisError)
        XCTAssertNil(form.analysis)
        XCTAssertFalse(form.isAnalyzing)
    }

    func testCheckingTheSheetRunsItOnceAndShowsTheTools() async throws {
        let report = TaskCheckReport(
            task: "deploy", runID: "r1", checkedAt: Date(),
            tools: [.init(command: "npm", state: .missing)], runStatus: .succeeded, runExitCode: 0, logTail: "")
        let seen = Locked<[String]>([])
        model.check = { task in
            seen.withLock { $0.append(task.run) }
            return report
        }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.apply(analysis(root.path))
        await model.check(form: form)

        XCTAssertEqual(seen.withLock { $0 }, ["echo hi"], "the checked task is the sheet's own task")
        XCTAssertEqual(form.checkReport?.missing, ["npm"])
        XCTAssertFalse(form.isChecking)
    }

    func testEditingTheSheetAfterACheckHidesTheOldResult() async throws {
        let old = TaskCheckReport(
            task: "deploy", runID: "r1", checkedAt: Date(),
            tools: [.init(command: "npm", state: .missing)], runStatus: .failed, runExitCode: 127, logTail: "")
        let new = TaskCheckReport(
            task: "deploy", runID: "r2", checkedAt: Date(),
            tools: [.init(command: "jq", state: .found, version: "jq-1.7.1")], runStatus: .succeeded,
            runExitCode: 0, logTail: "")
        let reports = Locked<[TaskCheckReport]>([old, new])
        model.check = { _ in reports.withLock { $0.removeFirst() } }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.apply(analysis(root.path))
        await model.check(form: form)
        XCTAssertEqual(form.checkReport?.runID, "r1")

        form.command = "jq . config.json"
        XCTAssertNil(form.checkReport, "a result for another command is not shown")

        await model.check(form: form)
        XCTAssertEqual(form.checkReport?.runID, "r2")
        XCTAssertEqual(form.checkReport?.missing, [])
    }

    func testCheckingTheTaskOnScreenKeepsItsReport() async throws {
        await add("job")
        model.select("job")
        let report = TaskCheckReport(
            task: "job", runID: "r2", checkedAt: Date(), tools: [.init(command: "node", state: .found)],
            runStatus: .succeeded, runExitCode: 0, logTail: "")
        model.check = { _ in report }
        await model.checkSelected()
        XCTAssertEqual(model.detailCheck?.runID, "r2")
        XCTAssertFalse(model.isChecking)
    }

    // MARK: - Environment and secrets

    func testEnvironmentAndSecretsAreSavedForEveryIsolationMode() throws {
        for (index, mode) in [TaskRunMode.virtualMachine, .dockerContainer, .sandboxed, .unisolated].enumerated() {
            let form = NewTaskForm()
            form.name = "job-\(index)"
            form.command = "true"
            form.mode = mode
            if mode == .unisolated { form.consent = true }
            form.envRows = [.init(name: "REGION", value: "eu"), .init()]
            form.secretRows = [.init(name: "API_TOKEN", item: "report-token"), .init()]

            let task = try form.definition()
            XCTAssertEqual(task.env, ["REGION": "eu"], "env rows apply to \(mode.rawValue)")
            XCTAssertEqual(
                task.secrets, ["API_TOKEN": TaskSecret(keychain: "report-token")],
                "secret rows apply to \(mode.rawValue)")
        }
    }

    func testASecretCanAlsoBeAnEnvironmentVariable() throws {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "npm test"
        form.secretRows = [.init(name: "DATABASE_URL", item: "db-url", env: true), .init()]

        let task = try form.definition()
        XCTAssertEqual(task.secrets, ["DATABASE_URL": TaskSecret(keychain: "db-url", env: true)])
    }

    func testAnEnvSecretIsRefusedWithoutStrictIsolation() {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "npm test"
        form.mode = .unisolated
        form.consent = true
        form.secretRows = [.init(name: "API_TOKEN", item: "report-token", env: true)]

        XCTAssertNotNil(form.problem)
        XCTAssertTrue(form.problem?.contains("env: true needs isolation strict") == true, form.problem ?? "")
        XCTAssertFalse(form.canAdd)
    }

    func testSwitchingToAModeWithoutEnvSecretsTurnsEnvOff() {
        for mode in [TaskRunMode.unisolated, .dockerContainer] {
            let form = NewTaskForm()
            form.name = "job"
            form.command = "npm test"
            form.secretRows = [.init(name: "API_TOKEN", item: "report-token", env: true)]

            form.mode = mode

            XCTAssertEqual(form.secretRows.first?.env, false, "\(mode) cannot deliver a secret as an env var")
            XCTAssertNil(form.problem)
        }
    }

    func testPartialCredentialRowsBlockAdding() {
        let form = NewTaskForm()
        form.name = "job"
        form.command = "true"
        form.envRows = [.init(name: "", value: "eu")]
        XCTAssertNotNil(form.problem, "a value without a variable name is refused")
        XCTAssertFalse(form.canAdd)

        form.envRows = [.init(name: "REGION", value: "eu")]
        form.secretRows = [.init(name: "API_TOKEN", item: "", value: "typed")]
        XCTAssertNotNil(form.problem, "a secret without a Keychain item is refused")
        XCTAssertFalse(form.canAdd)

        form.secretRows = [.init(name: "API_TOKEN", item: "report-token", value: "typed")]
        XCTAssertNil(form.problem)
        XCTAssertTrue(form.canAdd)
    }

    func testAddingATaskSavesSecretToKeychainAndNotConfig() async throws {
        let saved = Locked<[(String, String)]>([])
        model.saveSecret = { value, item in saved.withLock { $0.append((value, item)) } }
        model.secretExists = { _ in false }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.name = "job"
        form.command = "true"
        form.envRows = [.init(name: "REGION", value: "eu")]
        form.secretRows = [.init(name: "API_TOKEN", item: "report-token", value: "super-secret")]

        await model.addTask()

        XCTAssertNil(model.form, "the sheet closes after the task is saved")
        XCTAssertEqual(form.secretRows.first?.value, "", "the typed value is cleared after it is saved")
        XCTAssertEqual(saved.withLock { $0.map { $0.1 } }, ["report-token"])
        let text = try String(contentsOf: config, encoding: .utf8)
        XCTAssertFalse(text.contains("super-secret"), "the secret value stays out of config.yaml")
        XCTAssertTrue(text.contains("report-token"))
        XCTAssertEqual(model.rows.first?.task.secrets["API_TOKEN"], TaskSecret(keychain: "report-token"))
    }

    func testCheckSavesATypedSecretBeforeRunning() async throws {
        let events = Locked<[String]>([])
        model.saveSecret = { _, _ in events.withLock { $0.append("save") } }
        model.secretExists = { _ in false }
        model.check = { task in
            events.withLock { $0.append("check:\(task.secrets["API_TOKEN"]?.keychain ?? "")") }
            return TaskCheckReport(
                task: task.name, runID: "r1", checkedAt: Date(), tools: [], runStatus: .succeeded,
                runExitCode: 0, logTail: "")
        }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.name = "deploy"
        form.command = "echo hi"
        form.secretRows = [.init(name: "API_TOKEN", item: "report-token", value: "typed")]

        await model.check(form: form)

        XCTAssertEqual(events.withLock { $0 }, ["save", "check:report-token"])
        XCTAssertNil(form.checkError)
        XCTAssertEqual(form.secretRows.first?.value, "", "the typed value is cleared after it is saved")
    }

    func testCheckDoesNotSaveAnySecretWhenAnotherItemIsMissing() async throws {
        let saved = Locked<[(String, String)]>([])
        let checks = Locked<[String]>([])
        model.saveSecret = { value, item in saved.withLock { $0.append((value, item)) } }
        model.secretExists = { _ in false }
        model.check = { task in
            checks.withLock { $0.append(task.name) }
            return TaskCheckReport(
                task: task.name, runID: "r1", checkedAt: Date(), tools: [], runStatus: .succeeded,
                runExitCode: 0, logTail: "")
        }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.name = "deploy"
        form.command = "true"
        form.secretRows = [
            .init(name: "A", item: "a", value: "typed"),
            .init(name: "B", item: "b", value: ""),
        ]

        await model.check(form: form)

        XCTAssertTrue(saved.withLock { $0.isEmpty }, "a later missing item must not leave an earlier secret saved")
        XCTAssertTrue(checks.withLock { $0.isEmpty })
        XCTAssertNotNil(form.checkError)
    }

    func testAnEmptySecretNeedsAStoredKeychainItem() async throws {
        model.secretExists = { _ in false }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.name = "job"
        form.command = "true"
        form.secretRows = [.init(name: "API_TOKEN", item: "report-token", value: "")]

        await model.addTask()
        XCTAssertNotNil(model.form, "the sheet stays open when the item is missing")
        XCTAssertNotNil(form.saveError)
        XCTAssertTrue(model.rows.isEmpty)

        model.secretExists = { _ in true }
        await model.addTask()
        XCTAssertNil(model.form, "an item already in the Keychain needs no new value")
        XCTAssertEqual(model.rows.count, 1)
    }

    func testAKeychainSaveFailureKeepsTheSheetOpen() async throws {
        model.saveSecret = { _, item in throw TaskError.store(.keychainStoreFailed(item: item, detail: "denied")) }
        model.secretExists = { _ in false }
        model.newTask()
        let form = try XCTUnwrap(model.form)
        form.name = "job"
        form.command = "true"
        form.secretRows = [.init(name: "API_TOKEN", item: "report-token", value: "typed")]

        await model.addTask()

        XCTAssertNotNil(model.form)
        XCTAssertNotNil(form.saveError)
        XCTAssertTrue(model.rows.isEmpty)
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
