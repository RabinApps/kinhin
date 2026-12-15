import AppKit
import Foundation
import KinhinKit
import Observation

/// State behind every Kinhin Relay surface of the app (`design/exports/accounts.png`, the Relay frames): the device
/// sign-in, the account card's workspaces and sharing, the Jobs card and the machine settings. One instance is shared
/// by the wizard, Accounts, Fleet and Settings, so a change on one shows on the others.
///
/// Relay is opt-in: with no kinhin-relay account in config.yaml the card offers sign-in and nothing else changes.
@MainActor
@Observable
final class RelayAccountModel {
    /// Where the sign-in stands. `waiting` shows the code; the others end it.
    enum SignIn: Equatable {
        case idle
        /// Checking a self-hosted address before signing in to it.
        case checking
        case waiting(code: String, url: URL)
        case failed(String)
        case expired
        case updateRequired(String)
    }

    /// The account card's state once an account exists.
    enum Load: Equatable {
        case idle, loading, loaded
        case failed(String)
    }

    @ObservationIgnored var service: RelayService
    /// Fired after an account is added or removed, so the fleet picks the change up.
    @ObservationIgnored var onChanged: (() -> Void)?
    /// Fired when a sign-in finishes (the wizard moves on to step 1).
    @ObservationIgnored var onSignedIn: (() -> Void)?
    /// Opens a page in the browser (tests record instead).
    @ObservationIgnored var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    /// Opens Settings, from the "update kinhin" sign-in failure.
    @ObservationIgnored var onOpenSettings: (() -> Void)?

    private(set) var account: AccountConfig?
    private(set) var signIn: SignIn = .idle
    /// The self-host sheet is up; `selfHostAddress` is its field.
    var showsSelfHostSheet = false
    var selfHostAddress = ""
    private(set) var selfHostError: String?

    private(set) var load: Load = .idle
    private(set) var machineName = ""
    private(set) var trialDaysLeft: Int?
    private(set) var workspaces: [RelayWorkspace] = []
    private(set) var otherWorkspaces: [RelayWorkspace] = []
    private(set) var settings: RelayMachineSettings?
    /// The last change's result, under the card ("Couldn't save that change…").
    private(set) var saveError: String?
    private(set) var saving = false
    /// The settings form's working copy; `saveSettings` sends it.
    var draft: RelayMachineSettings?

    private(set) var jobs: RelayJobList?
    private(set) var jobsError: String?

    /// The Relay caches on this Mac, for Settings' Clear Caches… row.
    private(set) var cacheUsage: RelayRepoCache.Usage?
    private(set) var clearingCaches = false
    /// What the last Clear Caches did.
    private(set) var cacheStatus: String?
    /// Clear Caches… asks first.
    var confirmsClearCaches = false

    @ObservationIgnored private var signInTask: Task<Void, Never>?
    /// The server the last sign-in went to (nil: the hosted service), for Start again.
    @ObservationIgnored private var lastServer: String?

    init(service: RelayService = .live()) {
        self.service = service
    }

    // MARK: - Derived

    var isSignedIn: Bool { account != nil }
    var isSigningIn: Bool {
        switch signIn {
        case .checking, .waiting: return true
        default: return false
        }
    }
    /// The sign-in sheet is up while there's a code to show or a failure to explain.
    var showsSignInSheet: Bool { signIn != .idle && signIn != .checking }

    /// The server the account signs in to, as the card's subtitle shows it ("relay.kinhin.dev").
    var serverLabel: String {
        let server = account?.instance ?? RelayCredentials.defaultServer
        return URL(string: server)?.host ?? server
    }

    var subtitle: String {
        machineName.isEmpty
            ? serverLabel
            : String(
                localized: "\(serverLabel) · machine \(machineName)", bundle: .l10n,
                comment: "Relay account card subtitle; the server's host name, then this Mac's machine name on it")
    }

    var memberCount: Int { workspaces.count }

    /// Whether the settings form has unsaved edits, and whether they are valid.
    var hasSettingsChanges: Bool { draft != nil && draft != settings }
    var settingsError: String? {
        guard let draft, draft.cacheTotalGb < draft.cacheGb else { return nil }
        return String(
            localized: "Couldn't save: the cache total must be at least the per-repo size.", bundle: .l10n,
            comment: "Relay settings validation error")
    }

    // MARK: - Loading

