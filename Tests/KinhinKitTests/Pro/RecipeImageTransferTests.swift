import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// An image from one machine's runtime through the service into another's.
final class RecipeImageTransferTests: XCTestCase {
    private let service = FakeRecipeService()
    private let workspace = FakeRecipeService.workspace
    private let here = FakeImageShell()
    private let there = FakeImageShell()
    private var state = URL(fileURLWithPath: "/")
    private let recipe = Recipe(
        runtime: .docker, guest: .linux, base: .init(reference: "ubuntu:24.04"), platform: .amd64)

    override func setUpWithError() throws {
        state = FileManager.default.temporaryDirectory.appendingPathComponent("images-\(UUID().uuidString)")
        service.put("ci", document: try RecipeDocument(recipe).text)
    }

    override func tearDownWithError() throws {
        StubProtocol.handler = nil
        // Whatever a test did, no image is left on the disk.
        let left = try FileManager.default.contentsOfDirectory(atPath: state.path)
        XCTAssertEqual(left, [])
        try FileManager.default.removeItem(at: state)
    }

    private func plain(_ text: String = "hello") throws -> Data {
        try ImageArchive.layer([.init(path: "opt/tool", text: text)])
    }

    @discardableResult
    private func upload(
        _ image: FakeImageShell.Image, recipe: Recipe? = nil, allowSecrets: Bool = false,
        progress: RecipeImageProgressHandler = { _ in }
    ) async throws -> (image: RecipeImage, isNew: Bool) {
        here.images["kinhin-ci:latest"] = image
        let exporter = RecipeImageExporter(client: try service.client(ProServer()), shell: here, stateDirectory: state)
        return try await exporter.prepare(
            "kinhin-ci", of: recipe ?? self.recipe, build: "kinhin image prepare --docker", allowSecrets: allowSecrets,
            progress: progress
        ) {
            try await exporter.upload($0, as: "ci", version: 1, in: workspace, progress: progress)
        }
    }

    private func plan(as name: String = "kinhin-ci", recipe: Recipe? = nil) async throws -> RecipeImageImporter.Plan {
        let client = try service.client(ProServer())
        let download = try await client.download("ci", in: workspace)
        return try await RecipeImageImporter(client: client, shell: there, stateDirectory: state)
            .plan(
                .init(version: download.version, document: download.document, recipe: recipe ?? download.recipe),
                as: name, in: workspace)
    }

    private func download(_ plan: RecipeImageImporter.Plan) async throws {
        let importer = RecipeImageImporter(
            client: try service.client(ProServer()), shell: there, stateDirectory: state)
        try await importer.apply(plan, in: workspace)
    }

    private func failure(_ body: () async throws -> Void) async -> Error? {
        do {
            try await body()
            return nil
        } catch { return error }
    }

    // MARK: - There and back

