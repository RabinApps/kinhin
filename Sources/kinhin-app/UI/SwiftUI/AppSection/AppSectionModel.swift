import Foundation
import KinhinKit
import Observation

/// State and actions behind Settings: launch behavior, update check and
/// the config/log files. Preferences persist through `AppPreferences`; the
/// update card reads `UpdateController`; the window controller wires the
/// callbacks to its delegate.
@MainActor
@Observable
final class AppSectionModel {
    /// Where the section persists prefs. The real app uses .standard; tests
    /// inject a scratch suite.
    @ObservationIgnored let prefs: UserDefaults

    @ObservationIgnored var onLaunchModeChanged: (LaunchMode) -> Void = { _ in }
    @ObservationIgnored var onLaunchAtLoginChanged: (Bool) -> Void = { _ in }
    @ObservationIgnored var onOpenLogs: () -> Void = {}

    /// Non-nil when a LaunchAgent plist exists but its binary is missing.
    /// Set from the fleet controller; cleared when the plist is removed or
    /// the binary reappears.
    @ObservationIgnored var fleetController: FleetController? {
        didSet { refreshAutoStart() }
    }

    var daemonNotice: String? {
        fleetController?.staleDaemonPlist
    }

    private(set) var launchMode: LaunchMode
    private(set) var launchAtLogin: Bool
    /// `autostart:`; set by `AppSectionModel+AutoStart`.
    var autoStartFleet = true
    @ObservationIgnored let updates: UpdateController
    var updateState: UpdateCardState { updates.updateCardState }

    /// The login item only works from the installed kinhin.app.
    var showsLoginHint: Bool { !LaunchAtLoginService.isBundled }

    init(prefs: UserDefaults, updates: UpdateController) {
        self.prefs = prefs
        self.updates = updates
        launchMode = AppPreferences.launchMode(in: prefs)
        launchAtLogin = AppPreferences.launchAtLogin(in: prefs)
        commandLineState = commandLineTool.state()
    }

    // MARK: - Command line tool

    /// Replaceable so tests work in scratch folders, never the real PATH ones.
    @ObservationIgnored var commandLineTool = CommandLineTool() {
        didSet { refreshCommandLineTool() }
    }
    private(set) var commandLineState = CommandLineTool.State.notBundled
    private(set) var commandLineError: String?

    /// Reads the folders again; also clears the last failure.
    func refreshCommandLineTool() {
        commandLineError = nil
        commandLineState = commandLineTool.state()
    }

    func installCommandLineTool() {
        var failure: String?
        do {
            try commandLineTool.install()
        } catch CommandLineTool.InstallError.notInstallable {
            Log.info("app", "command line tool not installed: what is on disk changed")
        } catch {
            Log.error("app", "could not install the command line tool: \(error.localizedDescription)")
            failure = String(
                localized: "Couldn't create the link: \(error.localizedDescription)", bundle: .l10n,
                comment: "Settings → Command line tool error; %@ is the reason")
        }
        refreshCommandLineTool()
        commandLineError = failure
    }

    // MARK: - Launch

    /// Applies a launch mode, persists it and tells the app.
    func setLaunchMode(_ mode: LaunchMode) {
        launchMode = mode
        Log.info("app", "launch mode set to \(mode.rawValue)")
        AppPreferences.setLaunchMode(mode, in: prefs)
        onLaunchModeChanged(mode)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = enabled
        AppPreferences.setLaunchAtLogin(enabled, in: prefs)
        onLaunchAtLoginChanged(enabled)
    }

    // MARK: - Daemon mode

    /// Runs `kinhin daemon install` / `uninstall`. Injectable so tests never
    /// spawn a real CLI.
    @ObservationIgnored var daemonShell: ShellRunning = Shell()

    /// A daemon install/uninstall is in flight (the button disables).
    private(set) var daemonBusy = false
    /// The last thing the daemon action said (progress, success, failure).
    private(set) var daemonLine = StatusLine(text: "")
    /// The in-flight daemon command, so it can be cancelled.
    @ObservationIgnored private var daemonTask: Task<Void, Never>?

    /// Whether a daemon LaunchAgent is installed.
    var isDaemonInstalled: Bool { Daemon.agentPlistURL != nil }

    /// Whether the daemon is serving this Mac.
    var isDaemonRunning: Bool {
        guard let fleet = fleetController, case .daemon = fleet.backend else { return false }
        return fleet.unreachableReason == nil
    }

    /// The card's button: uninstall when a daemon is installed, else install.
    var daemonToggleButtonTitle: String {
        isDaemonInstalled
            ? String(localized: "Uninstall daemon…", bundle: .l10n, comment: "Settings → App button")
            : String(localized: "Install daemon…", bundle: .l10n, comment: "Settings → App button")
    }