    /// Re-reads config.yaml, and the machine from the relay when an account exists.
    /// An account removed or replaced outside the card (the CLI, an edited config.yaml) clears what the card
    /// showed for it, so the card offers a sign-in instead of acting on an account that is gone.
    func reload() {
        let found: AccountConfig?
        do {
            found = try service.accounts().first
        } catch {
            Log.warn("relay", "could not read the Relay account: \(error.localizedDescription)")
            found = nil
        }
        if found != account { clearMachine() }
        account = found
        guard account != nil else { return }
        Task { await refresh() }
    }

    /// Forgets everything the card loaded for the last account.
    private func clearMachine() {
        load = .idle
        saveError = nil
        workspaces = []
        otherWorkspaces = []
        settings = nil
        draft = nil
        jobs = nil
        jobsError = nil
        trialDaysLeft = nil
        machineName = ""
    }

    func refresh() async {
        guard let account, let token = storedToken(account) else { return }
        load = .loading
        do {
            async let info = service.info(account, token)
            async let membership = service.workspaces(account, token)
            async let current = service.settings(account, token)
            let (machine, spaces, values) = try await (info, membership, current)
            machineName = machine.name.isEmpty ? spaces.machine.name : machine.name
            trialDaysLeft = machine.trialDaysLeft()
            workspaces = spaces.workspaces
            otherWorkspaces = spaces.others
            settings = values
            draft = values
            load = .loaded
        } catch {
            load = .failed(Self.describe(error))
        }
    }

    func refreshJobs() async {
        guard let account, let token = storedToken(account) else { return }
        do {
            jobs = try await service.jobs(account, token)
            jobsError = jobs == nil ? Self.jobsUnreadable : nil
        } catch {
            jobsError = Self.jobsUnreadable
        }
    }

    private static var jobsUnreadable: String {
        String(
            localized: "Couldn't load jobs from the relay. Showing the last list.", bundle: .l10n,
            comment: "Relay jobs card status when the list can't be fetched")
    }

    private func storedToken(_ account: AccountConfig) -> String? {
        do {
            return try service.token(account)
        } catch {
            load = .failed(error.localizedDescription)
            return nil
        }
    }

    // MARK: - Sign-in

    /// The hosted service's sign-in.
    func signInHosted() { startSignIn(server: nil) }

    /// Opens the alchemy.new deploy and the sheet that asks for the deployed relay's address.
    func startSelfHost() {
        selfHostError = nil
        showsSelfHostSheet = true
    }

    func openSelfHostDeploy() {
        if let url = RelayOnboarding.selfHostDeployURL { openURL(url) }
    }

    /// Checks the pasted address (https, or http on this Mac), then signs in to it.
    func signInSelfHosted() {
        // `localhost:3000` gets http://, a bare host name https://, the same as the CLI's --relay.
        let address = RelayOnboarding.serverAddress(selfHostAddress)
        guard !address.isEmpty else { return }
        signIn = .checking
        selfHostError = nil
        Task {
            guard await service.probe(address) else {
                signIn = .idle
                selfHostError = String(
                    localized: "That address didn't answer as a relay. Check it and try again.", bundle: .l10n,
                    comment: "Self-hosted relay address error")
                return
            }
            showsSelfHostSheet = false
            startSignIn(server: address)
        }
    }

    private func startSignIn(server: String?) {
        signInTask?.cancel()
        lastServer = server
        signIn = .checking
        let service = service
        signInTask = Task {
            do {
                let signedIn = try await service.signIn(server) { code in await self.showCode(code) }
                guard !Task.isCancelled else { return }
                try await finish(signedIn)
            } catch {
                // A cancelled sign-in was replaced or abandoned; whoever cancelled it set the state.
                guard !Task.isCancelled else { return }
                signIn = Self.ending(error)
            }
        }
    }

    private static func ending(_ error: Error) -> SignIn {
        switch error {
        case RelayError.signInExpired:
            return .expired
        case RelayError.updateRequired:
            return .updateRequired(
                String(
                    localized: "This relay needs a newer kinhin. Update kinhin from Settings, then sign in again.",
                    bundle: .l10n, comment: "Relay sign-in failure when kinhin is too old"))
        case is CancellationError:
            return .idle
        default:
            return .failed(describe(error))
        }
    }

    private func showCode(_ code: RelayDeviceSignIn.Code) {
        signIn = .waiting(code: code.userCode, url: code.verificationURL)
        openURL(code.verificationURL)
    }

