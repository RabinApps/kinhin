import AppKit
import KinhinKit
import Observation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var menu: NSMenu?
    // The single main window hosts every tab (Fleet, Setup, Advanced). Hold the controller, not just its window:
    // NSControl.target is unretained, so the controller must stay alive
    // for the tab buttons to work.
    var mainController: MainTabsWindowController?

    /// Fleet state, polling, pending actions and config push (see AppState/).
    let fleet = FleetController()
    /// Self-update state (Sparkle checks, prompts and installs).
    let updates = UpdateController()

    /// Tracks the main window's visibility so the activation policy can be
    /// re-evaluated when it opens and closes.
    var isMainWindowVisible = false {
        didSet { fleet.setMainWindowVisible(isMainWindowVisible) }
    }
    /// The last state `renderFleetState` drew (and into which menu), so an
    /// unchanged poll renders nothing.
    var lastRenderedMenuState: MenuViewState?
    var lastRenderedMenuIdentity: ObjectIdentifier?
    var setupIncomplete: Bool {
        get { fleet.setupIncomplete }
        set {
            fleet.setupIncomplete = newValue
            applySetupItemVisibility(to: menu)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Paths.ensureSupportDirectories()
        Log.setLogFile(directory: Paths.logsDirectory)
        installMainMenu()
        let mode = AppPreferences.launchMode
        if mode.showsStatusItem {
            installStatusItem()
        }
        FleetIntentEnvironment.bridge = AppFleetIntentBridge(controller: fleet)
        // Off the launch path: the Keychain read can block on an access prompt
        // or a locked keychain, and the menu and window must stay usable. The
        // window opens below; if setup turns out to be incomplete the
        // bootstrap brings the Setup tab up itself.
        Task { await launchFleet() }
        fleet.startPolling()
        // Check whether a LaunchAgent plist exists but points at a binary
        // that no longer exists (app removed without `kinhin daemon uninstall`).
        Task { @MainActor in fleet.detectStaleDaemonPlist() }
        // Sparkle's background checks (once a day, per SUScheduledCheckInterval).
        updates.startScheduledChecks()
        observeControllers()
        // Launch-mode surface selection: the main window opens unless the user
        // chose menu-bar-only or onboarding already took the stage (the
        // window's Setup tab is the launch surface until setup completes).
        if mode.showMainWindowAtLaunch {
            openMainWindow()
        }
        applyActivationPolicy()
    }

    // MARK: - Activation policy (normal app vs menu bar app)

    /// Syncs the process persona with the current surfaces: a visible main
    /// window (or a launch mode that is defined by the window) makes kinhin
    /// a regular app with a Dock icon and app menu; otherwise it is the
    /// classic accessory menu-bar app.
    func applyActivationPolicy() {
        let policy = activationPolicy(
            showingMainWindow: isMainWindowVisible,
            launchMode: AppPreferences.launchMode
        )
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
            Log.info("app", "activation policy → \(policy == .regular ? "regular" : "accessory")")
        }
    }

    // MARK: - Fleet wiring

    /// Launch: finds or installs the daemon. Whether its fleet starts is `autostart:`'s call, in the daemon.
    func launchFleet(defaults: UserDefaults = .standard) async {
        // An upgrade leaves the previous build's daemon running in memory; restart it onto this build.
        var daemonRestarted = false
        do {
            daemonRestarted = try await fleet.environment.restartStaleDaemon()
        } catch {
            Log.warn("app", "could not restart the daemon for this build: \(error.localizedDescription)")
        }
        let installs = await fleet.migrateAutoStart(in: defaults)
        await bootstrapFleet(installs: installs, daemonRestarted: daemonRestarted)
    }

    @discardableResult
    func bootstrapFleet(
        reopenSetupOnFailure: Bool = true, installs: Bool = true, daemonRestarted: Bool = false
    ) async -> FleetConnection {
        #if DEBUG
            // Screen-recording demo: a scripted fleet, no config, Keychain, daemon or forge touched.
            if let demo = DemoFleetServing.fromEnvironment() {
                fleet.service = demo
                setupIncomplete = false
                Log.info("app", "demo mode (KINHIN_DEMO): replaying a scripted fleet")
                return .attached
            }
        #endif
        let connection = await fleet.connectDaemon(installs: installs, daemonRestarted: daemonRestarted)
        setupIncomplete = connection == .needsSetup
        if setupIncomplete {
            Log.info("app", "setup incomplete — the guided setup opens")
            if reopenSetupOnFailure { openMainWindow() }
        }
        return connection
    }

    /// config.yaml for the launch gate, read through `ConfigStore`: nil when
    /// there is none yet (or it is blank), a failure when it exists but can't
    /// be read or parsed.
    nonisolated static func loadLaunchConfig(at url: URL = Paths.config) -> Result<KinhinConfig?, any Error> {
        Result {
            let yaml = try ConfigStore.text(at: url)
            guard !yaml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return try ConfigLoader.parse(yaml)
        }
    }

    // MARK: - Rendering

    /// Re-renders the menu-bar surfaces whenever the controllers change.
    /// AppKit menus aren't observable, so this is the one render path: it
    /// reads the controller state inside `withObservationTracking` and
    /// re-arms itself after every change.
    func observeControllers() {
        withObservationTracking {
            renderControllerState()
        } onChange: { [weak self] in
            // onChange fires before the mutation lands; hop so the re-read
            // sees the new value.
            Task { @MainActor [weak self] in self?.observeControllers() }
        }
    }

    /// Reads every observed property up front (before any early return), so
    /// the tracking never goes empty while the status item is absent.
    func renderControllerState() {
        _ = fleet.status
        _ = fleet.pendingFleetAction
        _ = fleet.unreachableReason
        _ = fleet.problems
        _ = updates.pendingVersion
        _ = updates.updateCardState
        _ = fleet.daemonMismatch
        renderFleetState()
        refreshUpdateItems()
    }
}