    func testAnImageArrivesWithEveryPartItLeftWith() async throws {
        // One layer as Docker's newer storage keeps it, and one as its older one does.
        let layers = [try plain("first").gzipped(), try plain("second")]
        let image = try ImageArchive.image(layers)
        var steps: [RecipeImageProgress] = []
        let saved = try await upload(image) { steps.append($0) }
        XCTAssertTrue(saved.isNew)
        XCTAssertEqual(saved.image.size, Int64(service.chunks.values.reduce(0) { $0 + $1.count }))
        XCTAssertEqual(
            steps,
            [
                .exporting("kinhin-ci"), .checking(layer: 1, of: 2), .checking(layer: 2, of: 2),
                .uploading(done: 0, of: saved.image.size),
            ] + steps.dropFirst(4))
        XCTAssertEqual(steps.last, .uploading(done: saved.image.size, of: saved.image.size))

        let plan = try await plan(as: "acme/other:v2")
        XCTAssertEqual(plan.change, .add)
        try await download(plan)
        let loaded = try XCTUnwrap(there.images["acme/other:v2"])
        let url = state.appendingPathComponent("loaded")
        try loaded.archive.write(to: url)
        defer { bestEffort("tests", "removing the archive") { try FileManager.default.removeItem(at: url) } }
        let files = try ImageArchive.files(in: url)
        for layer in layers {
            XCTAssertEqual(files["blobs/sha256/\(ImageArchive.digest(layer).dropFirst(7))"], layer)
        }
        let index = try XCTUnwrap(files["index.json"].map { String(decoding: $0, as: UTF8.self) })
        XCTAssertTrue(index.contains(#""io.containerd.image.name":"docker.io/acme/other:v2""#), index)

        let again = try await self.plan(as: "acme/other:v2")
        XCTAssertEqual(again.change, .none)
        let commands = there.calls.count
        try await download(again)
        XCTAssertEqual(there.calls.count, commands, "nothing is loaded twice")
    }

    func testTheSameImageAgainSendsNothing() async throws {
        let image = try ImageArchive.image([try plain()])
        try await upload(image)
        let sent = service.requests.filter { $0.method == "PUT" && $0.path.contains("/chunks/") }.count
        let again = try await upload(image)
        XCTAssertFalse(again.isNew)
        XCTAssertEqual(service.requests.filter { $0.method == "PUT" && $0.path.contains("/chunks/") }.count, sent)
    }

    func testPartsLostOnTheServerAreSentAgain() async throws {
        let image = try ImageArchive.image([try plain().gzipped()])
        try await upload(image)
        service.loseChunksOnce()
        try await upload(image)
        XCTAssertFalse(service.chunks.isEmpty)
    }

    func testABadMomentOfTheServerIsWaitedOut() async throws {
        service.failChunks([(503, "STORAGE_UNAVAILABLE"), (500, "INTERNAL_ERROR"), (429, "INVALID_REQUEST")])
        try await upload(try ImageArchive.image([try plain().gzipped()]))
        service.failChunks([(503, "STORAGE_UNAVAILABLE")])
        try await download(try await plan())
        XCTAssertNotNil(there.images["kinhin-ci:latest"])
    }

    func testAFullStorageStopsAtOnce() async throws {
        service.limit(10)
        let image = try ImageArchive.image([try plain().gzipped()])
        let error = await failure { try await self.upload(image) }
        guard case RecipeError.service(let failure)? = error, failure.code == .storageFull else {
            return XCTFail("\(String(describing: error))")
        }
        XCTAssertTrue(failure.explanation.contains("kinhin recipe delete NAME --image"))
        XCTAssertEqual(service.requests.filter { $0.path.contains("/chunks/") && $0.method == "PUT" }.count, 1)
    }

    // MARK: - What isn't uploaded

    func testAppleSoftwareIsRefusedEvenWhenAsked() async throws {
        let layer = try ImageArchive.layer([.init(path: "root/iPhoneOS18.0.sdk/SDKSettings.json", text: "{}")])
        let image = try ImageArchive.image([try plain(), try layer.gzipped()])
        let error = await failure { try await self.upload(image, allowSecrets: true) }
        XCTAssertEqual(error as? RecipeImageError, .appleSoftware(["/root/iPhoneOS18.0.sdk"]))
        XCTAssertEqual(service.requests.count, 0, "nothing was asked or sent")
    }

    func testASecretIsRefusedUnlessAllowed() async throws {
        let layer = try ImageArchive.layer([.init(path: "root/.netrc", text: "machine a login b password c1c1c1")])
        let image = try ImageArchive.image([layer], env: ["NPM_TOKEN=8f3b2c1d9e7a6f5b4c3d"])
        let error = await failure { try await self.upload(image) }
        guard case RecipeImageError.secretsFound(let found)? = error else {
            return XCTFail("\(String(describing: error))")
        }
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(service.requests.count, 0)
        try await upload(image, allowSecrets: true)
        XCTAssertNotNil(service.content("ci", version: 1))
    }

    func testWhatCannotBeSearchedIsRefused() async throws {
        let zstd = Data([0x28, 0xB5, 0x2F, 0xFD]) + Data(repeating: 1, count: 50)
        for (what, image) in [
            ("zstd", try ImageArchive.image([zstd])),
            (
                "a type kinhin doesn't know",
                try ImageArchive.image(
                    [try plain()], layerType: "application/vnd.oci.image.layer.v1.tar+zstd")
            ),
            ("not a tar", try ImageArchive.image([Data(repeating: 65, count: 600)])),
        ] {
            let error = await failure { try await self.upload(image, allowSecrets: true) }
            guard case RecipeImageError.unreadableLayer? = error else {
                XCTFail("\(what): \(String(describing: error))")
                continue
            }
        }
        XCTAssertEqual(service.requests.count, 0)
    }

    func testAnImageThatIsNotThereOrNotForTheRecipeIsRefused() async throws {
        let client = try service.client(ProServer())
        let exporter = RecipeImageExporter(client: client, shell: here, stateDirectory: state)
        // Nothing is made for it either, so the folder has to be there for the check after the test.
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        let missing = await failure { try await exporter.prepare("gone", of: self.recipe, build: "kinhin x") { _ in } }
        XCTAssertEqual(missing as? RecipeImageError, .notHere(image: "gone", build: "kinhin x"))
        here.isDown = true
        let down = await failure { try await exporter.prepare("gone", of: self.recipe, build: "") { _ in } }
        guard case RecipeImageError.toolFailed? = down else { return XCTFail("\(String(describing: down))") }
        here.isDown = false
        let arm = try ImageArchive.image([try plain()], platform: "linux/arm64")
        let other = await failure { try await self.upload(arm) }
        XCTAssertTrue(other?.localizedDescription.contains("linux/amd64") ?? false, "\(String(describing: other))")
        for name in ["tart-macos"] {
            let recipe = try ProContract.recipe(name)
            XCTAssertThrowsError(try RecipeImageExporter.check(recipe)) {
                guard case RecipeImageError.notShareable = $0 else { return XCTFail("\($0)") }
            }
        }
    }

    func testAnArchiveThatLiesAboutItsPartsIsRefused() async throws {
        let layer = try plain()
        var image = try ImageArchive.image([layer])
        let start = try XCTUnwrap(image.archive.range(of: Data("hello".utf8))).lowerBound
        image.archive[start] ^= 1
        let error = await failure { try await self.upload(image) }
        guard case RecipeImageError.unusableArchive? = error else { return XCTFail("\(String(describing: error))") }
    }

    func testDockerBefore28SavesWithoutAPlatform() async throws {
        here.refusesPlatform = true
        try await upload(try ImageArchive.image([try plain()]))
        XCTAssertEqual(here.calls.filter { $0[1] == "save" }.map { $0.contains("--platform") }, [true, false])
    }

    // MARK: - What isn't loaded

    func testAnotherImageIsReplacedOnlyAsPlanned() async throws {
        try await upload(try ImageArchive.image([try plain()]))
        let planned = try await plan()
        XCTAssertEqual(planned.change, .add)
        // Somebody builds an image of that name while the plan is being read.
        let other = try ImageArchive.image([try plain("mine")])
        there.images["kinhin-ci:latest"] = other
        let error = await failure { try await self.download(planned) }
        XCTAssertEqual(error as? RecipeError, .changedDuringReview("the image kinhin-ci:latest"))
        XCTAssertEqual(there.images["kinhin-ci:latest"]?.id, other.id)

        let replacing = try await plan()
        XCTAssertEqual(replacing.change, .replace)
        try await download(replacing)
        XCTAssertNotEqual(there.images["kinhin-ci:latest"]?.id, other.id)
    }

    func testADamagedChunkIsNeverLoaded() async throws {
        try await upload(try ImageArchive.image([try plain().gzipped()]))
        let planned = try await plan()
        let layer = try XCTUnwrap(planned.content.blobs.last?.chunks.first)
        service.chunks[layer]?.append(0)
        let error = await failure { try await self.download(planned) }
        guard case RecipeImageError.damaged? = error else { return XCTFail("\(String(describing: error))") }
        XCTAssertEqual(there.images.count, 0)
    }

    /// The chunks are what their names say, but together they aren't the blob the document promises.
    func testABlobThatIsNotItsDigestIsNeverLoaded() async throws {
        try await upload(try ImageArchive.image([try plain()]))
        let real = try RecipeImageContent.read(
            try XCTUnwrap(service.content("ci", version: 1)),
            sha256: RecipeDocument.sha256(of: service.content("ci", version: 1) ?? ""))
        let packed = [
            ("other bytes", try plain("HELLO").gzipped()), ("too many", try (plain() + Data(count: 4096)).gzipped()),
            ("too few", try plain().prefix(512).gzipped()), ("not gzip", Data("not gzip at all".utf8)),
        ]
        for (what, data) in packed {
            let chunk = RecipeClient.sha256(of: data)
            service.chunks[chunk] = data
            let blobs = real.blobs.map { blob in
                blob.encoding == nil
                    ? blob : .init(digest: blob.digest, size: blob.size, encoding: .gzip, chunks: [chunk])
            }
            let fake = RecipeImageContent(platform: real.platform, manifest: real.manifest, blobs: blobs)
            service.setContent(try fake.document().text, "ci", version: 1)
            let planned = try await plan()
            let error = await failure { try await self.download(planned) }
            guard case RecipeImageError.damaged? = error else {
                XCTFail("\(what): \(String(describing: error))")
                continue
            }
        }
        XCTAssertEqual(there.images.count, 0)
    }

    func testPartsTheManifestDoesNotNameAreRefusedBeforeAsking() async throws {
        try await upload(try ImageArchive.image([try plain().gzipped()]))
        let text = try XCTUnwrap(service.content("ci", version: 1))
        let real = try RecipeImageContent.read(text, sha256: RecipeDocument.sha256(of: text))
        let extra = RecipeImageContent.Blob(
            digest: "sha256:" + String(repeating: "e", count: 64), size: 1, chunks: [String(repeating: "e", count: 64)])
        for blobs in [real.blobs + [extra], Array(real.blobs.dropLast())] {
            let fake = RecipeImageContent(platform: real.platform, manifest: real.manifest, blobs: blobs)
            service.setContent(try fake.document().text, "ci", version: 1)
            let error = await failure { _ = try await self.plan() }
            guard case RecipeImageError.invalidContent? = error else {
                XCTFail("\(String(describing: error))")
                continue
            }
        }
        service.setContent(text, "ci", version: 1)
        var arm = recipe
        arm.platform = .arm64
        let error = await failure { _ = try await self.plan(recipe: arm) }
        guard case RecipeImageError.invalidContent? = error else { return XCTFail("\(String(describing: error))") }
    }

    // MARK: - Apple container

    func testAppleContainerIsAskedInItsOwnWay() async throws {
        let recipe = Recipe(
            runtime: .container, guest: .linux, base: .init(reference: "ubuntu:24.04"), platform: .amd64)
        service.put("ci", document: try RecipeDocument(recipe).text)
        try await upload(try ImageArchive.image([try plain()]), recipe: recipe)
        // The first version is the Docker recipe; the image goes to it all the same, for the shape of the calls only.
        XCTAssertEqual(here.calls.map { $0[1] }, ["inspect", "save"])
        XCTAssertEqual(here.calls[0], ["image", "inspect", "kinhin-ci:latest"])
        service.setContent(try XCTUnwrap(service.content("ci", version: 1)), "ci", version: 2)
        let planned = try await plan()
        try await download(planned)
        XCTAssertEqual(there.calls.map { $0[1] }, ["inspect", "ls", "inspect", "ls", "load", "inspect"])
    }

    func testFilesOfAKilledRunAreRemoved() async throws {
        let left = state.appendingPathComponent("image-transfer-999999999-x")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try await upload(try ImageArchive.image([try plain()]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: left.path))
    }
}
