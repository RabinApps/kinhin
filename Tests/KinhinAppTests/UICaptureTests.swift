import AppKit
import SwiftUI
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

/// Renders the whole desktop app to PNGs, offscreen: every sidebar section, every Diagnostics pane, the setup
/// wizard and the Queue ETA help popover, in light, dark and right-to-left. It is how "Design first" step 4 (compare against the design) is done
/// without launching the app; see CONTRIBUTING.md.
///
/// Not a regression test: it asserts nothing and is skipped unless `KINHIN_CAPTURE_OUT` names a folder. Run it
/// through `scripts/capture-ui.sh`, which points the app at a throwaway config and keeps tokens out of the Keychain.
/// `KINHIN_CAPTURE_PAGES` (comma-separated page names, e.g. `runtimes,settings`) renders only those pages. The setup
/// wizard is `wizard`, the sheets are `sheet-<name>` and the menu is `menu`; without the variable all are rendered.
///
/// Add a screen or a Diagnostics pane to `pages` below when you add one to the app.
@MainActor
final class UICaptureTests: MainWindowTestCase {
    private var outputFolder: String { ProcessInfo.processInfo.environment["KINHIN_CAPTURE_OUT"] ?? "" }

    private var onlyPages: Set<String>? {
        ProcessInfo.processInfo.environment["KINHIN_CAPTURE_PAGES"].map {
            Set($0.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) })
        }
    }

    private struct Variant {
        let tag: String
        let dark: Bool
        let rightToLeft: Bool
        /// The window's width: the regular 1000pt, or the narrowest window (`ShellLayout.minWindowWidth`).
        var width: CGFloat = 1000
    }

    private struct Page {
        let name: String
        /// Tall enough to show the whole page without scrolling.
        let height: CGFloat
        /// Also rendered in dark and right-to-left (the pages whose layout differs most).
        let allVariants: Bool
        let show: @MainActor () async -> Void
    }

    // MARK: - Test

    func testCaptureEverything() async throws {
        try XCTSkipIf(outputFolder.isEmpty, "set KINHIN_CAPTURE_OUT (scripts/capture-ui.sh does) to render the screens")
        try FileManager.default.createDirectory(atPath: outputFolder, withIntermediateDirectories: true)
        // The models build here look at tart, container and docker; a real one would reach this Mac's tools.
        useFakeRuntimeProbes()
        // A sheet's error path shows an alert, and a modal one would block the capture.
        AlertKit.runModal = { _ in .alertFirstButtonReturn }
        addTeardownBlock { @MainActor in AlertKit.runModal = { $0.runModal() } }

        // The test sandbox replaces KINHIN_SUPPORT_DIR, so the script's sample config is copied into it.
        if let sample = ProcessInfo.processInfo.environment["KINHIN_CAPTURE_CONFIG"] {
            try? FileManager.default.removeItem(at: Paths.config)
            try FileManager.default.copyItem(at: URL(fileURLWithPath: sample), to: Paths.config)
        }
        // A fixture report: the live doctor probe would start the real tart, container and docker.
        let report = DoctorReportBuilder(
            host: HostResources(logicalCores: 10, memoryGB: 32, freeDiskGB: 200, arm64: true),
            clt: .ok(version: "26.0"), tartHealth: .healthy, tartList: [], config: .missing,
            authLoad: { _ in nil }, accountLoad: { _, _ in nil }, containerHealth: .ready, dockerHealth: .ready,
            hostHealth: .ready)
        window.models.ensureDiagnosticsModel().loadReport = { await report.build() }
        fleet.status = Self.demoStatus()
        fake.pipeline = Self.demoPipeline()
        fleet.environment.configURL = Paths.config
        window.models.tokenProbe = { _ in false }
        try await seedTasks()
        // The window stays off screen: an ordered window would appear over the user's work in every page size.
        guard let content = window.window?.contentView, let win = window.window else { return XCTFail("no window") }

        let variants = [
            Variant(tag: "light", dark: false, rightToLeft: false),
            Variant(tag: "dark", dark: true, rightToLeft: false),
            Variant(tag: "rtl", dark: false, rightToLeft: true),
            Variant(tag: "compact-light", dark: false, rightToLeft: false, width: ShellLayout.minWindowWidth),
            Variant(tag: "compact-rtl", dark: false, rightToLeft: true, width: ShellLayout.minWindowWidth),
        ]
        for variant in variants {
            for page in pages where variant.tag.hasSuffix("light") || page.allVariants {
                guard onlyPages?.contains(page.name) ?? true else { continue }
                await page.show()
                // Lay the page out first: its models are created when it first renders, so there is nothing to wait for before.
                layout(content, window: win, size: NSSize(width: variant.width, height: page.height), variant: variant)
                await waitForLoads()
                await snap(
                    content, window: win, size: NSSize(width: variant.width, height: page.height),
                    name: "\(page.name)-\(variant.tag)", variant: variant)
            }
        }
        if onlyPages?.contains("wizard") ?? true {
            for variant in variants where ["light", "dark", "compact-light"].contains(variant.tag) {
                await captureWizard(variant)
            }
        }
        for variant in variants where ["light", "dark"].contains(variant.tag) {
            await captureETAHelp(variant)
        }
        // Sheets are named `sheet-<name>`: the whole pass is skipped unless one is asked for.
        if onlyPages?.contains(where: { $0.hasPrefix("sheet-") }) ?? true {
            for variant in variants where ["light", "dark", "rtl"].contains(variant.tag) {
                await captureSheets(variant)
            }
        }
        captureMenus()
    }

    // MARK: - Tasks

    /// Tasks in every isolation the app can show, with a little history, in a scratch store.
    private func seedTasks() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-capture-\(UUID().uuidString)")
        let config = root.appendingPathComponent("config.yaml")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let existing = try ConfigStore.text(at: Paths.config)
        try (existing + Self.taskYAML).write(to: config, atomically: true, encoding: .utf8)
        let store = TaskStore(root: root.appendingPathComponent("tasks"))
        let now = Date()
        var states: [String: TaskScheduleState] = [:]
        for (name, next, status) in [
            ("nightly-backup", 720.0, TaskRunStatus.succeeded), ("sync-assets", 10_800, .failed),
            ("legacy-script", 21_600, .succeeded),
        ] {
            states[name] = TaskScheduleState(nextRun: now.addingTimeInterval(next))
            let trigger: TaskRunTrigger = name == "legacy-script" ? .catchUp : .schedule
            let run = TaskRunRecord(
                id: "run-\(name)", task: name, trigger: trigger, startedAt: now.addingTimeInterval(-3_600),
                endedAt: now.addingTimeInterval(-3_408), status: status, exitCode: status == .failed ? 1 : 0,
                message: status == .failed ? "exited with code 1" : nil,
                artifacts: name == "nightly-backup" ? ["report.json"] : [])
            try await store.upsert(run)
            try await store.writeLog("$ ./scripts/backup.sh --target s3\nuploaded 412 files\n", runID: run.id)
        }
        try await store.saveScheduleStates(states)
        let model = window.models.ensureTasksModel()
        model.configURL = config
        model.store = store
        model.daemonProbe = { true }
        let isolation = window.models.ensureIsolationModel()
        // Its own copy, so the Accounts card shows a refused and a `shared` account without changing other pages.
        let isolationConfig = root.appendingPathComponent("isolation.yaml")
        try FileManager.default.copyItem(at: config, to: isolationConfig)
        try AccountsConfigEditor.add(
            AccountConfig(name: "ado", forge: .azuredevops, scope: "Default", instance: "https://dev.azure.com/acme"),
            to: isolationConfig)
        try AccountsConfigEditor.add(
            AccountConfig(name: "team", forge: .bitbucket, scope: "acme", isolation: .shared), to: isolationConfig)
        isolation.configURL = isolationConfig
        isolation.sandboxUserProbe = { Self.sandboxUsers(installed: true) }
        isolation.ownUserProbe = { false }
        // Fixed as the sandbox users are: the export shows a Mac without runsc, whatever the rendering Mac has.
        isolation.gvisorProbe = { false }
        // Doctor's report of per-task users (the export shows it available).
        isolation.ephemeralUserProbe = { true }
        // The sandbox engine's tools, fixed to the versions the export shows, so the rows do not depend on what this
        // Mac has installed.
        isolation.probe = { Self.sandboxEngineChecks }
        window.models.ensureDiagnosticsModel().unisolatedTasks = { ["legacy-script"] }
        await model.reload()
    }

    /// The New Task sheet started from the API report template, as the gallery's Customize opens it.
    private static func sampleTemplateForm() -> NewTaskForm {
        let form = NewTaskForm()
        form.sandboxUserProbe = { sandboxUsers(installed: true) }
        if let template = TaskTemplateCatalog.all.first(where: { $0.id == "api-report" }) {
            form.applyTemplate(template, name: "api-report")
        }
        return form
    }

    private static let taskYAML = """

        tasks:
          - name: nightly-backup
            run: ./scripts/backup.sh --target s3
            runtime: sandboxed
            schedule: { cron: "0 2 * * *", timezone: Europe/Berlin }
            network: [s3.amazonaws.com]
            artifacts: [report.json]
            env: { REGION: eu-west-1 }
            secrets: { API_TOKEN: report-token }
          - name: sync-assets
            run: ./sync.sh
            runtime: sandboxed
            isolation: shared
            schedule: { every: 6h }
          - name: legacy-script
            run: ./legacy.sh
            isolation: none
            schedule: { cron: "30 4 * * *", timezone: Europe/Berlin }
          - name: weekly-release-notes
            run: ./notes.sh
            runtime: tart

        """

    /// The sandbox engine's checks, as the export shows them. sandbox-exec is needed on macOS and is not in the export.
    private nonisolated static let sandboxEngineChecks: [SandboxRequirements.Check] = [
        .init(name: "srt", ok: true, detail: "0.0.83"),
        .init(name: "node", ok: true, detail: "v22.14.0"),
        .init(name: "ripgrep", ok: true, detail: "14.1"),
        .init(name: "sandbox-exec", ok: true, detail: "/usr/bin/sandbox-exec"),
    ]

    /// Fixed, so the screens do not depend on what is installed on the Mac that renders them.
    private nonisolated static func sandboxUsers(installed: Bool) -> SandboxUserReadiness {
        guard installed else {
            return SandboxUserReadiness(
                status: SandboxUserStatus(installed: false, ok: false, fix: SandboxUserStatus.installCommand),
                toolProblems: [
                    "srt is not installed where the sandbox users can reach it (/usr/local or /opt/homebrew)"
                ])
        }
        let users = [
            SandboxUserStatus.User(name: "_kinhinsb1", uid: 450, busy: false),
            SandboxUserStatus.User(name: "_kinhinsb2", uid: 451, busy: true),
        ]
        return SandboxUserReadiness(status: SandboxUserStatus(installed: true, ok: true, users: users))
    }

    private static func sampleForm() -> NewTaskForm {
        let form = NewTaskForm()
        form.name = "nightly-backup"
        form.command = "./scripts/backup.sh --target s3"
        form.envRows = [
            .init(name: "REGION", value: "eu-west-1"),
            .init(name: "LOG_LEVEL", value: "info"),
        ]
        form.secretRows = [
            .init(name: "API_TOKEN", item: "report-token", value: "token"),
            .init(name: "DB_PASSWORD", item: "db-password", value: "password"),
        ]
        return form
    }

    /// The sheet after a file was analyzed, with a check that found one tool missing: the states the redesign adds.
    private static func sampleAnalyzedForm() -> NewTaskForm {
        analyzedForm(
            report: TaskCheckReport(
                task: "nvmrc", runID: "a91c2b3d", checkedAt: Date(),
                tools: [
                    .init(command: "node", state: .found, version: "v20.11.1"),
                    .init(command: "pnpm", state: .missing),
                ], runStatus: .failed, runExitCode: 127, logTail: "sh: pnpm: command not found"))
    }

    /// The same sheet when the run failed before the probe could report any tool, so the rows say `unknown`.
    private static func sampleNotProbedForm() -> NewTaskForm {
        analyzedForm(report: notProbedReport(task: "nvmrc"))
    }

    /// A check whose run failed before the probe, so every row says `unknown` and the summary says so too.
    private static func notProbedReport(task: String) -> TaskCheckReport {
        TaskCheckReport(
            task: task, runID: "c8d41a2e", checkedAt: Date(),
            tools: [
                .init(command: "node", state: .unknown),
                .init(command: "pnpm", state: .unknown),
            ], runStatus: .failed, runExitCode: nil, logTail: "cloning from tahoe-base")
    }

    private static func analyzedForm(report: TaskCheckReport) -> NewTaskForm {
        let form = NewTaskForm()
        form.apply(
            TaskAnalysis(
                source: "/Users/alex/Projects/acme-web/.nvmrc", name: "nvmrc",
                run: "# kinhin: copied from .nvmrc\n20", runtime: .container, image: "kinhin-ci-linux",
                isolation: .strict, profile: .node, network: [], timeout: 1_800, languages: ["JavaScript"],
                tools: [
                    .init(command: "node", spec: "node@20", verify: "node --version", source: ".nvmrc"),
                    .init(command: "pnpm", spec: "pnpm@9", verify: "pnpm --version", source: "packageManager"),
                ], warnings: ["Full Xcode is needed: prepare the image from a base that includes it."]))
        form.command = "pnpm install --frozen-lockfile\npnpm test"
        form.checkStarted()
        form.checkFinished(report, error: nil)
        return form
    }

    // MARK: - Pages

    private var pages: [Page] {
        let tabs = window.tabs
        return [
            Page(name: "fleet", height: 1700, allVariants: true) {
                self.fleet.etaStatus = Self.demoETAReady()
                tabs.select(.fleet)
            },
            Page(name: "fleet-eta-empty", height: 1700, allVariants: false) {
                self.fleet.etaStatus = Self.demoETAEmpty()
                tabs.select(.fleet)
            },
            Page(name: "fleet-eta-building", height: 1700, allVariants: false) {
                self.fleet.etaStatus = Self.demoETABuilding()
                tabs.select(.fleet)
            },
            Page(name: "fleet-eta-off", height: 1700, allVariants: false) {
                self.fleet.etaStatus = Self.demoETAOff()
                tabs.select(.fleet)
            },
            Page(name: "tasks", height: 800, allVariants: true) {
                tabs.select(.tasks)
                self.window.models.tasksModel?.select(nil)
            },
            Page(name: "tasks-gallery", height: 1100, allVariants: true) {
                tabs.select(.tasks)
                self.window.models.tasksModel?.galleryOpen = true
            },
            Page(name: "tasks-detail", height: 1500, allVariants: false) {
                tabs.select(.tasks)
                self.window.models.tasksModel?.select("nightly-backup")
            },
            Page(name: "tasks-detail-not-probed", height: 1500, allVariants: false) {
                tabs.select(.tasks)
                guard let model = self.window.models.tasksModel else { return }
                let report = Self.notProbedReport(task: "nightly-backup")
                model.check = { _ in report }
                model.select("nightly-backup")
                await model.checkSelected()
            },
            Page(name: "isolation", height: 2600, allVariants: true) { tabs.select(.isolation) },
            Page(name: "diag-isolation", height: 800, allVariants: false) { tabs.showDiagnostics(.isolation) },
            Page(name: "runtimes", height: 3300, allVariants: true) { tabs.select(.runtimes) },
            Page(name: "accounts", height: 1500, allVariants: false) { tabs.select(.accounts) },
            Page(name: "toolchains", height: 2600, allVariants: false) { tabs.select(.toolchains) },
            Page(name: "diag-health", height: 1700, allVariants: true) { tabs.showDiagnostics(.health) },
            Page(name: "diag-logs", height: 900, allVariants: false) { tabs.showDiagnostics(.logs) },
            Page(name: "diag-benchmarks", height: 1100, allVariants: false) { tabs.showDiagnostics(.benchmarks) },
            Page(name: "diag-containers", height: 900, allVariants: false) { tabs.showDiagnostics(.containers) },
            Page(name: "diag-tools", height: 700, allVariants: false) { tabs.showDiagnostics(.tools) },
            Page(name: "settings", height: 2800, allVariants: true) { tabs.select(.settings) },
        ]
    }

    private func captureWizard(_ variant: Variant) async {
        let model = WizardModel()
        model.connect.configURL = Paths.config
        model.connect.hasStoredToken = { _ in false }
        model.mac.configURL = Paths.config
        model.mac.autoEnableLinuxRuntime = false
        // The shell passes the window class down; on its own the wizard has to be told.
        let compact = variant.width < ShellLayout.compactBreakpoint
        let host = NSHostingView(rootView: WizardView(model: model).environment(\.isCompactWindow, compact))
        host.sizingOptions = []
        let wizardWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: min(variant.width, 820), height: 900), styleMask: [.titled],
            backing: .buffered,
            defer: false)
        wizardWindow.contentView = host
        // Jump to each step: Continue is blocked until a forge is connected, so `next()` would stay on step 1.
        let steps: [(WizardModel.Step, CGFloat)] = [(.connect, 900), (.mac, 1100), (.review, 900)]
        for (index, (step, height)) in steps.enumerated() {
            model.show(step)
            await snap(
                host, window: wizardWindow, size: NSSize(width: min(variant.width, 820), height: height),
                name: "wizard\(index + 1)-\(variant.tag)", variant: variant)
        }
    }

    /// The Queue ETA info popover, rendered as its own window off screen (SwiftUI presents a popover in a separate
    /// window). The host window is hidden and moved far off screen so the popover cannot show over the user's work.
    private func captureETAHelp(_ variant: Variant) async {
        guard onlyPages?.contains("fleet-eta-help") ?? true else { return }
        let app = NSApplication.shared
        let appearance = NSAppearance(named: variant.dark ? .darkAqua : .aqua)!
        let previousAppearance = app.appearance
        app.appearance = appearance
        defer { app.appearance = previousAppearance }
        let host = NSHostingView(rootView: FleetETAHelp(isPresented: .constant(true)))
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
        await settle(0.5)
        guard
            let popover = NSApplication.shared.windows.first(where: {
                $0 !== window && !existing.contains(ObjectIdentifier($0)) && $0.contentView != nil
            }),
            let content = popover.contentView
        else { return }
        let size = content.fittingSize
        content.layoutSubtreeIfNeeded()
        // The popover material is drawn by its window, not the hosting view; paint the capture's surface color.
        content.wantsLayer = true
        var background: CGColor?
        appearance.performAsCurrentDrawingAppearance {
            background = NSColor.controlBackgroundColor.cgColor
        }
        content.layer?.backgroundColor = background
        await settle(0.3)
        await snap(
            content, window: popover, size: size, name: "fleet-eta-help-\(variant.tag)", variant: variant,
            applyAppearance: false)
    }

    /// Every sheet, rendered on its own (a sheet is a separate window, which an offscreen render of the main window
    /// does not include). Each is sized to its content.
    private func captureSheets(_ variant: Variant) async {
        let models = window.models
        // Created when the Runtimes page rendered above (not when only some pages were asked for).
        window.tabs.select(.runtimes)
        layout(
            window.window!.contentView!, window: window.window!, size: NSSize(width: 1000, height: 900),
            variant: variant)
        await waitForLoads()
        guard let runtimes = models.runtimesModel else { return }
        let tool = InstallableTool.docker
        let options = RuntimeInstaller.options(for: tool, host: .macOS())
        let pipelineSteps = models.makePipelineModel(vmID: "kinhin-vm-a1")
        await pipelineSteps.load()
        if let job = pipelineSteps.detail?.jobs.first { pipelineSteps.select(job) }
        var sheets: [(String, AnyView)] = [
            ("sponsor", AnyView(SponsorSheet(close: {}))),
            ("workflow-test", AnyView(WorkflowTestView(model: WorkflowTestModel(), onClose: {}))),
            ("videos", AnyView(VideosView(model: models.ensureVideosModel(), onClose: {}))),
            ("pipeline", AnyView(PipelineView(model: models.makePipelineModel(vmID: "kinhin-vm-a1"), onClose: {}))),
            ("pipeline-steps", AnyView(PipelineView(model: pipelineSteps, onClose: {}))),
            ("add-route", AnyView(AddRouteSheet(model: runtimes, runtimes: [.tart, .appleContainer, .docker]))),
            (
                "install",
                AnyView(
                    InstallConfirmationSheet(
                        offer: InstallOffer(tool: tool, options: options), onConfirm: { _ in }, onCopy: { _ in },
                        onCancel: {}))
            ),
            (
                "missing-brew",
                AnyView(
                    MissingBrewSheet(
                        offer: MissingBrewOffer(tool: tool, options: options), onGetBrew: {}, onDownload: {},
                        onCancel: {}))
            ),
        ]
        runtimes.editYAMLClicked()
        sheets.append(("edit-yaml", AnyView(EditYAMLSheet(model: runtimes))))
        runtimes.addContainerPoolClicked()
        if let offer = runtimes.containerPoolOffer {
            sheets.append(("container-pool", AnyView(ContainerPoolSheet(model: runtimes, offer: offer))))
        }
        models.alertsModel.beginAdd()
        sheets.append(("webhook", AnyView(AlertWebhookSheet(model: models.alertsModel))))
        sheets += await relaySheets()
        // Its own model, so the sheet above keeps "All event types" on.
        let pickedEvents = AlertsModel()
        pickedEvents.beginAdd()
        pickedEvents.draft?.name = "slack-ops"
        pickedEvents.draft?.format = .slack
        pickedEvents.draft?.allEvents = false
        pickedEvents.draft?.events = [.disk, .credentials, .spawnBackoff]
        sheets.append(("webhook-events", AnyView(AlertWebhookSheet(model: pickedEvents))))
        sheets.append(
            (
                "new-task",
                AnyView(
                    NewTaskSheet(
                        form: Self.sampleForm(), add: {}, chooseSource: {}, check: {}, cancel: {},
                        maxBodyHeight: nil))
            ))
        let unisolated = Self.sampleForm()
        unisolated.mode = .unisolated
        sheets.append(
            (
                "new-task-none",
                AnyView(
                    NewTaskSheet(
                        form: unisolated, add: {}, chooseSource: {}, check: {}, cancel: {}, maxBodyHeight: nil))
            ))
        let docker = Self.sampleForm()
        docker.mode = .dockerContainer
        sheets.append(
            (
                "new-task-docker",
                AnyView(
                    NewTaskSheet(
                        form: docker, add: {}, chooseSource: {}, check: {}, cancel: {}, maxBodyHeight: nil))
            ))
        let sandboxed = Self.sampleForm()
        sandboxed.mode = .sandboxed
        sandboxed.sandboxUserProbe = { Self.sandboxUsers(installed: false) }
        sheets.append(
            (
                "new-task-sandboxed",
                AnyView(
                    NewTaskSheet(
                        form: sandboxed, add: {}, chooseSource: {}, check: {}, cancel: {}, maxBodyHeight: nil))
            ))
        let inspected = Self.sampleForm()
        inspected.mode = .sandboxed
        inspected.network = "api.github.com, registry.npmjs.org"
        inspected.inspectTLS = true
        inspected.sandboxUserProbe = { Self.sandboxUsers(installed: true) }
        sheets.append(
            (
                "new-task-sandboxed-inspect",
                AnyView(
                    NewTaskSheet(
                        form: inspected, add: {}, chooseSource: {}, check: {}, cancel: {}, maxBodyHeight: nil))
            ))
        // The popover the Isolation banner's info button opens.
        sheets.append(("sandbox-reach", AnyView(SandboxReachPopover())))
        let template = Self.sampleTemplateForm()
        sheets.append(
            (
                "new-task-template",
                AnyView(
                    NewTaskSheet(
                        form: template, add: {}, chooseSource: {}, check: {}, cancel: {}, maxBodyHeight: nil))
            ))
        sheets.append(
            (
                "new-task-analyzed",
                AnyView(
                    NewTaskSheet(
                        form: Self.sampleAnalyzedForm(), add: {}, chooseSource: {}, check: {}, cancel: {},
                        maxBodyHeight: nil))
            ))
        sheets.append(
            (
                "new-task-not-probed",
                AnyView(
                    NewTaskSheet(
                        form: Self.sampleNotProbedForm(), add: {}, chooseSource: {}, check: {}, cancel: {},
                        maxBodyHeight: nil))
            ))
        for (name, view) in sheets {
            guard onlyPages?.contains("sheet-\(name)") ?? true else { continue }
            let host = NSHostingView(rootView: view)
            let sheetWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 900), styleMask: [.titled], backing: .buffered,
                defer: false)
            sheetWindow.contentView = host
            layout(host, window: sheetWindow, size: NSSize(width: 800, height: 900), variant: variant)
            await settle(0.8)
            let fit = host.fittingSize
            await snap(
                host, window: sheetWindow, size: NSSize(width: max(fit.width, 300), height: max(fit.height, 200)),
                name: "sheet-\(name)-\(variant.tag)", variant: variant)
        }
    }

    /// The menu bar menu as text (an NSMenu has no offscreen render): one `menu-<state>.txt` per fleet state, hidden
    /// items marked, so it can be read against the design's menu frame.
    private func captureMenus() {
        guard onlyPages?.contains("menu") ?? true else { return }
        func dump(_ menu: NSMenu, indent: String = "") -> String {
            menu.items.map { item in
                let line =
                    item.isSeparatorItem
                    ? "\(indent)----"
                    : "\(indent)\(item.isHidden ? "(hidden) " : "")\(item.title)"
                        + (item.isEnabled ? "" : "  [disabled]")
                return item.submenu.map { line + "\n" + dump($0, indent: indent + "    ") } ?? line
            }.joined(separator: "\n")
        }
        let states: [(String, FleetStatus?)] = [("running", Self.demoStatus()), ("stopped", FleetStatus())]
        for (name, status) in states {
            let delegate = AppDelegate()
            let menu = delegate.buildMenu()
            delegate.menu = menu
            delegate.applyFleetControlVisibility(to: menu, status: status)
            if let tasks = window.models.tasksModel { delegate.applyTaskMenu(to: menu, model: tasks) }
            let url = URL(fileURLWithPath: outputFolder).appendingPathComponent("menu-\(name).txt")
            try? dump(menu).write(to: url, atomically: true, encoding: .utf8)
            print("wrote \(url.path)")
        }
    }

    // MARK: - Rendering

    private func layout(
        _ view: NSView, window: NSWindow, size: NSSize, variant: Variant, applyAppearance: Bool = true
    ) {
        if applyAppearance { window.appearance = NSAppearance(named: variant.dark ? .darkAqua : .aqua) }
        view.userInterfaceLayoutDirection = variant.rightToLeft ? .rightToLeft : .leftToRight
        view.frame = NSRect(origin: .zero, size: size)
        window.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
    }

    private func snap(
        _ view: NSView, window: NSWindow, size: NSSize, name: String, variant: Variant, applyAppearance: Bool = true
    ) async {
        layout(view, window: window, size: size, variant: variant, applyAppearance: applyAppearance)
        await settle(0.6)
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = URL(fileURLWithPath: outputFolder).appendingPathComponent("cap-\(name).png")
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print("wrote \(url.path)")
    }

    /// Waits by suspending, not by spinning the run loop: the models' async loads are main-actor tasks, which only run
    /// while the test is suspended (and the run loop turns then too).
    private func settle(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Lets the page's async loads land: the config read and the runtime health probes (up to a minute).
    private func waitForLoads() async {
        await settle(0.5)
        if let runtimes = window.models.runtimesModel {
            let deadline = Date().addingTimeInterval(60)
            while (!runtimes.hasLoadedForTesting || runtimes.isProbingHealth), Date() < deadline { await settle(0.1) }
        }
        await settle(1.5)
    }

    /// The ETA card states: ready, empty, building and off.
    private static func demoETAReady() -> ETAStatus {
        let queuedIDs = ["github#3", "github#4", "github#0", "github#1", "github#2"]
        let jobEstimates = queuedIDs.map { QueueJobETA(id: $0, estimatedFinishSeconds: 78) }
        return ETAStatus(
            enabled: true, storeBuilt: true,
            queueClear: QueueClearETA(
                samples: 24, typicalDurationSeconds: 78, medianDurationSeconds: 72, queueDepth: 5,
                effectiveJobCapacity: 8, estimatedClearSeconds: 78, confidence: .high,
                jobEstimates: jobEstimates),
            samples: 24, minSamples: 20, lookbackDays: 30,
            runningJobEstimates: [
                RunningJobETA(vm: "kinhin-vm-a1", runner: "kinhin-vm-a1", estimatedRemainingSeconds: 49)
            ])
    }

    private static func demoETAEmpty() -> ETAStatus {
        ETAStatus(
            enabled: true, storeBuilt: false, queueClear: nil, samples: 0, minSamples: 20, lookbackDays: 30)
    }

    private static func demoETABuilding() -> ETAStatus {
        ETAStatus(
            enabled: true, storeBuilt: true, queueClear: nil, samples: 12, minSamples: 20, lookbackDays: 30)
    }

    private static func demoETAOff() -> ETAStatus {
        ETAStatus(enabled: false, storeBuilt: false, queueClear: nil, samples: 0, minSamples: 20, lookbackDays: 30)
    }

    /// A live pipeline with per-job and per-step ETA values for the pipeline sheet capture.
    private static func demoPipeline() -> PipelineDetail {
        let now = Date()
        let start = now.addingTimeInterval(-30)
        let steps = [
            PipelineStep(
                name: "Checkout", state: .succeeded, startedAt: start, finishedAt: start.addingTimeInterval(10),
                estimatedDurationSeconds: 10),
            PipelineStep(
                name: "Build", state: .running, startedAt: start.addingTimeInterval(10),
                estimatedDurationSeconds: 60),
            PipelineStep(name: "Test", state: .pending, estimatedDurationSeconds: 40),
        ]
        let job = PipelineJob(
            id: "job-1", name: "build", state: .running, startedAt: start, steps: steps, isCurrent: true,
            estimatedDurationSeconds: 90)
        return PipelineDetail(
            forge: .github, title: "CI", repository: "acme/api", ref: "main", sha: "9f3c2ab", state: .running,
            startedAt: start, jobs: [job], granularity: .step)
    }

    /// A fleet with one instance in each of three phases, spread over the three runtimes.
    private static func demoStatus() -> FleetStatus {
        var status = FleetStatus()
        status.running = true
        status.queueDepth = 3
        status.desired = 4
        status.capacityCap = 6
        status.jobCapacity = 8
        var busy = VMRecord(id: "kinhin-vm-a1", phase: .busy)
        busy.createdAt = Date()
        busy.repos = ["acme/api"]
        busy.job = "build"
        var booting = VMRecord(id: "kinhin-vm-b2", phase: .booting)
        booting.createdAt = Date()
        booting.runtime = RuntimeID.appleContainer.rawValue
        var failed = VMRecord(id: "kinhin-vm-c3", phase: .failed)
        failed.createdAt = Date()
        failed.runtime = RuntimeID.docker.rawValue
        failed.error = "image not found: kinhin-linux"
        status.records = [busy, booting, failed]
        status.capacityByRuntime = [
            RuntimeID.tart.rawValue: "2", RuntimeID.appleContainer.rawValue: "2", RuntimeID.docker.rawValue: "2",
        ]
        // Queued jobs in first-in, first-out order, one pinned ("Run next"): the Fleet page's Queued work rows.
        let queued: [(String, String, RuntimeID, Double)] = [
            ("build", "acme/web", .tart, 360), ("test", "acme/api", .appleContainer, 240),
            ("lint", "acme/api", .appleContainer, 240), ("e2e", "acme/web", .tart, 120),
            ("deploy", "acme/infra", .docker, 40),
        ]
        let entries = queued.enumerated().map { index, job in
            FleetJobsReport.Entry(
                name: job.0, repo: job.1, forge: "github", enqueuedAt: Date().addingTimeInterval(-job.3),
                position: index + 1, id: "github#\(index)", pool: job.2.rawValue,
                pinned: index == 3 || index == 4 ? true : nil)
        }
        // Two pins, in priority order (e2e's runtime first, then deploy's), listed ahead of the rest.
        status.queuedJobs = [entries[3], entries[4]] + entries[0..<3]
        status.queueByForge = ["github": entries.count]
        status.queueDepth = entries.count
        return status
    }
}
