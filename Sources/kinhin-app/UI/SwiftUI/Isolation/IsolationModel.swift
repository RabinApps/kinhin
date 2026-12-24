import Foundation
import KinhinKit
import Observation

/// State behind the Isolation page: every value comes from config.yaml or from the code that enforces it
/// (`IsolationPolicy`, `SandboxPolicy`, `SandboxRequirements`). Only an account's level is written.
@MainActor
@Observable
final class IsolationModel {
    @ObservationIgnored var configURL = Paths.config
    @ObservationIgnored var probe: @Sendable () async throws -> [SandboxRequirements.Check] = {
        try await SandboxRequirements().probe().checks
    }
    @ObservationIgnored var sandboxUserProbe: @Sendable () async throws -> SandboxUserReadiness = {
        try await SandboxUserReadiness.probe()
    }
    /// Whether an administrator allowed sandboxes as the user's own account (`OwnUserSandboxPolicy`).
    @ObservationIgnored var ownUserProbe: @Sendable () -> Bool = { OwnUserSandboxPolicy.system.isAllowed }
    /// Asks macOS for an administrator and has the kinhin CLI change it as root.
    @ObservationIgnored var changeOwnUser: @Sendable (Bool) async throws -> Void = {
        try await OwnUserSandboxPolicy.change(allowed: $0)
    }
    /// Whether doctor finds a `runsc` runtime (gVisor). Nil until doctor reports it.
    /// Whether this host has the `runsc` binary (`ContainerSandbox.gvisor`), read locally with no sudo. Nil until
    /// it has been read.
    @ObservationIgnored var gvisorProbe: @Sendable () async -> Bool? = { ContainerSandbox.gvisor.isInstalled }
    /// Whether this Mac can make an ephemeral per-task macOS user, from doctor. Nil until doctor reports it.
    @ObservationIgnored var ephemeralUserProbe: @Sendable () async -> Bool? = { nil }
    @ObservationIgnored var onOpenConfig: () -> Void = {}
    @ObservationIgnored var onChanged: (() -> Void)?

    private(set) var config: KinhinConfig?
    private(set) var configError: String?
    /// Nil while the sandbox requirements are being probed.
    private(set) var checks: [SandboxRequirements.Check]?
    /// Nil while the sandbox users are being looked for.
    private(set) var sandboxUser: SandboxUserReadiness?
    /// Why the last change to an account's level was not written.
    private(set) var saveStatus: StatusLine?
    /// Off until read, which is also the default.
    private(set) var ownUserAllowed = false
    /// The administrator prompt is up.
    private(set) var changingOwnUser = false
    private(set) var ownUserStatus: StatusLine?
    var profile = SandboxProfile.generic
    /// Nil while doctor hasn't reported it.
    private(set) var gvisorDetected: Bool?
    private(set) var ephemeralUsersAvailable: Bool?

    var engineMissing: Bool { checks?.contains { !$0.ok } ?? false }

    private func loadConfig() {
        do {
            config =
                FileManager.default.fileExists(atPath: configURL.path)
                ? try ConfigLoader.load(from: configURL) : nil
            configError = nil
        } catch {
            config = nil
            configError = error.localizedDescription
        }
    }

    func reload() async {
        saveStatus = nil
        loadConfig()
        do {
            checks = try await probe()
        } catch {
            // Only cancellation throws; the next load probes again.
            checks = nil
        }
        await checkSandboxUser()
        gvisorDetected = await gvisorProbe()
        ephemeralUsersAvailable = await ephemeralUserProbe()
    }

    /// Turns sandboxes as the user's own account on or off. macOS asks for an administrator first; a cancelled or
    /// failed prompt leaves the setting as it was, and the switch shows what the file says, not what was asked.
    func setOwnUser(allowed: Bool) async {
        guard !changingOwnUser, allowed != ownUserAllowed else { return }
        changingOwnUser = true
        ownUserStatus = nil
        do {
            try await changeOwnUser(allowed)
        } catch {
            ownUserStatus = StatusLine(
                text: String(
                    localized: "Not changed — \(error.localizedDescription)", bundle: .l10n,
                    comment: "Isolation page, own-user sandbox switch; %@ is the error's description"),
                style: .error)
        }
        ownUserAllowed = ownUserProbe()
        changingOwnUser = false
    }

    /// Again whenever the app comes back to the front, which is after a command was run in Terminal.
    func checkSandboxUser() async {
        ownUserAllowed = ownUserProbe()
        do {
            sandboxUser = try await sandboxUserProbe()
        } catch {
            // Only cancellation throws; the next load probes again.
            sandboxUser = nil
        }
    }

    // MARK: - Accounts

    struct AccountRow: Identifiable, Equatable {
        var id: String { name }
        let name: String
        let forge: ForgeID
        /// The account's own `isolation:`; nil follows the fleet.
        let isolation: IsolationMode?
        /// `strict` starts no runner for it.
        let refused: Bool
    }

    var accounts: [AccountRow] {
        (config?.accounts ?? []).map { account in
            AccountRow(
                name: account.name, forge: account.forge, isolation: account.isolation,
                refused: config?.strictRefuses(account: account.name) ?? false)
        }
    }

    /// Writes an account's `isolation:` to config.yaml.
    func setIsolation(_ mode: IsolationMode?, account: String) {
        do {
            try AccountsConfigEditor.setIsolation(mode, account: account, at: configURL)
            saveStatus = nil
        } catch {
            saveStatus = .notSaved(error)
            return
        }
        loadConfig()
        onChanged?()
    }

    // MARK: - Policies

    /// The fleet-wide setting; unset means `strict`.
    var fleetMode: IsolationMode { config?.isolation ?? .strict }

    /// The fleet-wide setting as written in config.yaml, and what unset means.
    var fleetSetting: String {
        config?.isolation?.rawValue
            ?? String(localized: "not set (strict)", bundle: .l10n, comment: "Isolation page: no fleet-wide setting")
    }

    struct Override: Identifiable, Equatable {
        let id: String
        let label: String
        let mode: IsolationMode
    }

    /// The projects and routes that choose a mode of their own.
    var overrides: [Override] {
        var result: [Override] = []
        for project in config?.projects ?? [] {
            guard let mode = project.isolation else { continue }
            let label = String(
                localized: "Project \(project.pattern)", bundle: .l10n,
                comment: "Isolation page row; %@ is a repository pattern")
            result.append(Override(id: "project \(project.pattern)", label: label, mode: mode))
        }
        for route in config?.runtimes?.routes ?? [] {
            guard let mode = route.isolation else { continue }
            let label = String(
                localized: "Route \(route.pattern)", bundle: .l10n,
                comment: "Isolation page row; %@ is a repository or workflow pattern")
            result.append(Override(id: "route \(route.pattern)", label: label, mode: mode))
        }
        return result
    }

    var runnerSandbox: Bool { config?.runnerSandbox == true }

    /// `runner_sandbox` is on but every runner is `strict`, so no guest is shared and nothing is sandboxed.
    var runnerSandboxIdle: Bool {
        runnerSandbox && (config?.runnerIsolationModes.allSatisfy { $0 == .strict } ?? false)
    }

    var unisolatedTasks: [String] { (config?.tasks ?? []).filter { $0.runMode == .unisolated }.map(\.name) }

    /// What the sandbox policy of the shown profile allows, built by the code that builds it for a run, with a
    /// placeholder run folder.
    var sandboxPolicy: SandboxPolicy {
        let directory = SandboxTaskDirectory(root: URL(fileURLWithPath: "/<run>"))
        return SandboxPolicy.make(profile, directory: directory, host: SandboxHost.current())
    }
}
