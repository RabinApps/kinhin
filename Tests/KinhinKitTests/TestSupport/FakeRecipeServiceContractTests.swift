import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Holds `FakeRecipeService` against the fixtures the real service is tested with: the same fields in every answer, and
/// the same rules for versions.
final class FakeRecipeServiceContractTests: XCTestCase {
    private let service = FakeRecipeService()

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    /// The names of all fields, with array elements merged into one.
    private func shape(_ value: Any) -> Set<String> {
        if let object = value as? [String: Any] {
            return object.reduce(into: Set<String>()) { result, entry in
                result.insert(entry.key)
                result.formUnion(shape(entry.value).map { "\(entry.key).\($0)" })
            }
        }
        return (value as? [Any] ?? []).reduce(into: Set<String>()) { $0.formUnion(shape($1)) }
    }

    private func answer(_ path: String, method: String = "GET", body: [String: Any]? = nil) throws -> (Int, Any) {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "https://pro.kinhin.dev/api/images/v1/\(path)")))
        request.httpMethod = method
        request.httpBody = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        let (status, data, _) = service.answer(request)
        return (status, data.isEmpty ? [:] : try JSONSerialization.jsonObject(with: data))
    }

    private func assertShape(_ answer: Any, of key: String, line: UInt = #line) throws {
        let fixture = try JSONSerialization.jsonObject(with: ProContract.response(key))
        XCTAssertEqual(shape(answer), shape(fixture), key, line: line)
    }

    func testEveryAnswerHasTheFieldsOfItsFixture() throws {
        let recipe = try XCTUnwrap(ProContract.cases().valid.first)
        let recipes = "workspaces/\(FakeRecipeService.workspace)/recipes"
        let save: [String: Any] = ["document": recipe.document, "sha256": recipe.sha256, "parent": 0]
        try assertShape(answer("me").1, of: "me")
        let saved = try answer("\(recipes)/xcode/versions", method: "POST", body: save)
        XCTAssertEqual(saved.0, 201)
        try assertShape(saved.1, of: "saved")
        XCTAssertEqual(try answer("\(recipes)/xcode/versions", method: "POST", body: save).0, 200, "the same again")
        try assertShape(answer(recipes).1, of: "recipes")
        try assertShape(answer("\(recipes)/xcode/versions").1, of: "versions")
        try assertShape(answer("\(recipes)/xcode/versions/latest").1, of: "document")
        let other = "{}"
        let conflict = try answer(
            "\(recipes)/xcode/versions", method: "POST",
            body: ["document": other, "sha256": RecipeDocument.sha256(of: other), "parent": 0])
        XCTAssertEqual(conflict.0, 409)
        try assertShape(conflict.1, of: "conflict")
    }

    func testTheAnswersAboutImagesHaveTheFieldsOfTheirFixtures() throws {
        let recipe = try XCTUnwrap(ProContract.cases().valid.first { $0.name == "docker-minimal" })
        let workspace = "workspaces/\(FakeRecipeService.workspace)"
        service.put("web", document: recipe.document)
        let platform = try RecipeDocument.read(recipe.document, sha256: recipe.sha256).platform ?? .amd64
        let bytes = Data("manifest".utf8)
        let hash = RecipeClient.sha256(of: bytes)
        let content = try RecipeImageContent(
            platform: platform, manifest: "sha256:\(hash)",
            blobs: [.init(digest: "sha256:\(hash)", size: 8, chunks: [hash])]
        ).document()
        let put: [String: Any] = ["content": content.text, "sha256": content.sha256]
        let image = "\(workspace)/recipes/web/versions/1/image"

        try assertShape(
            answer("\(workspace)/chunks/check", method: "POST", body: ["chunks": [hash]]).1, of: "missing")
        let refused = try answer(image, method: "PUT", body: put)
        XCTAssertEqual(refused.0, 409)
        try assertShape(refused.1, of: "missingChunks")
        service.chunks = [hash: bytes]
        let saved = try answer(image, method: "PUT", body: put)
        XCTAssertEqual(saved.0, 201)
        try assertShape(saved.1, of: "imageSaved")
        XCTAssertEqual(try answer(image, method: "PUT", body: put).0, 200, "the same again")
        try assertShape(answer(image).1, of: "image")
        try assertShape(answer("\(workspace)/usage").1, of: "usage")
        XCTAssertEqual(try answer(image, method: "DELETE").0, 204)
        XCTAssertEqual(try answer(image).0, 404)
    }

    func testAVersionNumberIsNotUsedAgainAfterADelete() async throws {
        let client = try service.client(ProServer())
        let recipe = try ProContract.recipe("docker-minimal")
        let workspace = FakeRecipeService.workspace
        let first = try await client.save(recipe, name: "a", parent: 0, in: workspace)
        try await client.delete("a", in: workspace)
        let second = try await client.save(recipe, name: "A", parent: 0, in: workspace)
        XCTAssertEqual([first.version.version, second.version.version], [1, 2])
    }
}
