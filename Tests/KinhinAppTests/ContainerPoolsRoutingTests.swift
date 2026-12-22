import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

/// Advanced → Routing's Container pools: one card per named pool with what it resolves to and whether its image is
/// built, and the sheet's add / edit plus Remove writing `container.pools:`. Driven through `RuntimesModel`'s state
/// and actions, so no test opens real UI; the image listing is injected.
@MainActor
final class ContainerPoolsRoutingTests: XCTestCase {
    private var configURL: URL!
    private var removalAnswer = true
    private var removalPrompts: [String] = []
    private var listings = 0

    private static let head = """
        accounts:
          - name: github
            forge: github
            scope: "acme"
        labels: [self-hosted, arm64]
        max_runners: 10

        """

    private static let twoPools =
        head + """
            container:
              cpus: 2
              memory_gb: 7
              pools:
                linux: { image: kinhin-ci-linux, labels: [linux], min_idle: 1 }
                big:
                  image: kinhin-ci-big
                  labels: [linux, big]
                  cpus: 4
                  memory_gb: 12
                  docker: true
                  max: 2
                  fleet_labels: false

            """

    /// `big` carries the mark (#170): it takes the jobs no pool's labels claim, ahead of `linux`'s one label.
    private static let markedDefault =
        head + """
            container:
              cpus: 2
              memory_gb: 7
              pools:
                linux: { image: kinhin-ci-linux, labels: [linux], min_idle: 1 }
                big: { image: kinhin-ci-big, labels: [linux, big], default: true }

            """

    override func setUp() async throws {
        try await super.setUp()
        useFakeRuntimeProbes()
        configURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-container-pools-\(UUID().uuidString).yaml")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: configURL)
        try await super.tearDown()
    }

    private func write(_ yaml: String) throws { try yaml.write(to: configURL, atomically: true, encoding: .utf8) }

    private func text() throws -> String { try String(contentsOf: configURL, encoding: .utf8) }

    /// A model on the scratch config, loaded (both passes), whose image listing returns `images` (nil: it fails).
    private func loadedModel(images: [String]? = ["kinhin-ci-linux:latest"]) async -> RuntimesModel {
        let model = RuntimesModel()
        model.configURL = configURL
        model.host = .macOS()
        model.listContainerImages = { [unowned self] in
            listings += 1
            guard let images else { throw ConfigEditError.unsupported("container image list failed") }
            return images
        }
        model.confirmRemoval = { [unowned self] title, _, _ in
            removalPrompts.append(title)
            return removalAnswer
        }
        model.presentNotice = { _, _ in }
        await model.reloadWithHealth()
        await model.containerPoolImageListing?.value
        return model
    }

    // MARK: - Cards

    func testEachPoolHasACardSayingWhatItResolvesToAndWhetherItIsBuilt() async throws {
        try write(Self.twoPools)
        let model = await loadedModel()
        XCTAssertTrue(model.showsContainerPools)
        let rows = model.containerPoolRows
        XCTAssertEqual(rows.map(\.id), ["big", "linux"])

        let big = try XCTUnwrap(rows.first { $0.id == "big" })
        XCTAssertEqual(big.built, false)
        XCTAssertFalse(big.isDefault)
        XCTAssertTrue(rows.allSatisfy(\.isEnabled), "both pools are on: no Off on their cards")
        XCTAssertFalse(big.isMarked, "no pool carries default: true")
        for fact in [
            "labels: linux, big, kinhin-container-big", "4 vCPU · 12 GB", "at most 2 at once", "Docker on",
            "image: kinhin-ci-big", "kinhin image prepare --container --pool big",
        ] {
            XCTAssertTrue(big.detail.contains(fact), "\(fact) missing from:\n\(big.detail)")
        }
        XCTAssertEqual(RuntimesModel.builtChip(big.built)?.style, .warn)

        let linux = try XCTUnwrap(rows.first { $0.id == "linux" })
        XCTAssertEqual(linux.built, true, "kinhin-ci-linux matches kinhin-ci-linux:latest")
        XCTAssertTrue(linux.isDefault, "the pool with the fewest labels takes unmatched jobs")
        XCTAssertFalse(linux.isMarked, "it takes them by the rule, not by a mark")
        for fact in ["2 vCPU · 7 GB", "min idle 1", "Docker off", "takes unmatched jobs (fewest labels)"] {
            XCTAssertTrue(linux.detail.contains(fact), "\(fact) missing from:\n\(linux.detail)")
        }
        XCTAssertFalse(linux.detail.contains("at most"), "no max: no limit shown")
        XCTAssertEqual(RuntimesModel.builtChip(linux.built)?.style, .ok)
    }

