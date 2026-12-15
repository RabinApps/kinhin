import KinhinKit
import XCTest

@testable import kinhin_app

@MainActor
final class WizardModelTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        useFakeRuntimeProbes()
    }

    private func makeWizard() -> WizardModel {
        let model = WizardModel(defaults: UserDefaults(suiteName: "kinhin-wizard-\(UUID().uuidString)") ?? .standard)
        model.mac.autoEnableLinuxRuntime = false
        // Hermetic: forms read a scratch config, never the real one.
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-wizard-\(UUID().uuidString).yaml")
        model.mac.configURL = scratch
        model.connect.configURL = scratch
        model.connect.hasStoredToken = { _ in false }
        return model
    }

    nonisolated func testForgeNamesListEveryForgeInOfferOrder() {
        // A locale-aware "or" list: English reads "…, Azure DevOps, or Bitbucket".
        XCTAssertEqual(
            WizardModel.forgeNames,
            ["GitHub", "GitLab", "Gitea", "Forgejo", "Buildkite", "Azure DevOps", "Bitbucket"]
                .formatted(.list(type: .or, width: .standard)))
        XCTAssertTrue(WizardModel.forgeNames.hasPrefix("GitHub, GitLab, Gitea, Forgejo, Buildkite, Azure DevOps"))
    }

    func testStepTitlesAndSubtitlesFollowTheDesign() {
        XCTAssertEqual(
            WizardModel.Step.allCases.map(\.title), ["Connect your code", "Get this Mac ready", "Review & Start"])
        XCTAssertEqual(
            WizardModel.Step.connect.subtitle,
            "Pick every forge kinhin should serve and paste a token. It stays in your Keychain.")
        XCTAssertEqual(
            WizardModel.Step.mac.subtitle, "Install what you need to run jobs. You can add more later in Runtimes.")
        XCTAssertEqual(
            WizardModel.Step.review.subtitle,
            "Check the summary, then start. Change any of it later in Accounts and Runtimes.")
    }

    // MARK: - The first screen

    func testSetupOpensOnTheChoiceAndSingleHostRunsTheWizardUnchanged() {
        let model = makeWizard()
        XCTAssertTrue(model.choosing, "setup opens on Single host / Multi-host")
        model.chooseSingleHost()
        XCTAssertFalse(model.choosing)
        XCTAssertEqual(model.path, .singleHost)
        XCTAssertEqual(model.header, "Step 1 of 3 — Connect your code")
        XCTAssertTrue(model.currentBlockers[0].contains("Connect"))
        model.back()
        XCTAssertTrue(model.choosing, "Back from step 1 returns to the choice")
    }

    func testTheHostedRelayPathSignsInThenStepOneIsTheRelayAccount() async {
        let backend = FakeRelayBackend()
        let model = WizardModel(
            defaults: UserDefaults(suiteName: "kinhin-wizard-\(UUID().uuidString)") ?? .standard,
            relay: backend.model())
        model.mac.autoEnableLinuxRuntime = false
        model.chooseHostedRelay()
        XCTAssertTrue(model.choosing, "the choice stays up until the sign-in finishes")
        await waitUntil { !model.choosing }
        XCTAssertEqual(model.path, .relay)
        XCTAssertEqual(model.step, .connect)
        XCTAssertEqual(model.header, "Step 1 of 3 — Connect your relay")
        XCTAssertEqual(model.subtitle, "Jobs come through the relay, so this step needs no forge token.")
        XCTAssertTrue(model.currentBlockers.isEmpty, "a signed-in relay needs no forge token")
    }

    func testTheRelayPathBlocksStepOneUntilSignedIn() {
        let backend = FakeRelayBackend()
        let model = WizardModel(
            defaults: UserDefaults(suiteName: "kinhin-wizard-\(UUID().uuidString)") ?? .standard,
            relay: backend.model())
        model.chooseSelfHostedRelay()
        XCTAssertTrue(model.relay.showsSelfHostSheet)
        XCTAssertEqual(
            backend.state.withLock { $0.opened.map(\.absoluteString) },
            ["https://alchemy.new/?package=rabinapps/kinhin-relay"])
        model.show(.connect)
        XCTAssertEqual(model.currentBlockers, ["Sign this Mac in to a relay (step 1)."])
    }

    func testAnExistingRelayAddressSignsInFromTheChooseScreen() async {
        let backend = FakeRelayBackend()
        backend.state.withLock { $0.relays = ["http://localhost:3000"] }
        let model = WizardModel(
            defaults: UserDefaults(suiteName: "kinhin-wizard-\(UUID().uuidString)") ?? .standard,
            relay: backend.model())
        model.mac.autoEnableLinuxRuntime = false
        model.relay.selfHostAddress = "localhost:3000"
        model.signInToExistingRelay()
        await waitUntil { !model.choosing }
        XCTAssertEqual(model.path, .relay)
        XCTAssertEqual(model.step, .connect)
        XCTAssertFalse(model.relay.showsSelfHostSheet, "an address typed on the choose screen needs no sheet")
        XCTAssertEqual(
            backend.state.withLock { $0.opened.map(\.absoluteString) }, ["https://relay.test/device"],
            "only the code page opens, never alchemy.new")
    }

    func testThreeStepsEndingInReviewAndStart() {
        XCTAssertEqual(WizardModel.Step.allCases, [.connect, .mac, .review])
        XCTAssertEqual(WizardModel.Step.review.title, "Review & Start")
        let model = makeWizard()
        XCTAssertEqual(model.header, "Step 1 of 3 — Connect your code")
        model.skip()
        model.skip()
        XCTAssertEqual(model.step, .review)
        XCTAssertEqual(model.nextTitle, "Start fleet")
        XCTAssertFalse(model.canSkip, "setup can't be left early")
        XCTAssertFalse(model.tuneItExpanded, "Capacity and Toolchains stay folded away by default")
    }

    func testContinueIsDisabledWhileTheStepHasBlockersAndSaysWhy() {
        let model = makeWizard()
        XCTAssertFalse(model.canContinue)
        XCTAssertEqual(model.currentBlockers.count, 1)
        XCTAssertTrue(model.currentBlockers[0].contains("Connect"))
        model.next()
        XCTAssertEqual(model.step, .connect, "Continue does nothing while blocked; the view shows why instead")
        model.skip()
        XCTAssertEqual(model.step, .mac, "Skip for now still moves on")
    }

    func testMacStepBlocksUntilReadyAndAnImageBeingPreparedCounts() {
        let model = makeWizard()
        model.show(.mac)
        XCTAssertFalse(model.canContinue)
        XCTAssertTrue(model.currentBlockers[0].contains("run jobs on"))

        model.mac.setPreparingImageForTesting(true)
        XCTAssertTrue(model.canContinue, "the image keeps preparing in the background after Start")
        model.mac.setPreparingImageForTesting(false)

        model.mac.setTartReadyForTesting(true)
        XCTAssertTrue(model.canContinue)
    }

    func testReviewBlockersAreEveryOutstandingItem() {
        let model = makeWizard()
        model.show(.review)
        XCTAssertEqual(model.blockers(for: .review), model.missingItems)
        XCTAssertEqual(model.missingItems.count, 2)
        model.mac.setPreparingImageForTesting(true)
        XCTAssertEqual(model.missingItems.count, 1)
        model.refreshSummary()
        XCTAssertTrue(model.summaryText.contains("\(ImagePrepCost.macOSDiskGB) GB"))
        XCTAssertTrue(model.summaryText.contains("background"))
    }

    func testImagePrepCostNoticeStatesDiskAndTimeUpFront() {
        XCTAssertTrue(ImagePrepCost.notice.contains("60 GB"))
        XCTAssertTrue(ImagePrepCost.notice.contains(ImagePrepCost.macOSTimeEstimate))
        XCTAssertTrue(ImagePrepCost.notice.contains("background"))
    }

    func testUntestedBadgeFollowsTheMaturityTable() {
        for forge in ForgeID.allCases {
            XCTAssertEqual(
                MaturityBadge(forge: forge).maturity.isExperimental,
                [.azuredevops, .buildkite, .bitbucket, .kinhinRelay].contains(forge), forge.rawValue)
        }
        XCTAssertEqual(Maturity.experimental.pickerSuffix, " (experimental)")
        XCTAssertEqual(MaturityBadge(runtime: .appleContainer).maturity, .liveTested)
        XCTAssertEqual(MaturityBadge(runtime: .docker).maturity, .liveTested)
        XCTAssertEqual(LinuxRuntimeSetup.tartLinux.maturity, .liveTested)
        XCTAssertEqual(LinuxRuntimeSetup.appleContainer.maturity, .liveTested)
        XCTAssertEqual(Maturity.untested.pickerSuffix, " (untested)")
        XCTAssertEqual(Maturity.liveTested.pickerSuffix, "")
    }
}
