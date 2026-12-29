import Foundation

@testable import KinhinKit

/// The fixtures both sides of the recipe contract are tested against (`Tests/ProContract`).
enum ProContract {
    struct Case: Decodable {
        let name: String
        let document: String
        let sha256: String
    }

    struct Cases: Decodable {
        let valid: [Case]
        let invalid: [Case]
    }

    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("ProContract/fixtures")

    static func cases() throws -> Cases {
        try JSONDecoder().decode(
            Cases.self, from: Data(contentsOf: directory.appendingPathComponent("recipes.json")))
    }

    struct ImageCases: Decodable {
        struct Case: Decodable {
            let name: String
            let content: String
            let sha256: String
        }
        let valid: [Case]
        let invalid: [Case]
    }

    static func imageCases() throws -> ImageCases {
        try JSONDecoder().decode(
            ImageCases.self, from: Data(contentsOf: directory.appendingPathComponent("images.json")))
    }

    /// One recorded answer, as the bytes a server would send.
    static func response(_ key: String) throws -> Data {
        let data = try Data(contentsOf: directory.appendingPathComponent("responses.json"))
        let all = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let answer = all?[key] else { throw CocoaError(.fileReadCorruptFile) }
        return try JSONSerialization.data(withJSONObject: answer)
    }

    static func recipe(_ name: String) throws -> Recipe {
        guard let found = try cases().valid.first(where: { $0.name == name }) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        return try RecipeDocument.read(found.document, sha256: found.sha256)
    }

    /// The Tart fixture's document with one part taken out. Its toolchains name a tool no config accepts.
    static func recipeText(without part: WritableKeyPath<Recipe, KinhinConfig.ToolchainsConfig?>) throws -> String {
        var recipe = try recipe("tart-macos")
        recipe[keyPath: part] = nil
        return try RecipeDocument(recipe).text
    }
}