    /// The card says a mark is a mark: the marked pool takes the jobs by choice, not by having the fewest labels.
    func testTheMarkedPoolCardShowsTheMarkNotTheRule() async throws {
        try write(Self.markedDefault)
        let model = await loadedModel()
        let big = try XCTUnwrap(model.containerPoolRows.first { $0.id == "big" })
        XCTAssertTrue(big.isMarked, "the pool's own default: true")
        XCTAssertTrue(big.isDefault, "and where the unclaimed jobs go")
        XCTAssertTrue(big.detail.contains("takes unmatched jobs"), big.detail)
        XCTAssertFalse(big.detail.contains("fewest labels"), "a mark is not the fallback rule:\n\(big.detail)")

        let linux = try XCTUnwrap(model.containerPoolRows.first { $0.id == "linux" })
        XCTAssertFalse(linux.isMarked)
        XCTAssertFalse(linux.isDefault, "the one-label pool no longer catches them")
        XCTAssertFalse(linux.detail.contains("takes unmatched jobs"), linux.detail)
    }

    /// A marked pool that is off keeps its tick but claims nothing, and its card says it is off (#170).
    func testAMarkedPoolThatIsOffClaimsNoJobs() async throws {
        try write(
            Self.head + """
                container:
                  cpus: 2
                  memory_gb: 7
                  pools:
                    big: { image: kinhin-ci-big, labels: [linux, big], default: true, enabled: false }
                    idle: { image: kinhin-ci-idle, labels: [linux, idle], enabled: false }
                    linux: { image: kinhin-ci-linux, labels: [linux] }

                """)
        let model = await loadedModel()
        let rows = model.containerPoolRows

        let big = try XCTUnwrap(rows.first { $0.id == "big" })
        XCTAssertTrue(big.isMarked, "the mark is kept for when the pool comes back")
        XCTAssertFalse(big.isEnabled)
        XCTAssertFalse(big.isDefault)
        XCTAssertFalse(big.detail.contains("takes unmatched jobs"), big.detail)
        XCTAssertTrue(
            big.detail.contains("takes no jobs, and the Default mark applies again when it is back on."), big.detail)
        XCTAssertFalse(big.detail.contains("Off:"), "the chip says Off; the detail line does not repeat it")

        let idle = try XCTUnwrap(rows.first { $0.id == "idle" })
        XCTAssertFalse(idle.isEnabled)
        XCTAssertTrue(idle.detail.contains("takes no jobs, and its runners drain."), idle.detail)
        XCTAssertFalse(idle.detail.contains("Not built yet"), "an off pool's jobs do not wait for it")

        let linux = try XCTUnwrap(rows.first { $0.id == "linux" })
        XCTAssertTrue(linux.isEnabled)
        XCTAssertTrue(linux.isDefault, "the pool that takes jobs takes them by the rule")
        XCTAssertFalse(linux.isMarked)
        XCTAssertTrue(linux.detail.contains("takes unmatched jobs (fewest labels)"), linux.detail)
        XCTAssertFalse(linux.detail.contains("takes no jobs"), linux.detail)
    }

