import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin

/// `kinhin recipe` with finished images, against the service's stand-in and a stand-in for Docker.
final class RecipeImageCommandTests: XCTestCase {
    private var machines: [RecipeCommandHarness] = []
    private let config = """
        docker:
          image: kinhin-ci
          base_image: "ubuntu:24.04"
          platform: linux/amd64

        """

    override func tearDownWithError() throws {
        StubProtocol.handler = nil
        for machine in machines { try machine.remove() }
        machines = []
    }

    private func machine(
        _ config: String, service: FakeRecipeService = FakeRecipeService(), files: [ImageArchive.File]? = nil,
        host: HostFacts = .linux
    ) throws -> RecipeCommandHarness {
        let machine = try RecipeCommandHarness(service: service, host: host, config: config)
        machines.append(machine)
        if let files {
            machine.images.images["kinhin-ci:latest"] = try ImageArchive.image([ImageArchive.layer(files)])
        }
        return machine
    }

    private func text(_ error: Error?) -> String { error?.localizedDescription ?? "no error" }
    private let tool = [ImageArchive.File(path: "opt/tool", text: "hello")]

    func testAnImageSavedOnOneMachineIsUsedOnAnother() async throws {
        let first = try machine(config, files: tool)
        try await first.run("save", "ci", "--docker", "--with-image")
        XCTAssertTrue(first.printed.contains("saved 'ci' as version 1"), first.printed)
        XCTAssertTrue(first.printed.contains("uploaded: 100% of "), first.printed)
        XCTAssertTrue(first.printed.contains("kinhin recipe use ci --download"), first.printed)
        try await first.run("list")
        XCTAssertTrue(first.printed.contains("IMAGE") && first.printed.contains(" B "), first.printed)
        try await first.run("show", "ci")
        XCTAssertTrue(first.printed.contains("for linux/amd64, uploaded by Sam"), first.printed)

        let second = try machine("image: main\n", service: first.service, host: .macOS())
        let before = try Data(contentsOf: second.configURL)
        second.answers = ["n"]
        try await second.run("use", "ci", "--download")
        XCTAssertTrue(second.printed.contains("adds      the image kinhin-ci:latest: "), second.printed)
        XCTAssertTrue(second.notes.contains { $0.contains("built on another machine") }, "\(second.notes)")
        XCTAssertEqual(second.images.images.count, 0)
        XCTAssertEqual(try Data(contentsOf: second.configURL), before)
        second.answers = ["y"]
        try await second.run("use", "ci", "--download")
        XCTAssertNotNil(second.images.images["kinhin-ci:latest"])
        XCTAssertTrue(try String(contentsOf: second.configURL, encoding: .utf8).contains("kinhin-ci"))
        XCTAssertEqual(second.builds, [])
        try await second.run("use", "ci", "--download")
        XCTAssertTrue(second.printed.contains("keeps     the image kinhin-ci:latest"), second.printed)
        XCTAssertEqual(second.stateFiles(), ["recipe-versions.json"])
    }

    func testAnotherImageOfThatNameIsReplacedOnlyAfterAYes() async throws {
        let first = try machine(config, files: tool)
        try await first.run("save", "ci", "--docker", "--with-image")
        let second = try machine(config, service: first.service, files: [.init(path: "mine", text: "x")])
        let mine = second.images.images["kinhin-ci:latest"]?.id
        second.answers = ["n"]
        try await second.run("use", "ci", "--download")
        XCTAssertTrue(second.printed.contains("REPLACES  the image kinhin-ci:latest"), second.printed)
        XCTAssertTrue(second.printed.contains("Replace what is there"), second.printed)
        XCTAssertEqual(second.images.images["kinhin-ci:latest"]?.id, mine)
        try await second.run("use", "ci", "--download", "--yes")
        XCTAssertNotEqual(second.images.images["kinhin-ci:latest"]?.id, mine)
    }

