import Foundation

#if canImport(Darwin)
    import CryptoKit
#else
    import Crypto
#endif

/// A recipe as the one string the service keeps, and the SHA-256 both sides check it with.
struct RecipeDocument: Sendable, Equatable {
    /// The most UTF-8 bytes a document may have.
    static let maxBytes = 262_144

    let text: String
    let sha256: String

    /// The document for `recipe`. The same recipe always gives the same text, so saving it twice makes one version.
    init(_ recipe: Recipe) throws {
        try Self.validate(recipe)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(recipe)
        guard data.count <= Self.maxBytes else { throw RecipeError.tooLarge(limit: Self.maxBytes) }
        text = String(decoding: data, as: UTF8.self)
        sha256 = Self.sha256(of: text)
    }

    /// Reads a downloaded document. Its hash is checked before anything looks inside.
    static func read(_ text: String, sha256 expected: String) throws -> Recipe {
        guard text.utf8.count <= maxBytes else { throw RecipeError.tooLarge(limit: maxBytes) }
        guard sha256(of: text) == expected else { throw RecipeError.hashMismatch }
        let recipe: Recipe
        do {
            recipe = try JSONDecoder().decode(Recipe.self, from: Data(text.utf8))
        } catch let error as RecipeError {
            throw error
        } catch let error as DecodingError {
            // The description is worded for the config file; at the top level it names that.
            let why = error.configDescription
            throw RecipeError.invalidDocument(why.hasPrefix("config") ? "the document" + why.dropFirst(6) : why)
        } catch {
            throw RecipeError.invalidDocument("it isn't valid JSON")
        }
        try validate(recipe)
        return recipe
    }

    /// Lowercase hex SHA-256 of `text`'s UTF-8 bytes.
    static func sha256(of text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Rules

    /// What the types alone don't say. Checked for documents written here too, so a recipe that could not be read back
    /// is never saved.
    static func validate(_ recipe: Recipe) throws {
        func refuse(_ why: String) -> RecipeError { .invalidDocument(why) }
        let base = recipe.base
        guard base.reference.count <= 512,
            base.reference.range(of: #"^[A-Za-z0-9][A-Za-z0-9._/:-]*\z"#, options: .regularExpression) != nil
        else {
            throw refuse("base.reference must be an image name such as ghcr.io/owner/image:tag, without a digest")
        }
        if let digest = base.digest,
            digest.range(of: #"^sha256:[0-9a-f]{64}\z"#, options: .regularExpression) == nil
        {
            throw refuse("base.digest must be sha256: and 64 lowercase hex digits")
        }
        if recipe.runtime == .tart {
            guard recipe.platform == nil else { throw refuse("platform isn't used with tart") }
        } else {
            guard recipe.guest == .linux else { throw refuse("guest must be linux for \(recipe.runtime.rawValue)") }
        }
        guard recipe.runtime == .container || recipe.dockerInside == nil else {
            throw refuse("dockerInside is only for container")
        }
        guard recipe.labels.allSatisfy(isPlain) else { throw refuse("a label is empty or has control characters") }
        try validate(recipe.toolchains, refuse: refuse)
    }

    private static func validate(
        _ tools: KinhinConfig.ToolchainsConfig?, refuse: (String) -> RecipeError
    ) throws {
        guard let tools else { return }
        guard ((tools.specs ?? []) + (tools.brew ?? []) + (tools.stacks ?? [])).allSatisfy(isPlain) else {
            throw refuse("a toolchain's name is empty or has control characters")
        }
        for (tool, release) in tools.releases ?? [:] {
            guard isPlain(tool), [release.repository, release.baseURL].compactMap({ $0 }).allSatisfy(isPlain) else {
                throw refuse("toolchains.releases has an empty value or control characters")
            }
            if let checksum = release.checksum,
                checksum.range(of: #"^sha256:[0-9a-fA-F]{64}\z"#, options: .regularExpression) == nil
            {
                throw refuse("the checksum of \(tool.prefix(40)) must be 64 hex digits")
            }
        }
    }

    /// Text that fits on one line and shows what it is.
    private static func isPlain(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespaces).isEmpty && VisibleText.isPlain(value)
    }
}