    /// While every pool is off, section resolution still names one; no card may claim the unclaimed jobs then.
    func testNoCardClaimsTheUnmatchedJobsWhileEveryPoolIsOff() async throws {
        try write(
            Self.head + """
                container:
                  cpus: 2
                  memory_gb: 7
                  pools:
                    big: { image: kinhin-ci-big, labels: [linux, big], default: true, enabled: false }
                    linux: { image: kinhin-ci-linux, labels: [linux], enabled: false }

                """)
        let model = await loadedModel()
        let rows = model.containerPoolRows
        XCTAssertEqual(rows.count, 2)
        XCTAssertFalse(rows.contains(where: \.isDefault), "no pool takes jobs, so none takes the unclaimed ones")

        let big = try XCTUnwrap(rows.first { $0.id == "big" })
        XCTAssertTrue(big.isMarked, "the mark is kept")
        XCTAssertFalse(big.detail.contains("takes unmatched jobs"), big.detail)
        XCTAssertTrue(big.detail.contains("takes no jobs"), big.detail)
    }

    // MARK: - The card's Default checkbox

    func testTheCardsDefaultCheckboxSetsAndClearsTheMark() async throws {
        try write(Self.twoPools)
        let model = await loadedModel()
        var edits = 0
        model.onChanged = { edits += 1 }

        model.setContainerPoolDefault(name: "big", on: true)
        var container = try XCTUnwrap(ConfigLoader.parse(text(), host: .macOS()).container)
        XCTAssertTrue(container.pool(named: "big").isDefault, "the card writes default: true")
        XCTAssertEqual(container.defaultPool.name, "big", "the mark beats linux's one label")
        XCTAssertEqual(edits, 1)
        await model.reloadWithHealth()
        XCTAssertEqual(model.containerPoolRows.first { $0.id == "big" }?.isMarked, true, "the card follows the file")

        model.setContainerPoolDefault(name: "big", on: false)
        container = try XCTUnwrap(ConfigLoader.parse(text(), host: .macOS()).container)
        XCTAssertFalse(container.pool(named: "big").isDefault, "cleared")
        XCTAssertFalse(try text().contains("default:"), "the key is left out, not written as default: false")
        XCTAssertEqual(container.defaultPool.name, "linux", "no mark: the fewest-labels rule decides again")
        XCTAssertEqual(edits, 2)
    }

    func testMarkingAnotherPoolMovesTheMark() async throws {
        try write(Self.markedDefault)
        let model = await loadedModel()
        model.setContainerPoolDefault(name: "linux", on: true)
        let container = try XCTUnwrap(ConfigLoader.parse(text(), host: .macOS()).container)
        XCTAssertTrue(container.pool(named: "linux").isDefault)
        XCTAssertFalse(container.pool(named: "big").isDefault, "one pool is the default: the mark moves")
        XCTAssertEqual(container.defaultPool.name, "linux")
    }

    func testAPoolWhoseImageTheLastListingDidNotCheckShowsNoChip() async throws {
        try write(Self.twoPools)
        let model = await loadedModel()
        // As if big was added, renamed or pointed at another image after the listing answered.
        model.builtContainerImages?["kinhin-ci-big"] = nil
        let big = try XCTUnwrap(model.containerPoolRows.first { $0.id == "big" })
        XCTAssertNil(big.built, "unknown until the next listing, not an earlier pool's answer")
        XCTAssertEqual(model.containerPoolRows.first { $0.id == "linux" }?.built, true)
    }

    func testAnAmd64PoolCardShowsItsPlatform() {
        var pool = KinhinConfig.ContainerConfig.Pool(name: "x64", image: "kinhin-ci-x64", labels: ["linux"])
        XCTAssertFalse(
            RuntimesModel.containerPoolRow(pool, built: true, isDefault: false).detail.contains("linux/"),
            "arm64, the default, is not called out")
        pool.platform = .amd64
        XCTAssertTrue(
            RuntimesModel.containerPoolRow(pool, built: true, isDefault: false).detail.contains("linux/amd64"))
    }

