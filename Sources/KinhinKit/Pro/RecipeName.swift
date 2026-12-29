import Foundation

/// The rules for the names that go into a request's path or a file's name.
enum RecipeName {
    /// Checks a recipe's name: letters, digits, `.`, `_` and `-`, starting with a letter or digit, at most 63 characters.
    static func validate(_ name: String) throws {
        // `\z`, not `$`: `$` also matches before a trailing newline.
        guard name.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,62}\z"#, options: .regularExpression) != nil else {
            throw RecipeError.invalidName(
                "a recipe's name is letters, digits, '.', '_' and '-', starts with a letter or digit, and is at most "
                    + "63 characters long")
        }
    }

    /// Checks a workspace id, which the service makes up.
    static func validateWorkspace(_ id: String) throws {
        guard id.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z"#, options: .regularExpression) != nil else {
            throw RecipeError.invalidName("that isn't a workspace id; `kinhin recipe login` lists yours")
        }
    }
}
