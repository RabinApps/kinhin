import AppKit
import Foundation
import SwiftUI
import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// A RelayService with no network, Keychain or config file: accounts live in memory and every call is recorded.
final class FakeRelayBackend: Sendable {
    struct State {
        var accounts: [AccountConfig] = []
        var tokens: [String: String] = [:]
        var relays: Set<String> = []
        var signInResult: Result<RelayDeviceSignIn.SignedIn, Error> = .success(
            .init(
                server: RelayCredentials.defaultServer, machineID: "m_1", machineName: "godspeed", token: "kmt_1",
                workspaces: ["acme"]))
        var member: [RelayWorkspace] = [RelayWorkspace(id: "w1", name: "acme", slug: nil)]
        var others: [RelayWorkspace] = [RelayWorkspace(id: "w2", name: "side-projects", slug: nil)]
        var settings = RelayMachineSettings(
            sharing: .onlyMe, workspaces: ["w1"], cacheGb: 10, cacheTotalGb: 50, cacheDays: 7, dockerCacheGb: 20,
            localNetwork: false)
        var updates: [RelayMachineSettingsUpdate] = []
        var failUpdates = false
        /// The sign-in waits for approval until cancelled (to show the code).
        var holdsSignIn = false
        var opened: [URL] = []
        var cache = RelayRepoCache.Usage(repos: 3, bytes: 4_200_000_000)
        var clears = 0
    }

    let state = Mutex(State())

    var service: RelayService {
        RelayService(
            accounts: { self.state.withLock { $0.accounts } },
            token: { account in self.state.withLock { $0.tokens[account.name] } },
            probe: { address in self.state.withLock { $0.relays.contains(address) } },
            signIn: { _, onCode in
                await onCode(.init(userCode: "WDJB-MJHT", verificationURL: URL(string: "https://relay.test/device")!))
                if self.state.withLock({ $0.holdsSignIn }) { try await Task.sleep(for: .seconds(3600)) }
                return try self.state.withLock { $0.signInResult }.get()
            },
            save: { account, token in
                self.state.withLock {
                    $0.accounts.removeAll { $0.name == account.name }
                    $0.accounts.append(account)
                    $0.tokens[account.name] = token
                }
            },
            remove: { account in
                self.state.withLock {
                    $0.accounts.removeAll { $0.name == account.name }
                    $0.tokens[account.name] = nil
                }
            },
            info: { _, _ in RelayMachineInfo(json: ["machine": ["id": "m_1", "name": "godspeed"]]) },
            workspaces: { _, _ in
                self.state.withLock {
                    RelayMachineWorkspaces(
                        machine: .init(id: "m_1", name: "godspeed", sharing: "only_me"), workspaces: $0.member,
                        others: $0.others)
                }
            },
            setWorkspace: { _, _, id, member in
                self.state.withLock { state in
                    let all = state.member + state.others
                    if member {
                        state.member += all.filter { $0.id == id && !state.member.contains($0) }
                    } else {
                        state.member.removeAll { $0.id == id }
                    }
                    state.others = all.filter { !state.member.contains($0) }
                    return RelayMachineWorkspaces(
                        machine: .init(id: "m_1", name: "godspeed", sharing: "only_me"), workspaces: state.member,
                        others: state.others)
                }
            },
            settings: { _, _ in self.state.withLock { $0.settings } },
            updateSettings: { _, _, update in
                try self.state.withLock { state in
                    if state.failUpdates { throw RelayError.failed("the relay didn't answer") }
                    state.updates.append(update)
                    if let sharing = update.sharing { state.settings.sharing = sharing }
                    if let value = update.cacheTotalGb { state.settings.cacheTotalGb = value }
                    if let value = update.localNetwork { state.settings.localNetwork = value }
                    return state.settings
                }
            },
            jobs: { _, _ in nil },
            cacheUsage: { self.state.withLock { $0.cache } },
            clearCaches: {
                self.state.withLock {
                    let freed = $0.cache.bytes
                    $0.cache = RelayRepoCache.Usage(repos: 0, bytes: 0)
                    $0.clears += 1
                    return RelayRepoCache.ClearResult(toolCacheBytes: freed, dockerVolumes: 0)
                }
            })
    }

    @MainActor
    func model() -> RelayAccountModel {
        let model = RelayAccountModel(service: service)
        model.openURL = { url in self.state.withLock { $0.opened.append(url) } }
        return model
    }
}

@MainActor
func waitUntil(_ condition: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
    for _ in 0..<200 where !condition() {
        try? await Task.sleep(for: .milliseconds(10))  // polling a main-actor model; a cancelled sleep just ends early
    }
    XCTAssertTrue(condition(), "timed out waiting", file: file, line: line)
}