    func testAFailedImageListingMarksNoPool() async throws {
        try write(Self.twoPools)
        let model = await loadedModel(images: nil)
        XCTAssertEqual(model.containerPoolRows.map(\.built), [nil, nil], "unknown, not every pool unbuilt")
        XCTAssertNil(RuntimesModel.builtChip(nil))
    }

    func testASectionWithoutPoolsHasNoCardsAndListsNothing() async throws {
        try write(Self.head + "container:\n  image: kinhin-ci-linux\n")
        let model = await loadedModel()
        XCTAssertTrue(model.showsContainerPools, "the section still offers Add Container Pool…")
        XCTAssertEqual(model.containerPoolRows, [])
        XCTAssertEqual(listings, 0)
    }

    func testWithoutAppleContainerTheSectionIsHidden() async throws {
        try write(Self.head)
        let model = await loadedModel()
        XCTAssertFalse(model.showsContainerPools)
    }

    // MARK: - Add / edit

    func testAddingAPoolWritesIt() async throws {
        try write(Self.twoPools)
        let model = await loadedModel()
        var edits = 0
        model.onChanged = { edits += 1 }
        model.addContainerPoolClicked()
        let offer = try XCTUnwrap(model.containerPoolOffer)
        XCTAssertNil(offer.original)
        XCTAssertFalse(offer.isFirstPool)
        XCTAssertEqual(offer.defaults.cpus, 2, "the placeholders show the section's values")

        var draft = ContainerPoolDraft()
        draft.name = "gpu"
        draft.labels = "gpu"
        draft.image = "kinhin-ci-gpu"
        draft.cpus = "3"
        model.confirmContainerPool(draft)
        XCTAssertNil(model.containerPoolOffer, "the sheet closes after a successful write")
        XCTAssertEqual(edits, 1)
        let container = try XCTUnwrap(ConfigLoader.parse(text(), host: .macOS()).container)
        XCTAssertEqual(container.pools.map(\.name), ["big", "gpu", "linux"])
        XCTAssertEqual(container.pool(named: "gpu").cpus, 3)
        XCTAssertEqual(container.pool(named: "gpu").memoryGB, 7, "a blank field inherits the section's value")
        XCTAssertEqual(container.pool(named: "big").fleetLabels, false, "the other pools are kept as written")
    }

    func testTheFirstPoolSaysItReplacesTheSinglePool() async throws {
        try write(Self.head + "container:\n  image: kinhin-ci-linux\n")
        let model = await loadedModel()
        model.addContainerPoolClicked()
        XCTAssertEqual(model.containerPoolOffer?.isFirstPool, true)
    }

    func testProblemsStayInTheSheetAndWriteNothing() async throws {
        try write(Self.twoPools)
        let before = try text()
        let model = await loadedModel()
        model.addContainerPoolClicked()

        var draft = ContainerPoolDraft()
        draft.name = "Big"
        model.confirmContainerPool(draft)
        XCTAssertFalse(model.sheetProblem.isEmpty, "the field check")
        XCTAssertNotNil(model.containerPoolOffer, "the sheet stays open with the values")

        draft.name = "twin"
        draft.labels = "linux"
        draft.image = "kinhin-ci-linux"
        model.confirmContainerPool(draft)
        XCTAssertTrue(model.sheetProblem.contains("same labels"), "the loader's verdict: \(model.sheetProblem)")
        XCTAssertNotNil(model.containerPoolOffer)
        XCTAssertEqual(try text(), before)

        model.cancelContainerPool()
        XCTAssertNil(model.containerPoolOffer)
        XCTAssertEqual(model.sheetProblem, "")
    }

