import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The recipe document against the contract's fixtures: what is read, what is refused, and that the hash comes first.
final class RecipeDocumentTests: XCTestCase {
    private func read(_ json: String) throws -> Recipe {
        try RecipeDocument.read(json, sha256: RecipeDocument.sha256(of: json))
    }

    private func minimal(_ extra: String = "", base: String = #"{"reference":"ubuntu:24.04"}"#) -> String {
        #"{"schema":1,"runtime":"container","guest":"linux","base":\#(base),"labels":[]\#(extra)}"#
    }

    func testEveryValidFixtureIsReadAndSurvivesARoundTrip() throws {
        for fixture in try ProContract.cases().valid {
            XCTAssertEqual(RecipeDocument.sha256(of: fixture.document), fixture.sha256, fixture.name)
            let recipe = try RecipeDocument.read(fixture.document, sha256: fixture.sha256)
            let written = try RecipeDocument(recipe)
            XCTAssertEqual(try RecipeDocument.read(written.text, sha256: written.sha256), recipe, fixture.name)
            // Field for field what the fixture says, whatever the order.
            let ours = try JSONSerialization.jsonObject(with: Data(written.text.utf8)) as? NSDictionary
            let theirs = try JSONSerialization.jsonObject(with: Data(fixture.document.utf8)) as? NSDictionary
            XCTAssertEqual(ours, theirs, fixture.name)
        }
    }

    func testEveryInvalidFixtureIsRefused() throws {
        for fixture in try ProContract.cases().invalid {
            XCTAssertThrowsError(try RecipeDocument.read(fixture.document, sha256: fixture.sha256), fixture.name) {
                guard case RecipeError.invalidDocument = $0 else { return XCTFail("\(fixture.name): \($0)") }
            }
        }
    }

    func testTheHashIsCheckedBeforeTheDocumentIsParsed() throws {
        XCTAssertThrowsError(try RecipeDocument.read("not json", sha256: String(repeating: "0", count: 64))) {
            XCTAssertEqual($0 as? RecipeError, .hashMismatch)
        }
        let fixture = try XCTUnwrap(ProContract.cases().valid.first)
        XCTAssertThrowsError(try RecipeDocument.read(fixture.document + " ", sha256: fixture.sha256)) {
            XCTAssertEqual($0 as? RecipeError, .hashMismatch)
        }
    }

    func testTheSameRecipeAlwaysGivesTheSameText() throws {
        let recipe = try ProContract.recipe("tart-macos")
        XCTAssertEqual(try RecipeDocument(recipe), try RecipeDocument(recipe))
    }

    func testReleaseChecksumsAreBareInADocumentAndPrefixedInAConfig() throws {
        let recipe = try ProContract.recipe("tart-macos")
        let hex = String(repeating: "c3", count: 32)
        XCTAssertEqual(recipe.toolchains?.releases?["trimtest"]?.checksum, "sha256:\(hex)")
        XCTAssertTrue(try RecipeDocument(recipe).text.contains("\"checksum\":\"\(hex)\""))
    }

    func testNullIsNotAnAbsentField() {
        for field in ["platform", "toolchains", "dockerInside", "provisionScript"] {
            XCTAssertThrowsError(try read(minimal(#","\#(field)":null"#)), field)
        }
        XCTAssertThrowsError(try read(minimal(base: #"{"reference":"ubuntu:24.04","digest":null}"#)))
    }

    func testOnlyTheTopLevelRefusesUnknownFields() throws {
        XCTAssertNoThrow(try read(minimal(base: #"{"reference":"ubuntu:24.04","later":1}"#)))
        XCTAssertThrowsError(try read(minimal(#","later":1"#))) {
            XCTAssertTrue($0.localizedDescription.contains("'later'"), $0.localizedDescription)
        }
    }

    func testHostileReferencesAndLabelsAreRefused() {
        for reference in ["--privileged", "ubuntu:24.04 --rm", "a\\nb", "", "a@sha256:x", "$(id)", "ubuntu:24.04\\n"] {
            XCTAssertThrowsError(try read(minimal(base: #"{"reference":"\#(reference)"}"#)), reference)
        }
        var recipe = Recipe(runtime: .docker, guest: .linux, base: .init(reference: "ubuntu:24.04"))
        for label in ["", "  ", "a\nb", "a\u{202E}b", "a\u{1B}[2J"] {
            recipe.labels = [label]
            XCTAssertThrowsError(try RecipeDocument(recipe), "\(label.debugDescription)")
        }
    }

    func testADocumentOverTheLimitIsNeitherWrittenNorRead() throws {
        var recipe = try ProContract.recipe("docker-minimal")
        recipe.provisionScript = String(repeating: "a", count: RecipeDocument.maxBytes)
        XCTAssertThrowsError(try RecipeDocument(recipe)) {
            XCTAssertEqual($0 as? RecipeError, .tooLarge(limit: RecipeDocument.maxBytes))
        }
        XCTAssertThrowsError(try read(String(repeating: " ", count: RecipeDocument.maxBytes + 1))) {
            XCTAssertEqual($0 as? RecipeError, .tooLarge(limit: RecipeDocument.maxBytes))
        }
    }

    func testNamesThatCouldLeaveTheirPlaceAreRefused() {
        for name in [
            "", ".", "..", "../x", "a/b", "a b", "a\n", ".hidden", "-rf", "é", String(repeating: "a", count: 64),
        ] {
            XCTAssertThrowsError(try RecipeName.validate(name), name.debugDescription)
        }
        for name in ["a", "Xcode-26.2_beta", String(repeating: "a", count: 63)] {
            XCTAssertNoThrow(try RecipeName.validate(name), name)
        }
    }
}
