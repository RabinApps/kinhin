//! Checks and quoting of text that others wrote.

/// Whether `text` can name an instance or a runner: letters, digits, `.`, `_` and `-` only. `.` and `..` are no names of
/// their own in a folder, so they are refused too.
#[must_use]
pub fn is_safe_name(text: &str) -> bool {
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || b"._-".contains(&byte);
    !["", ".", ".."].contains(&text) && text.bytes().all(is_plain)
}

/// Whether `path` is absolute and has no control character, so that it can stand in a list of arguments or a rule.
#[must_use]
pub fn is_plain_path(path: &str) -> bool {
    path.starts_with('/') && !path.bytes().any(|byte| byte.is_ascii_control())
}

/// `value` in single quotes for a POSIX shell.
#[must_use]
pub fn shell_quote(value: &str) -> String {
    format!("'{}'", value.replace('\'', r"'\''"))
}

/// `value` as it is when the shell takes it literally, else quoted.
#[must_use]
pub fn shell_word(value: &str) -> String {
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || b"_-./@:+,".contains(&byte);
    if !value.is_empty() && value.bytes().all(is_plain) {
        value.to_owned()
    } else {
        shell_quote(value)
    }
}

/// The first `limit` characters, for a message about text of any length. Control characters are shown escaped, so that
/// the text cannot fake lines of the log.
pub(crate) fn shown(text: &str, limit: usize) -> String {
    let characters = text.chars().take(limit);
    characters
        .flat_map(|character| {
            let (plain, escaped) = if character.is_control() {
                (None, Some(character.escape_default()))
            } else {
                (Some(character), None)
            };
            plain.into_iter().chain(escaped.into_iter().flatten())
        })
        .collect()
}
