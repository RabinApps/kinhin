import SwiftUI
import XCTest

@testable import KinhinKit
@testable import kinhin_app

extension UICaptureTests {
    /// The Kinhin Relay surfaces against a fake relay (design: the relay frames on Setup & Menu, Accounts, Fleet and
    /// Settings): the welcome choice, the account card signed in and out, the Fleet card, the settings and both
    /// sign-in sheets.
    func relaySheets() async -> [(String, AnyView)] {
        let backend = FakeRelayBackend()
        backend.state.withLock {
            $0.accounts = [AccountConfig(name: "relay", forge: .kinhinRelay, scope: "m_1")]
            $0.tokens = ["relay": "kmt_1"]
        }
        let relay = backend.model()
        relay.reload()
        await waitUntil("the Relay account loads") { relay.load == .loaded }
        let busy = RelayAccountStatus(
            account: "relay", connected: true, paused: false, pausedBy: nil, queued: 0, running: 1, waiting: 3,
            spilledLastHour: 2, error: nil, oldestWaitingSince: Date().addingTimeInterval(-240))
        let signedOut = FakeRelayBackend().model()
        let wizard = WizardModel(relay: FakeRelayBackend().model())
        let holding = FakeRelayBackend()
        holding.state.withLock { $0.holdsSignIn = true }
        let waiting = holding.model()
        waiting.signInHosted()
        await waitUntil("the sign-in code shows") { waiting.showsSignInSheet }
        let selfHost = FakeRelayBackend().model()
        selfHost.startSelfHost()
        return [
            ("relay-choice", AnyView(RelayChoiceView(wizard: wizard).frame(width: 820, height: 640))),
            ("relay-account", AnyView(RelayAccountCard(model: relay).frame(width: 760))),
            ("relay-account-signed-out", AnyView(RelayAccountCard(model: signedOut).frame(width: 760))),
            (
                "relay-fleet",
                AnyView(
                    RelayFleetCard(status: busy, server: "relay.kinhin.dev", onRaiseCapacity: {}).frame(width: 760))
            ),
            ("relay-settings", AnyView(RelaySettingsCards(model: relay).frame(width: 760))),
            ("relay-code", AnyView(RelayCodeSheet(model: waiting))),
            ("relay-self-host", AnyView(RelaySelfHostSheet(model: selfHost))),
        ]
    }
}