    func testAnImageThatMustStayHereSavesNothing() async throws {
        let apple = try machine(config, files: [.init(path: "root/MacOSX15.sdk/SDKSettings.json", text: "{}")])
        let refused = await apple.failure("save", "ci", "--docker", "--with-image", "--allow-secrets")
        XCTAssertTrue(text(refused).contains("/root/MacOSX15.sdk"), text(refused))
        XCTAssertNil(apple.service.document("ci"))
        let secret = try machine(config, files: [.init(path: "root/dist.p12", text: "x")])
        let error = await secret.failure("save", "ci", "--docker", "--with-image")
        XCTAssertTrue(text(error).contains("--allow-secrets"), text(error))
        XCTAssertNil(secret.service.document("ci"))
        try await secret.run("save", "ci", "--docker", "--with-image", "--allow-secrets")
        XCTAssertTrue(secret.notes.contains { $0.contains("/root/dist.p12") }, "\(secret.notes)")
        let none = try machine(config)
        let missing = await none.failure("save", "ci", "--docker", "--with-image")
        XCTAssertTrue(text(missing).contains("kinhin image prepare --docker"), text(missing))
        XCTAssertNil(none.service.document("ci"))
    }

    func testOnlyContainerImagesAreUploaded() async throws {
        let mac = try RecipeCommandHarness(
            host: .macOS(), config: "image: main\nbase_image: ghcr.io/cirruslabs/macos-tahoe-xcode:latest\n")
        machines.append(mac)
        let error = await mac.failure("save", "x", "--with-image")
        XCTAssertTrue(text(error).contains("only the recipe is saved"), text(error))
        XCTAssertNil(mac.service.document("x"))
        mac.service.put("x", document: try ProContract.recipeText(without: \.toolchains))
        let use = await mac.failure("use", "x", "--download", "--yes")
        XCTAssertTrue(text(use).contains("--build"), text(use))
    }

    func testAFullStorageSaysWhatWasSavedAndWhatToDo() async throws {
        let machine = try machine(config, files: tool)
        machine.service.limit(100)
        let error = await machine.failure("save", "ci", "--docker", "--with-image")
        for part in ["saved as version 1", "of 100 B", "kinhin recipe delete NAME --image", "same command again"] {
            XCTAssertTrue(text(error).contains(part), "\(part): \(text(error))")
        }
        XCTAssertNotNil(machine.service.document("ci"))
        machine.service.limit(1 << 30)
        try await machine.run("save", "ci", "--docker", "--with-image")
        XCTAssertTrue(machine.printed.contains("'ci' is unchanged; version 1"), machine.printed)
        XCTAssertNotNil(machine.service.content("ci", version: 1))
    }

    func testDeletingAnImageKeepsTheRecipe() async throws {
        let machine = try machine(config, files: tool)
        try await machine.run("save", "ci", "--docker", "--with-image")
        let usage = await machine.failure("delete", "ci", "--version", "1", "--yes")
        XCTAssertEqual((usage as? CLIError)?.exit, .usage)
        let unknown = await machine.failure("delete", "ci", "--image", "--version", "7", "--yes")
        XCTAssertTrue(text(unknown).contains("no version 7"), text(unknown))
        machine.answers = ["n"]
        try await machine.run("delete", "ci", "--image")
        XCTAssertNotNil(machine.service.content("ci", version: 1))
        try await machine.run("delete", "ci", "--image", "--yes")
        XCTAssertNil(machine.service.content("ci", version: 1))
        XCTAssertNotNil(machine.service.document("ci"))
        let again = await machine.failure("delete", "ci", "--image", "--yes")
        XCTAssertTrue(text(again).contains("has no finished image"), text(again))
        let use = await machine.failure("use", "ci", "--download", "--yes")
        XCTAssertTrue(text(use).contains("--with-image"), text(use))
        let both = await machine.failure("use", "ci", "--download", "--build")
        XCTAssertEqual((both as? CLIError)?.exit, .usage)
    }

    func testJSONStaysOneDocument() async throws {
        let machine = try machine(config, files: tool)
        try await machine.run("save", "ci", "--docker", "--with-image", "--json")
        let object = try JSONSerialization.jsonObject(with: Data(machine.printed.utf8)) as? [String: Any]
        XCTAssertEqual((object?["image"] as? [String: Any])?["platform"] as? String, "linux/amd64")
    }

    func testSizesAreShortAndRounded() {
        for (bytes, text) in [
            (999, "999 B"), (61_000_000, "61 MB"), (999_600, "1 MB"), (1_240_000_000, "1.2 GB"),
            (21_474_836_480, "21 GB"),
        ] {
            XCTAssertEqual(RecipeText.size(Int64(bytes)), text)
        }
    }
}