@MainActor
final class RelayAccountModelTests: XCTestCase {
    func testWithNoAccountTheCardOffersSignInAndNothingElse() {
        let model = FakeRelayBackend().model()
        model.reload()
        XCTAssertFalse(model.isSignedIn)
        XCTAssertEqual(model.load, .idle)
        XCTAssertEqual(model.signIn, .idle)
    }

    func testHostedSignInShowsTheCodeThenSavesTheAccountAndLoadsIt() async {
        let backend = FakeRelayBackend()
        let model = backend.model()
        var changed = 0
        var signedIn = 0
        model.onChanged = { changed += 1 }
        model.onSignedIn = { signedIn += 1 }
        model.signInHosted()
        await waitUntil { model.load == .loaded }
        XCTAssertEqual(backend.state.withLock { $0.opened.map(\.absoluteString) }, ["https://relay.test/device"])
        XCTAssertEqual(model.account?.name, "relay")
        XCTAssertEqual(model.account?.scope, "m_1")
        XCTAssertNil(model.account?.instance, "the hosted service is the default server")
        XCTAssertEqual(backend.state.withLock { $0.tokens["relay"] }, "kmt_1")
        XCTAssertEqual([changed, signedIn], [1, 1])
        XCTAssertEqual(model.subtitle, "relay.kinhin.dev · machine godspeed")
        XCTAssertEqual(model.allWorkspaces.map(\.name), ["acme", "side-projects"])
        XCTAssertEqual(model.memberCount, 1)
        XCTAssertEqual(model.settings?.sharing, .onlyMe)
        XCTAssertNil(model.trialDaysLeft, "no trial line until the relay reports one")
    }

    func testWhileWaitingTheSheetShowsTheCodeAndCancelEndsIt() async {
        let backend = FakeRelayBackend()
        backend.state.withLock { $0.holdsSignIn = true }
        let model = backend.model()
        model.signInHosted()
        await waitUntil { model.showsSignInSheet }
        XCTAssertEqual(model.signIn, .waiting(code: "WDJB-MJHT", url: URL(string: "https://relay.test/device")!))
        XCTAssertTrue(model.isSigningIn)
        model.cancelSignIn()
        XCTAssertEqual(model.signIn, .idle)
        XCTAssertFalse(model.isSignedIn)
    }

    func testAnExpiredCodeAndAnOldKinhinEndTheSignInWithTheirOwnStates() async {
        let backend = FakeRelayBackend()
        let model = backend.model()
        backend.state.withLock { $0.signInResult = .failure(RelayError.signInExpired) }
        model.signInHosted()
        await waitUntil { model.signIn == .expired }
        XCTAssertTrue(model.showsSignInSheet)
        backend.state.withLock { $0.signInResult = .failure(RelayError.updateRequired(minimum: "9.0.0")) }
        model.retrySignIn()
        await waitUntil {
            if case .updateRequired = model.signIn { return true }
            return false
        }
        XCTAssertFalse(model.isSignedIn)
        model.cancelSignIn()
        XCTAssertFalse(model.showsSignInSheet)
    }

    func testSelfHostChecksTheAddressBeforeSigningIn() async {
        let backend = FakeRelayBackend()
        let model = backend.model()
        model.startSelfHost()
        XCTAssertTrue(model.showsSelfHostSheet)
        model.selfHostAddress = "https://not-a-relay.example"
        model.signInSelfHosted()
        await waitUntil { model.selfHostError != nil }
        XCTAssertEqual(model.selfHostError, "That address didn't answer as a relay. Check it and try again.")
        XCTAssertTrue(model.showsSelfHostSheet, "the sheet stays up to fix the address")
        backend.state.withLock {
            $0.relays.insert("https://relay.example.com")
            $0.signInResult = .success(
                .init(
                    server: "https://relay.example.com", machineID: "m_2", machineName: "studio", token: "kmt_2",
                    workspaces: []))
        }
        model.selfHostAddress = " https://relay.example.com "
        model.signInSelfHosted()
        await waitUntil { model.isSignedIn }
        XCTAssertFalse(model.showsSelfHostSheet)
        XCTAssertEqual(model.account?.instance, "https://relay.example.com")
        XCTAssertEqual(model.serverLabel, "relay.example.com")
    }

    func testOpeningTheSelfHostDeployOpensAlchemy() {
        let backend = FakeRelayBackend()
        backend.model().openSelfHostDeploy()
        XCTAssertEqual(
            backend.state.withLock { $0.opened.map(\.absoluteString) },
            ["https://alchemy.new/?package=rabinapps/kinhin-relay"])
    }

    private func signedIn() async -> (FakeRelayBackend, RelayAccountModel) {
        let backend = FakeRelayBackend()
        backend.state.withLock {
            $0.accounts = [AccountConfig(name: "relay", forge: .kinhinRelay, scope: "m_1")]
            $0.tokens = ["relay": "kmt_1"]
        }
        let model = backend.model()
        model.reload()
        await waitUntil { model.load == .loaded }
        return (backend, model)
    }