    /// The card's one-click action: installs when no daemon is installed,
    /// uninstalls otherwise. Title and action both derive from
    /// `isDaemonInstalled`, so they cannot disagree.
    func toggleDaemon() {
        if isDaemonInstalled {
            uninstallDaemon()
        } else {
            installDaemon()
        }
    }

    /// Installs the daemon LaunchAgent (`kinhin daemon install`) and starts it.
    /// A debug build refuses (the LaunchAgent must point at a release binary);
    /// the CLI's answer surfaces in `daemonLine` rather than failing silently.
    func installDaemon() {
        runDaemonCommand(
            "install",
            progressLine: String(
                localized: "Installing the daemon…", bundle: .l10n, comment: "Settings → App daemon progress line"))
    }

    /// Asks before uninstalling; replaceable so tests never open a modal.
    @ObservationIgnored var confirmDaemonUninstall: () -> Bool = {
        AlertKit.confirm(
            title: String(localized: "Uninstall the daemon?", bundle: .l10n, comment: "Confirmation title"),
            message: String(
                localized:
                    "The fleet stops, its VMs are deleted and running jobs are cancelled. kinhin installs the daemon again the next time it opens.",
                bundle: .l10n, comment: "Confirmation body for uninstalling the daemon"),
            confirmTitle: String(localized: "Uninstall", bundle: .l10n, comment: "Destructive confirm button"),
            destructive: true)
    }

    /// Stops the fleet, so no VM is left running unmanaged, then removes the daemon LaunchAgent
    /// (`kinhin daemon uninstall`).
    func uninstallDaemon() {
        guard !daemonBusy, confirmDaemonUninstall() else { return }
        runDaemonCommand(
            "uninstall",
            progressLine: String(
                localized: "Uninstalling the daemon…", bundle: .l10n, comment: "Settings → App daemon progress line"))
    }

    /// Runs one `kinhin daemon` subcommand off the main thread and reports
    /// the outcome in `daemonLine`.
    private func runDaemonCommand(_ subcommand: String, progressLine: String) {
        guard !daemonBusy else { return }
        daemonBusy = true
        daemonLine = StatusLine(text: progressLine)
        daemonTask = Task { [weak self] in
            await self?.finishDaemonCommand(subcommand)
        }
    }

    /// Cancels the in-flight daemon command. A killed install/uninstall can
    /// leave the LaunchAgent half-configured; the stale-plist notice picks
    /// that up (and re-running the command repairs it).
    func cancelDaemonAction() {
        daemonTask?.cancel()
    }

    private func finishDaemonCommand(_ subcommand: String) async {
        defer { daemonBusy = false }
        guard !Task.isCancelled else { return }
        let shell = daemonShell
        if subcommand == "uninstall" {
            do {
                try await fleetController?.perform(.stop)
            } catch {
                // No daemon answering means there is no fleet to stop.
                Log.warn("app", "could not stop the fleet before uninstalling: \(error.localizedDescription)")
            }
        }
        do {
            let kinhin = BundledCLI.daemonInstaller(
                bundled: BundledCLI.url, isBundledApp: LaunchAtLoginService.isBundled,
                search: { Paths.findExecutable(named: "kinhin") })
            guard let kinhin else {
                daemonLine = StatusLine(
                    text:
                        String(
                            localized:
                                "couldn't find the kinhin CLI — install it with scripts/install.sh, then try again (a debug build alone can't install the daemon)",
                            bundle: .l10n, comment: "Settings → App daemon error; the script path stays verbatim"),
                    style: .error)
                return
            }
            let result = try await shell.run([kinhin, "daemon", subcommand], cwd: nil, timeout: 60)
            guard result.succeeded, let line = result.stdout.split(separator: "\n").last.map(String.init) else {
                let message =
                    result.stderr.split(separator: "\n").last.map(String.init)
                    ?? (subcommand == "install"
                        ? String(
                            localized: "`kinhin daemon install` failed", bundle: .l10n,
                            comment: "Settings → App daemon error; the backticked command stays verbatim")
                        : String(
                            localized: "`kinhin daemon uninstall` failed", bundle: .l10n,
                            comment: "Settings → App daemon error; the backticked command stays verbatim"))
                daemonLine = StatusLine(text: message, style: .error)
                return
            }
            daemonLine = StatusLine(text: line, style: .ok)
        } catch {
            daemonLine = StatusLine(
                text: subcommand == "install"
                    ? String(
                        localized: "install failed — \(error.localizedDescription)", bundle: .l10n,
                        comment: "Settings → App daemon error; %@ is the reason")
                    : String(
                        localized: "uninstall failed — \(error.localizedDescription)", bundle: .l10n,
                        comment: "Settings → App daemon error; %@ is the reason"),
                style: .error)
            return
        }
        // The controller sees the new plist / daemon state on its next poll,
        // but the user is looking right now: refresh immediately.
        await fleetController?.refresh()
        fleetController?.detectStaleDaemonPlist()
    }

