//! The rules for names that go into the path of a request or into the name of a file.

use super::RecipeError;

/// Checks the name of a recipe: letters, digits, `.`, `_` and `-`, with a letter or digit first, at most 63 characters.
///
/// # Errors
/// When it is no such name.
pub fn check_name(name: &str) -> Result<(), RecipeError> {
    is_word(name, 63).then_some(()).ok_or_else(|| {
        let text = "a recipe's name is letters, digits, '.', '_' and '-', starts with a letter or digit, and is at most \
                    63 characters long";
        RecipeError::InvalidName(text.to_owned())
    })
}

/// Checks the id of a workspace, which the service makes up.
pub(super) fn check_workspace(id: &str) -> Result<(), RecipeError> {
    is_word(id, 128).then_some(()).ok_or_else(|| {
        let text = "that isn't a workspace id; `kinhin recipe login` lists yours";
        RecipeError::InvalidName(text.to_owned())
    })
}

fn is_word(text: &str, most: usize) -> bool {
    text.len() <= most
        && text.starts_with(|first: char| first.is_ascii_alphanumeric())
        && text
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"._-".contains(&byte))
}