    func testTickingAWorkspaceAndChangingSharingGoThroughTheRelay() async {
        let (backend, model) = await signedIn()
        model.setMember(RelayWorkspace(id: "w2", name: "side-projects", slug: nil), true)
        await waitUntil { model.memberCount == 2 }
        model.setSharing(.anyone)
        await waitUntil { model.settings?.sharing == .anyone }
        XCTAssertEqual(backend.state.withLock { $0.updates.last?.sharing }, .anyone)
        XCTAssertEqual(model.draft?.sharing, .anyone, "the settings form keeps the new sharing")
    }

    func testTheSettingsFormValidatesThenSavesOnlyItsOwnFields() async {
        let (backend, model) = await signedIn()
        XCTAssertFalse(model.hasSettingsChanges)
        model.draft?.cacheTotalGb = 5
        XCTAssertEqual(model.settingsError, "Couldn't save: the cache total must be at least the per-repo size.")
        model.saveSettings()
        XCTAssertTrue(backend.state.withLock { $0.updates.isEmpty }, "an invalid form is not sent")
        model.draft?.cacheTotalGb = 80
        model.draft?.localNetwork = true
        XCTAssertNil(model.settingsError)
        XCTAssertTrue(model.hasSettingsChanges)
        model.saveSettings()
        await waitUntil { !model.hasSettingsChanges }
        let update = backend.state.withLock { $0.updates.last }
        XCTAssertEqual(update?.cacheTotalGb, 80)
        XCTAssertEqual(update?.localNetwork, true)
        XCTAssertNil(update?.sharing, "sharing is saved by its own control")
    }

    func testAFailedChangeSaysSoAndKeepsTheForm() async {
        let (backend, model) = await signedIn()
        backend.state.withLock { $0.failUpdates = true }
        model.draft?.localNetwork = true
        model.saveSettings()
        await waitUntil { model.saveError != nil }
        XCTAssertEqual(model.saveError, "Couldn't save that change: Kinhin Relay: the relay didn't answer")
        XCTAssertTrue(model.hasSettingsChanges)
    }

    func testRemoveForgetsTheAccountAndTellsTheFleet() async {
        let (backend, model) = await signedIn()
        var changed = 0
        model.onChanged = { changed += 1 }
        model.remove()
        XCTAssertFalse(model.isSignedIn)
        XCTAssertNil(model.settings)
        XCTAssertTrue(backend.state.withLock { $0.accounts.isEmpty && $0.tokens.isEmpty })
        XCTAssertEqual(changed, 1)
    }

    /// An account removed outside the card (the CLI, or by hand) leaves the card offering a sign-in, and signing
    /// in again saves a fresh account and token under the same name.
    func testAnAccountRemovedElsewhereClearsTheCardAndSigningInAgainRecovers() async {
        let (backend, model) = await signedIn()
        backend.state.withLock {
            $0.accounts = []
            $0.tokens = [:]
        }
        model.reload()
        XCTAssertFalse(model.isSignedIn)
        XCTAssertEqual(model.load, .idle)
        XCTAssertNil(model.settings)
        XCTAssertEqual(model.machineName, "")
        model.signInHosted()
        await waitUntil { model.load == .loaded }
        XCTAssertEqual(backend.state.withLock { $0.accounts.map(\.name) }, ["relay"])
        XCTAssertEqual(backend.state.withLock { $0.tokens }, ["relay": "kmt_1"])
    }

    /// The settings form is bound to the draft, which goes away with the account. Drawing the form after that must
    /// not trap.
    func testRemovingTheAccountWhileItsSettingsShowDoesNotCrash() async {
        let (backend, model) = await signedIn()
        let host = NSHostingView(rootView: RelaySettingsCards(model: model).frame(width: 760))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered,
            defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        await waitUntil { model.cacheUsage != nil }
        backend.state.withLock {
            $0.accounts = []
            $0.tokens = [:]
        }
        model.reload()
        XCTAssertNil(model.draft)
        for _ in 0..<5 {
            host.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        window.close()
    }

    func testClearCachesEmptiesThemAndSaysWhatWent() async {
        let (backend, model) = await signedIn()
        model.refreshCacheUsage()
        await waitUntil { model.cacheUsage != nil }
        XCTAssertEqual(model.cacheSummary, "Caches on this Mac: 3 repos, 4.2 GB of tool caches.")
        model.clearCaches()
        await waitUntil { model.cacheStatus != nil }
        XCTAssertEqual(backend.state.withLock { $0.clears }, 1)
        XCTAssertEqual(model.cacheStatus, "Cleared 4.2 GB of tool caches and 0 Docker caches.")
        await waitUntil { model.cacheUsage?.repos == 0 }
        XCTAssertEqual(model.cacheSummary, "No repo has a tool cache on this Mac yet.")
    }
}