    // MARK: - Reset

    /// "Reset kinhin…": scope pick, then the exact plan, then a typed
    /// `reset` — three gates before the irreversible wipe runs (the plan and
    /// the typed word are the double confirmation). Every gate and the wipe
    /// itself are injectable so tests drive the whole flow without a modal or
    /// real state.
    @ObservationIgnored var chooseResetScope: () -> ResetScope? = {
        AlertKit.chooseResetScope(
            title: String(localized: "Reset kinhin", bundle: .l10n, comment: "Reset alert title"),
            message:
                String(
                    localized:
                        "Pick what to erase. The next screen lists exactly what will be deleted — this cannot be undone.",
                    bundle: .l10n, comment: "Reset alert body"))
    }
    @ObservationIgnored var confirmResetPlan: (ResetPlan) -> Bool = { plan in
        AlertKit.confirm(
            title: String(
                localized: "Reset kinhin — \(plan.scope.label)?", bundle: .l10n,
                comment: "Reset confirmation title; %@ names what will be erased"),
            message: plan.describe(),
            confirmTitle: String(localized: "Continue", bundle: .l10n, comment: "Reset confirmation button"),
            style: .critical,
            destructive: true)
    }
    @ObservationIgnored var confirmResetWord: () -> Bool = {
        AlertKit.confirmWithTypedWord(
            title: String(
                localized: "Type reset to confirm", bundle: .l10n,
                comment: "Final reset alert title; the word `reset` is what the user must type"),
            message:
                String(
                    localized:
                        "kinhin will permanently delete everything listed above. There is no undo and nothing is kept.",
                    bundle: .l10n, comment: "Final reset alert body"),
            word: "reset",
            confirmTitle: String(localized: "Erase", bundle: .l10n, comment: "Final reset alert destructive button"))
    }
    /// Builds the plan (reads only). Injectable so tests never touch real state.
    @ObservationIgnored var resetPlanner: (ResetScope) async throws -> ResetPlan = {
        try await ResetEverything.plan(scope: $0)
    }
    /// Runs the wipe. Injectable ditto.
    @ObservationIgnored var resetRunner: (ResetPlan) async throws -> ResetReport = {
        try await ResetEverything.execute($0)
    }
    /// Called after a successful reset, so the app can clear the login item
    /// and re-bootstrap (the wizard reappears when the config was erased).
    @ObservationIgnored var onResetFinished: (ResetScope) -> Void = { _ in }

    /// A reset is in flight (the button disables).
    private(set) var resetBusy = false
    /// The last thing the reset said (progress, success, failure).
    var resetLine = StatusLine(text: "")
    /// Settings → Sandbox card: probe, confirmation and progress.
    @ObservationIgnored let sandboxCard = SandboxCardModel()

    /// The card's entry point: pick a scope, then confirm twice. The busy
    /// state is set synchronously (before the Task), so a fast second click
    /// is ignored and observers never see a window where a reset is running
    /// but the card still looks idle.
    /// On macOS, confirms that the "everything" scope also removes the
    /// sandbox users. Returns true when the user agrees (or on non-macOS
    /// where there is nothing to remove).
    @ObservationIgnored var confirmSandboxForAll: () -> Bool = {
        #if os(macOS)
            return AlertKit.confirm(
                title: String(
                    localized: "Remove sandbox users too?", bundle: .l10n, comment: "Reset sandbox confirmation title"),
                message: String(
                    localized:
                        "The \"Everything\" scope also removes the kinhin sandbox users (_kinhinsb*) and their home directories. This cannot be undone.",
                    bundle: .l10n, comment: "Reset sandbox confirmation body"),
                confirmTitle: String(
                    localized: "Remove them", bundle: .l10n, comment: "Reset sandbox confirmation button"),
                style: .warning,
                destructive: true)
        #else
            return true
        #endif
    }

    func resetClicked() {
        guard !resetBusy else { return }
        guard let scope = chooseResetScope() else { return }
        // On macOS, the "everything" scope also removes the sandbox users;
        // confirm that explicitly before proceeding.
        if scope == .all && !confirmSandboxForAll() {
            return
        }
        resetBusy = true
        resetLine = StatusLine(
            text: String(
                localized: "Preparing the reset…", bundle: .l10n, comment: "Settings → App reset progress line"))
        Task { await runReset(scope) }
    }