    func testEditingAPoolKeepsWhatTheSheetDoesNotShow() async throws {
        try write(Self.twoPools)
        let model = await loadedModel()
        model.editContainerPoolClicked(name: "big")
        let offer = try XCTUnwrap(model.containerPoolOffer)
        let original = try XCTUnwrap(offer.original)
        XCTAssertEqual(original.cpus, 4)
        XCTAssertNil(original.minIdle, "the pool as written, not with the section's defaults")

        var draft = ContainerPoolDraft(pool: original)
        draft.name = "large"
        draft.cpus = "6"
        model.confirmContainerPool(draft)
        XCTAssertNil(model.containerPoolOffer, model.sheetProblem)
        let container = try XCTUnwrap(ConfigLoader.parse(text(), host: .macOS()).container)
        XCTAssertEqual(container.pools.map(\.name), ["large", "linux"], "renamed in place")
        XCTAssertEqual(container.pool(named: "large").cpus, 6)
        XCTAssertEqual(container.pool(named: "large").fleetLabels, false)
        XCTAssertEqual(container.pool(named: "large").max, 2)
    }

    // MARK: - Remove

    func testRemovingAPoolAsksFirst() async throws {
        try write(Self.twoPools)
        let before = try text()
        let model = await loadedModel()
        removalAnswer = false
        model.removeContainerPool(name: "big")
        XCTAssertEqual(removalPrompts, ["Remove container pool “big”?"])
        XCTAssertEqual(try text(), before, "declined: nothing written")

        removalAnswer = true
        model.removeContainerPool(name: "big")
        XCTAssertEqual(try ConfigLoader.parse(text(), host: .macOS()).container?.pools.map(\.name), ["linux"])
    }

    // MARK: - Image listing

    /// Holds an image listing until the test lets it answer, and tells the test when a listing is waiting.
    private actor ListingGate {
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []
        private var isOpen = false

        func wait() async {
            if isOpen { return }
            arrivalWaiters.forEach { $0.resume() }
            arrivalWaiters = []
            await withCheckedContinuation { waiters.append($0) }
        }

        /// Returns once a listing is held at the gate.
        func waitForArrival() async {
            if !waiters.isEmpty { return }
            await withCheckedContinuation { arrivalWaiters.append($0) }
        }

        func open() {
            isOpen = true
            waiters.forEach { $0.resume() }
            waiters = []
        }
    }

    func testASlowImageListingDoesNotHoldBackTheHealthPass() async throws {
        try write(Self.twoPools)
        let gate = ListingGate()
        let model = RuntimesModel()
        model.configURL = configURL
        model.host = .macOS()
        model.listContainerImages = {
            await gate.wait()
            return ["kinhin-ci-linux:latest"]
        }
        await model.reloadWithHealth()
        XCTAssertNotNil(model.viewModel, "the health pass finished while the listing still runs")
        XCTAssertFalse(model.isProbingHealth, "a coalesced reload is free to run")
        XCTAssertEqual(model.containerPoolRows.map(\.built), [nil, nil], "no answer yet")
        await gate.open()
        await model.containerPoolImageListing?.value
        XCTAssertEqual(model.containerPoolRows.map(\.built), [false, true])
    }

    func testAnOlderListingThatAnswersLateDoesNotOverwriteANewerOne() async throws {
        try write(Self.twoPools)
        let gate = ListingGate()
        let model = RuntimesModel()
        model.configURL = configURL
        model.host = .macOS()
        model.listContainerImages = { [unowned self] in
            listings += 1
            if listings == 1 {
                await gate.wait()
                return []  // the first reload's listing: nothing built, answering last
            }
            return ["kinhin-ci-linux:latest", "kinhin-ci-big:latest"]
        }
        await model.reloadWithHealth()
        let first = model.containerPoolImageListing
        await gate.waitForArrival()  // the first listing is the one held, whichever task the scheduler ran first
        await model.reloadWithHealth()
        await model.containerPoolImageListing?.value
        XCTAssertEqual(model.containerPoolRows.map(\.built), [true, true])
        await gate.open()
        await first?.value
        XCTAssertEqual(listings, 2)
        XCTAssertEqual(model.containerPoolRows.map(\.built), [true, true], "the older answer is dropped")
    }
}
