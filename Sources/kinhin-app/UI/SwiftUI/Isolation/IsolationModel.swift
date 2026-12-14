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
    /// Why the last change to `strict_runners_per_vm` was not written.
    private(set) var strictRunnersStatus: StatusLine?
    var profile = SandboxProfile.generic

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
        strictRunnersStatus = nil
        loadConfig()
        do {
            checks = try await probe()
        } catch {
            // Only cancellation throws; the next load probes again.
            checks = nil
        }
        await checkSandboxUser()
    }

    /// Again whenever the app comes back to the front, which is after a command was run in Terminal.
    func checkSandboxUser() async {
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

    // MARK: - Runners per strict VM

    static let strictRunnersRange = 1...8

    /// `strict_runners_per_vm` as written (1 when unset).
    var strictRunners: Int { config?.strictRunnersPerVM ?? 1 }

    /// What the fleet does: 1 while an account that can't share a VM holds it down.
    var strictRunnersInForce: Int { config?.strictRunnersPerVMInForce ?? 1 }

    /// The accounts that hold every `strict` VM to one runner, as "name (Forge)".
    var strictRunnersHeldBy: [String] {
        (config?.accountsHoldingStrictToOneRunner ?? []).map { "\($0.name) (\($0.forge.displayName))" }
    }

    /// Writes `strict_runners_per_vm` to config.yaml, clamped to 1...8.
    func setStrictRunners(_ count: Int) {
        let count = min(max(count, Self.strictRunnersRange.lowerBound), Self.strictRunnersRange.upperBound)
        guard count != strictRunners else { return }
        do {
            try GeneralConfigEditor.apply(.strictRunnersPerVM(count), to: configURL)
            strictRunnersStatus = nil
        } catch {
            strictRunnersStatus = .notSaved(error)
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