    private func runReset(_ scope: ResetScope) async {
        defer { resetBusy = false }
        do {
            // The plan's problems (what could not be inventoried) are in
            // `describe()`, so the confirmation shows them before the wipe.
            let plan = try await resetPlanner(scope)
            guard confirmResetPlan(plan) else {
                resetLine = StatusLine(text: "")
                return
            }
            guard confirmResetWord() else {
                resetLine = StatusLine(text: "")
                return
            }
            // Stop the fleet before the wipe.
            // Nothing running (or a command in flight) is fine — the wipe's
            // stop-before-delete catches a survivor.
            if scope != .config {
                // Best-effort: the wipe below handles leftovers.
                try? await fleetController?.perform(.stop)
            }
            resetLine = StatusLine(
                text: String(
                    localized: "Resetting — deleting files, tokens and VMs…", bundle: .l10n,
                    comment: "Settings → App reset progress line"))
            let report = try await resetRunner(plan)
            if scope.includesConfig {
                // Preferences belong to the app, not the wipe core (the CLI
                // has none): clear them in the injected suite and re-read.
                AppPreferences.reset(in: prefs)
                launchMode = AppPreferences.launchMode(in: prefs)
                launchAtLogin = AppPreferences.launchAtLogin(in: prefs)
                refreshAutoStart()
            }
            resetLine = Self.resetLine(for: report)
            // Even with leftovers the reset ran (the config may be gone), so
            // the app still re-bootstraps.
            onResetFinished(scope)
            if scope == .sandbox || scope == .all { await sandboxCard.refresh() }
        } catch {
            resetLine = StatusLine(
                text: String(
                    localized: "reset failed — \(error.localizedDescription)", bundle: .l10n,
                    comment: "Settings → App reset error; %@ is the reason"), style: .error)
        }
    }

    /// The status line for a finished reset: what it did, or, when anything
    /// was left behind, what still needs attention instead of a plain success.
    static func resetLine(for report: ResetReport) -> StatusLine {
        guard report.isComplete else {
            let details = report.leftBehind.joined(separator: " · ")
            return StatusLine(
                text: String(
                    localized: "Reset finished, but some things were left behind: \(details)", bundle: .l10n,
                    comment:
                        "Settings → App reset result when something could not be removed; %@ lists each leftover (English from the reset engine)"
                ), style: .warn)
        }
        return StatusLine(text: report.completed.joined(separator: " · "), style: .ok)
    }

    // MARK: - Updates

    /// What the update card says, and whether its button can be pressed.
    var updateText: String {
        let current = kinhinVersion.current
        switch updateState {
        case .idle(let lastChecked):
            if let stamp = Self.stamp(lastChecked) {
                return String(
                    localized: "kinhin \(current) — last checked \(stamp)", bundle: .l10n,
                    comment: "Settings → App update status; the version, then the date of the last check")
            }
            return String(
                localized: "kinhin \(current)", bundle: .l10n,
                comment: "Settings → App update status; %@ is the version")
        case .checking:
            return String(
                localized: "kinhin \(current) — checking…", bundle: .l10n,
                comment: "Settings → App update status; %@ is the version")
        case .upToDate(let lastChecked):
            if let stamp = Self.stamp(lastChecked) {
                return String(
                    localized: "kinhin \(current) is up to date — last checked \(stamp)", bundle: .l10n,
                    comment: "Settings → App update status; the version, then the date of the last check")
            }
            return String(
                localized: "kinhin \(current) is up to date", bundle: .l10n,
                comment: "Settings → App update status; %@ is the version")
        case .available(let newVersion):
            return String(
                localized: "Update available — kinhin \(newVersion) (you have \(current)).", bundle: .l10n,
                comment: "Settings → App update status; the new version, then the installed one")
        case .failed(let message):
            return String(
                localized: "Update check failed: \(message)", bundle: .l10n,
                comment: "Settings → App update status; %@ is the reason")
        }
    }

    /// The card's button: opens Sparkle's check, which offers the install when a release is waiting.
    func updateButtonClicked() { updates.checkForUpdates() }

    var updateButtonTitle: String {
        if case .available = updateState {
            return String(localized: "Install Update…", bundle: .l10n, comment: "Settings → App button")
        }
        return String(localized: "Check for Updates…", bundle: .l10n, comment: "Settings → App button")
    }

    var updateButtonEnabled: Bool {
        if case .checking = updateState { return false }
        return true
    }

    /// The localized date of the last check, or nil when there was none yet.
    private static func stamp(_ date: Date?) -> String? {
        guard let date, date > .distantPast else { return nil }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