    private func finish(_ signedIn: RelayDeviceSignIn.SignedIn) async throws {
        let account = AccountConfig(
            name: account?.name ?? RelayService.accountName, forge: .kinhinRelay, scope: signedIn.machineID,
            instance: signedIn.server == RelayCredentials.defaultServer ? nil : signedIn.server)
        try await service.save(account, signedIn.token)
        self.account = account
        machineName = signedIn.machineName
        signIn = .idle
        onChanged?()
        onSignedIn?()
        await refresh()
    }

    func cancelSignIn() {
        signInTask?.cancel()
        signInTask = nil
        signIn = .idle
    }

    /// Start again after an expired code or a failure.
    func retrySignIn() {
        let server = account?.instance ?? lastServer
        cancelSignIn()
        startSignIn(server: server)
    }

    func copyCode() {
        guard case .waiting(let code, _) = signIn else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    func openCodePage() {
        if case .waiting(_, let url) = signIn { openURL(url) }
    }

    // MARK: - Account changes

    func remove() {
        guard let account else { return }
        do {
            try service.remove(account)
        } catch {
            saveError = Self.describe(error)
            return
        }
        self.account = nil
        clearMachine()
        onChanged?()
    }

    func isMember(_ workspace: RelayWorkspace) -> Bool { workspaces.contains { $0.id == workspace.id } }

    /// Every workspace the card lists: the ones this Mac takes jobs from, then the others it could.
    var allWorkspaces: [RelayWorkspace] { workspaces + otherWorkspaces }

    func setMember(_ workspace: RelayWorkspace, _ member: Bool) {
        perform { service, account, token in
            let result = try await service.setWorkspace(account, token, workspace.id, member)
            self.workspaces = result.workspaces
            self.otherWorkspaces = result.others
        }
    }

    func setSharing(_ sharing: RelaySharing) {
        perform { service, account, token in
            let values = try await service.updateSettings(account, token, RelayMachineSettingsUpdate(sharing: sharing))
            self.settings = values
            self.draft?.sharing = values.sharing
        }
    }

    // MARK: - Caches on this Mac

    func refreshCacheUsage() {
        let service = service
        Task {
            let usage = await Task.detached { service.cacheUsage() }.value
            cacheUsage = usage
        }
    }

    /// Clears the Relay caches on this Mac (after `confirmsClearCaches`).
    func clearCaches() {
        guard !clearingCaches else { return }
        clearingCaches = true
        cacheStatus = nil
        let service = service
        Task {
            let result = await service.clearCaches()
            let freed = ByteCountFormatter.string(fromByteCount: result.toolCacheBytes, countStyle: .file)
            let count = result.dockerVolumes
            cacheStatus = String(
                localized: "Cleared \(freed) of tool caches and \(count) Docker caches.", bundle: .l10n,
                comment: "Relay settings, after Clear Caches; %1$@ is a size; plural by the number of Docker caches")
            clearingCaches = false
            cacheUsage = await Task.detached { service.cacheUsage() }.value
        }
    }

    /// "Caches on this Mac: 3 repos, 4.2 GB of tool caches."
    var cacheSummary: String? {
        guard let usage = cacheUsage else { return nil }
        guard usage.repos > 0 else {
            return String(
                localized: "No repo has a tool cache on this Mac yet.", bundle: .l10n,
                comment: "Relay settings, Clear Caches row with nothing cached")
        }
        let used = ByteCountFormatter.string(fromByteCount: usage.bytes, countStyle: .file)
        let count = usage.repos
        return String(
            localized: "Caches on this Mac: \(count) repos, \(used) of tool caches.", bundle: .l10n,
            comment: "Relay settings, Clear Caches row; plural by the number of repos; %2$@ is a size")
    }

    func saveSettings() {
        guard let draft, settingsError == nil else { return }
        let update = RelayMachineSettingsUpdate(
            cacheGb: draft.cacheGb, cacheTotalGb: draft.cacheTotalGb, cacheDays: draft.cacheDays,
            dockerCacheGb: draft.dockerCacheGb, localNetwork: draft.localNetwork)
        perform { service, account, token in
            let values = try await service.updateSettings(account, token, update)
            self.settings = values
            self.draft = values
        }
    }

    private func perform(
        _ change: @escaping @MainActor (RelayService, AccountConfig, String) async throws -> Void
    ) {
        guard let account, let token = storedToken(account) else { return }
        saving = true
        saveError = nil
        let service = service
        Task {
            do {
                try await change(service, account, token)
            } catch {
                saveError = String(
                    localized: "Couldn't save that change: \(Self.describe(error))", bundle: .l10n,
                    comment: "Relay account card error; %@ is the reason")
            }
            saving = false
        }
    }

    private static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
