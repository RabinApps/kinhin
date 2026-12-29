import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Setting up a recipe: the plan writes nothing, the result bakes what the recipe says, and nothing else in the config
/// changes.
final class RecipeInstallerTests: XCTestCase {
    private var directory = URL(fileURLWithPath: NSTemporaryDirectory())
    private var configURL: URL { directory.appendingPathComponent("config.yaml") }
    private var state: URL { directory.appendingPathComponent("state") }

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("recipes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func write(_ yaml: String) throws { try yaml.write(to: configURL, atomically: true, encoding: .utf8) }
    private func text() throws -> String { try String(contentsOf: configURL, encoding: .utf8) }
    private func installer(_ host: HostFacts = .macOS()) -> RecipeInstaller {
        RecipeInstaller(configURL: configURL, stateDirectory: state, host: host)
    }
    private func files() -> [String] {
        (FileManager.default.enumerator(atPath: state.path)?.allObjects as? [String] ?? []).sorted()
    }

    /// The recipe that the config on disk would save for `source`.
    private func saved(_ source: RecipeSource, host: HostFacts = .macOS()) throws -> Recipe {
        try RecipeExport(config: ConfigLoader.parse(text(), host: host), stateDirectory: state).recipe(from: source)
            .recipe
    }

    private func message(_ body: () throws -> Void) -> String {
        do {
            try body()
            return ""
        } catch { return error.localizedDescription }
    }

    private let base = """
        # my fleet
        image: main  # the big one
        labels: [self-hosted, macos]

        """

    // MARK: - Tart

    func testATartRecipeBecomesAnImagesEntryThatSavesTheSameRecipe() throws {
        try write(base)
        let recipe = Recipe(
            runtime: .tart, guest: .macOS,
            base: .init(
                reference: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest",
                digest: "sha256:" + String(repeating: "a1", count: 32)),
            labels: ["xcode"], toolchains: .init(specs: ["node@22"], brew: ["swiftlint"]),
            provisionScript: "#!/bin/bash\n# café ☕\nxcodebuild -version\n")
        let plan = try installer().plan(recipe, as: "Xcode")
        XCTAssertEqual(plan.config, .add)
        XCTAssertEqual(plan.script, .add)
        XCTAssertEqual(plan.prepareArguments, ["image", "prepare", "--image", "Xcode"])
        XCTAssertEqual(try text(), base, "a plan writes nothing")
        XCTAssertEqual(files(), [])

        try installer().apply(plan)
        XCTAssertEqual(try saved(.tartImage("Xcode")), recipe)
        XCTAssertTrue(try text().hasPrefix(base.trimmingCharacters(in: .newlines)))
        let script = try XCTUnwrap(plan.scriptURL)
        XCTAssertEqual(script.path, state.appendingPathComponent("recipes/tart/Xcode.sh").path)
        XCTAssertEqual(try Data(contentsOf: script), Data((recipe.provisionScript ?? "").utf8))
        let mode = try FileManager.default.attributesOfItem(atPath: script.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)

        let again = try installer().plan(recipe, as: "Xcode")
        XCTAssertEqual(again.config, .none)
        XCTAssertEqual(again.script, .unchanged)
        XCTAssertFalse(again.writesSomething)
    }

    func testReplacingAnEntryIsSaidAndKeepsWhatTheRecipeDoesNotCover() throws {
        try write(
            base + """
                images:
                  # by hand
                  - name: xcode
                    base_image: ghcr.io/cirruslabs/macos-sequoia-xcode:latest
                    labels: [old]
                    min_idle: 1
                  - name: other
                    labels: [other]
                    provision_script: /other.sh
                max_runners: 2
                """)
        var recipe = try ProContract.recipe("tart-macos")
        recipe.toolchains = nil
        let plan = try installer().plan(recipe, as: "xcode")
        XCTAssertEqual(plan.config, .replace)
        XCTAssertTrue(plan.replacesSomething)
        XCTAssertTrue(plan.notes.contains { $0.contains("Comments") }, "\(plan.notes)")
        try installer().apply(plan)
        let config = try ConfigLoader.parse(text(), host: .macOS())
        XCTAssertEqual(config.images.map(\.name), ["xcode", "other"])
        XCTAssertEqual(config.images[0].minIdle, 1)
        XCTAssertEqual(config.images[0].labels, ["xcode"])
        XCTAssertEqual(config.images[1].provisionScript, "/other.sh")
        XCTAssertEqual(config.maxRunners, 2)
    }

    func testTheMainImageAndNamesThatDifferOnlyInCaseAreNotTouched() throws {
        try write(base + "images:\n  - {name: Xcode, labels: [x]}\n")
        let recipe = try ProContract.recipe("tart-macos")
        XCTAssertTrue(message { _ = try installer().plan(recipe, as: "MAIN") }.contains("--as"))
        XCTAssertTrue(message { _ = try installer().plan(recipe, as: "xcode") }.contains("'Xcode'"))
        XCTAssertTrue(message { _ = try installer().plan(recipe, as: "kinhin-1") }.contains("runner VMs"))
    }

    func testAnInvalidResultIsRefusedBeforeAnythingIsWritten() throws {
        try write(base)
        var recipe = try ProContract.recipe("tart-macos")
        recipe.toolchains = nil
        recipe.labels = ["macos"]
        let text = message { _ = try installer().plan(recipe, as: "x") }
        XCTAssertTrue(text.contains("would not be valid"), text)
        XCTAssertEqual(files(), [])
    }

    func testTheSharedScriptIsMentionedWhenTheRecipeHasNone() throws {
        try write(base + "tart:\n  macos: {provision_script: /shared.sh}\n")
        var recipe = try ProContract.recipe("tart-macos")
        recipe.toolchains = nil
        recipe.provisionScript = nil
        let plan = try installer().plan(recipe, as: "x")
        XCTAssertNil(plan.scriptURL)
        XCTAssertTrue(plan.notes.contains { $0.contains("tart.macos.provision_script") }, "\(plan.notes)")
    }

    // MARK: - Hosts

    func testAMacRecipeOnLinuxIsRefusedBeforeWriting() throws {
        try write("docker: {image: kinhin-ci-linux}\n")
        for name in ["tart-macos", "container-docker-inside"] {
            let text = message { _ = try installer(.linux).plan(ProContract.recipe(name), as: "x") }
            XCTAssertTrue(text.contains("only a Mac") && text.contains("Linux host"), text)
        }
        XCTAssertEqual(files(), [])
    }

    // MARK: - Containers

    func testAContainerRecipeBecomesASectionThenAPool() throws {
        let recipe = try ProContract.recipe("container-docker-inside")
        try write(base)
        let first = try installer().plan(recipe, as: "ci")
        XCTAssertEqual(first.config, .add, "\(first)")
        try installer().apply(first)
        XCTAssertEqual(try saved(.container(pool: nil)), recipe)
        XCTAssertEqual(first.prepareArguments, ["image", "prepare", "--container", "--target", "kinhin-ci"])

        try write(
            base + """
                container:
                  provision_script: /section.sh
                  platform: linux/arm64
                  toolchains: {specs: [node@22]}
                  pools:
                    web: {image: kinhin-web, labels: [web], cpus: 6}
                """)
        let pool = try installer().plan(recipe, as: "ci")
        XCTAssertEqual(pool.config, .add, "\(pool)")
        XCTAssertTrue(pool.notes.contains { $0.contains("container.provision_script") })
        try installer().apply(pool)
        let config = try ConfigLoader.parse(text(), host: .macOS())
        XCTAssertEqual(config.container?.pools.map(\.name), ["ci", "web"])
        XCTAssertEqual(config.container?.pools.last?.cpus, 6)
        XCTAssertEqual(config.container?.platform(forImage: "kinhin-ci"), .amd64)
        XCTAssertEqual(config.container?.toolchains(forImage: "kinhin-ci")?.entries ?? [], [])
    }

    func testASectionForAnotherImageIsLeftAloneAndTheTextIsGiven() throws {
        let yaml = base + "container:\n  image: mine\n  cpus: 6\ndocker:\n  image: mine\n"
        try write(yaml)
        for (name, header) in [("container-docker-inside", "container:"), ("docker-minimal", "docker:")] {
            var recipe = try ProContract.recipe(name)
            recipe.provisionScript = "echo \(name)\n"
            let plan = try installer().plan(recipe, as: "ci")
            guard case .byHand(let section) = plan.config else { return XCTFail("\(plan.config)") }
            XCTAssertTrue(section.hasPrefix(header) && section.contains(recipe.base.pinned), section)
            XCTAssertNoThrow(try ConfigLoader.parse(base + section, host: .macOS()), "it must be usable as it is")
            try installer().apply(plan)
        }
        XCTAssertEqual(try text(), yaml)
        XCTAssertEqual(files().filter { $0.hasSuffix(".sh") }, ["recipes/container/ci.sh", "recipes/docker/ci.sh"])
    }

    func testAFlowStyleSectionIsNotDuplicated() throws {
        try write(base + "docker: {image: kinhin-ci, cpus: 3}\n")
        let result = Result { try installer().plan(ProContract.recipe("docker-minimal"), as: "ci") }
        if case .success(let plan) = result {
            guard case .byHand = plan.config else { return XCTFail("\(plan.config)") }
        }
    }

    func testADockerRecipeOnLinux() throws {
        try write("docker:\n  image: kinhin-ci  # the only one\n  cpus: 3\n")
        var recipe = try ProContract.recipe("docker-minimal")
        recipe.provisionScript = "apt-get install -y jq\n"
        let other = try installer(.linux).plan(recipe, as: "other")
        guard case .byHand = other.config else { return XCTFail("\(other.config)") }
        XCTAssertTrue(other.notes.contains { $0.contains("--as ci") }, "\(other.notes)")
        let plan = try installer(.linux).plan(recipe, as: "ci")
        XCTAssertEqual(plan.config, .replace, "\(plan)")
        try installer(.linux).apply(plan)
        XCTAssertEqual(try saved(.docker, host: .linux), recipe)
        XCTAssertEqual(try ConfigLoader.parse(text(), host: .linux).docker?.cpus, 3)
        recipe.provisionScript = "apt-get install -y yq\n"
        let next = try installer(.linux).plan(recipe, as: "ci")
        XCTAssertEqual(next.script, .replace)
        XCTAssertEqual(next.config, .none, "the config names the same file")
        XCTAssertTrue(message { _ = try installer(.linux).plan(recipe, as: "Not_A_Label") }.contains("--as"))
    }

    // MARK: - Applying

    func testNothingIsWrittenWhenAFileChangedSinceThePlan() throws {
        try write(base)
        let recipe = try ProContract.recipe("docker-minimal")
        let plan = try installer().plan(recipe, as: "ci")
        try write(base + "max_runners: 2\n")
        XCTAssertThrowsError(try installer().apply(plan)) {
            XCTAssertEqual($0 as? RecipeError, .changedDuringReview("the config"))
        }
        XCTAssertEqual(try text(), base + "max_runners: 2\n")
        XCTAssertEqual(files(), [])
    }

    func testAPlantedLinkInTheScriptsPlaceIsNotFollowed() throws {
        try write(base)
        var recipe = try ProContract.recipe("docker-minimal")
        recipe.provisionScript = "echo hi\n"
        let folder = state.appendingPathComponent("recipes/docker")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let victim = directory.appendingPathComponent("victim")
        try Data("keep".utf8).write(to: victim)
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("ci.sh"), withDestinationURL: victim)
        XCTAssertTrue(message { _ = try installer().plan(recipe, as: "ci") }.contains("not a plain file"))
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "keep")
    }

    func testAMissingConfigIsReported() {
        XCTAssertThrowsError(try installer().plan(ProContract.recipe("docker-minimal"), as: "ci"))
    }
}
