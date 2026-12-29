//! The part of the search that goes by names: a long value given to something called TOKEN or PASSWORD, an option such as
//! `--password`, and a URL with a password in it. `RecipeSecretAssignments.swift`.
//!
//! The value is only judged, and never leaves this module.

use regex::Captures;

use super::pattern::{Pattern, after, group, is_match, matches, pattern};
use super::secrets::is_placeholder;

/// Shorter values are settings and passwords of tests far more often than secrets.
const MIN_LENGTH: usize = 12;
const MIN_WORD_LENGTH: usize = 20;
/// How much of a line is read for one value.
const MAX_VALUE: usize = 4096;

/// The name, then `=`, `:`, `:=`, or the `:-` of a default in the shell.
static ASSIGNMENT: Pattern = pattern!(concat!(
    r"(?i)(?:\b_{0,3}|[a-z0-9][_-])(?:(?:auth|access|refresh|bearer|deploy|api)?_?token",
    "|secret|passwd|password|passphrase|credentials?",
    "|(?:api|access|secret|private|signing|encryption|auth|account|license)[_-]?key|key[_-]?base|pat|pwd)",
    r#"["']?\s{0,8}(:-|:=|=|:)\s{0,8}"#
));
static OPTION: Pattern =
    pattern!(r"(?i)(?:^|\s)--(?:[a-z]+-)?(?:token|password|passphrase|secret|pat|api-key)(?:\s{1,8}|=)");
static CURL_USER: Pattern = pattern!(r#"(?:\s-u\s{0,8}|\s--user[\s=]{1,8})["']?[^\s"':]{1,128}:"#);
static LOGIN_PASSWORD: Pattern = pattern!(r"(?:\bsshpass|\b(?:docker|podman)\s{1,8}login\b.{0,256}?)\s-p\s{0,8}");
static HEADER: Pattern = pattern!(r"(?i)\b(?:bearer|basic)\s{1,8}");
static HEADER_VALUE: Pattern = pattern!(r"^[A-Za-z0-9._~+/=-]{16}");
static USER_INFO: Pattern = pattern!(r#"://[^/\s"'@:]{0,256}:([^/\s"'@]{1,512})@"#);
static USER_ONLY: Pattern = pattern!(r#"://([^/\s"'@:]{16,512})@"#);
/// What the shell, a template or a CI system fills in later.
static REFERENCE: Pattern =
    pattern!(r"\$\{[^}]*\}|\$\([^)]*\)|`[^`]*`|\$[A-Za-z0-9_@*#?!]+|\{\{[^}]*\}\}|%[A-Za-z0-9_]+%|\$[({].*");
/// `--secret id=npm,src=/run/npm` and `--env-secret NAME=item` say where one is. [`ASSIGNMENT`] judges those.
static PAIR: Pattern = pattern!("^[A-Za-z_][A-Za-z0-9_-]*=[^=]");

/// What `line` gives to something that is named like a secret, if anything.
pub(super) fn assigned(line: &str) -> Option<&'static str> {
    let is_given = |found: Captures| {
        let separator = group(&found, 1);
        let rest = after(&found, line);
        // `==` compares, and gives nothing.
        if separator == "=" && rest.starts_with('=') {
            return false;
        }
        let Value { text, is_quoted } = Value::at_start_of(rest);
        let is_phrase = separator == "=" && is_quoted && is_passphrase(&text);
        // Behind a colon comes prose as often as a value, so there it must look like one.
        is_phrase || is_secret(&text) && (is_quoted || separator != ":" || is_mixed(&text))
    };
    let is_option = |found: Captures| {
        let value = Value::at_start_of(after(&found, line)).text;
        !is_match(&PAIR, &value) && is_secret(&value)
    };
    let is_user = |found: Captures| is_secret(&Value::at_start_of(after(&found, line)).text);
    let is_header = |found: Captures| {
        let rest = after(&found, line);
        let value = Value::at_start_of(rest).text;
        is_match(&HEADER_VALUE, rest) && is_mixed(&value) && is_secret(&value)
    };
    if matches(&ASSIGNMENT, line).any(is_given) {
        Some("a value given to something named like a secret")
    } else if matches(&OPTION, line)
        .chain(matches(&LOGIN_PASSWORD, line))
        .any(is_option)
    {
        Some("a password or token given as an option")
    } else if line.contains("curl") && matches(&CURL_USER, line).any(is_user) {
        Some("a user name and password for curl")
    } else if matches(&HEADER, line).any(is_header) {
        Some("an authorization header")
    } else {
        None
    }
}

/// Whether a URL in `line` has a password in it, or a token as its user name.
pub(super) fn url_has_credentials(line: &str) -> bool {
    let literal = |found: &Captures| without_references(group(found, 1));
    let has_password = |found: Captures| {
        let password = literal(&found);
        !password.is_empty() && !is_stand_in(&password)
    };
    let has_token = |found: Captures| {
        let user = literal(&found);
        is_mixed(&user) && is_secret(&user)
    };
    matches(&USER_INFO, line).any(has_password) || matches(&USER_ONLY, line).any(has_token)
}

/// A word of the shell, or a string in quotes.
struct Value {
    text: String,
    is_quoted: bool,
}

impl Value {
    fn at_start_of(text: &str) -> Self {
        let text = text.split_at(text.floor_char_boundary(MAX_VALUE)).0;
        let string = text.strip_prefix('$').filter(|rest| rest.starts_with(['\'', '"']));
        let text = string.unwrap_or(text);
        if let Some(quote) = text.chars().next().filter(|first| matches!(first, '"' | '\'')) {
            let string = until_quote(text, quote);
            // Nothing is filled in between single quotes, so a `$` there belongs to the value, unless a reference is all
            // there is: that is a script inside the script.
            let filled = without_references(&string);
            let is_literal = quote == '\'' && !filled.is_empty();
            return Self {
                text: if is_literal { string } else { filled },
                is_quoted: true,
            };
        }
        // References first: `$(cat "$file")` has spaces and quotes of its own.
        let bare = without_references(text);
        let ends = |character: char| character.is_whitespace() || "\"';|&)<>,}".contains(character);
        Self {
            text: bare.split(ends).next().unwrap_or_default().to_owned(),
            is_quoted: false,
        }
    }
}

/// What is between the `quote` that `text` starts with and the next one.
fn until_quote(text: &str, quote: char) -> String {
    let mut string = String::new();
    let mut is_escaped = false;
    for character in text.chars().skip(1) {
        if is_escaped {
            is_escaped = false;
        } else if character == '\\' && quote == '"' {
            is_escaped = true;
            continue;
        } else if character == quote {
            break;
        }
        string.push(character);
    }
    string
}

fn without_references(text: &str) -> String {
    let reference = REFERENCE.as_ref();
    reference.map_or_else(String::new, |reference| reference.replace_all(text, "").into_owned())
}

fn is_secret(value: &str) -> bool {
    let is_place = |start: &&str| value.starts_with(*start);
    let length = value.chars().count();
    length >= MIN_LENGTH
        && !value.contains(char::is_whitespace)
        // Where a secret is, not the secret: a path or an address. `url_has_credentials` looks inside addresses.
        && !["/", "~", "./", "../", "@", "-"].iter().any(|start| is_place(&start))
        && !value.contains("://")
        // Without a digit, a short one is a name (`--env-secret API_TOKEN=report-token`) far more often than a secret.
        && (is_mixed(value) || length >= MIN_WORD_LENGTH)
        && !is_stand_in(value)
}

/// Several words, which [`is_secret`] takes for a sentence: a passphrase when there is a digit too.
fn is_passphrase(value: &str) -> bool {
    value.contains(char::is_whitespace) && value.chars().count() >= MIN_LENGTH && is_mixed(value) && !is_stand_in(value)
}

/// `<your-token>`, `changeme-please`, `ghp_…`, `xxxxxxxxxxxx`: something to be replaced.
fn is_stand_in(value: &str) -> bool {
    const STARTS: [&str; 10] = [
        "<",
        "[",
        "your",
        "change",
        "replace",
        "placeholder",
        "example",
        "dummy",
        "redacted",
        "insert",
    ];
    let lower = value.to_lowercase();
    STARTS.iter().any(|start| lower.starts_with(start))
        || lower.contains('…')
        || lower.contains("...")
        || lower.chars().all(|character| matches!(character, 'x' | '*' | '.'))
        || value.chars().count() >= MIN_LENGTH && is_placeholder(value)
}

/// Whether it has a digit and a letter.
fn is_mixed(value: &str) -> bool {
    value.contains(char::is_numeric) && value.contains(char::is_alphabetic)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_pattern_is_one() {
        let first = [
            &ASSIGNMENT,
            &OPTION,
            &CURL_USER,
            &LOGIN_PASSWORD,
            &HEADER,
            &HEADER_VALUE,
        ];
        let others = [&USER_INFO, &USER_ONLY, &REFERENCE, &PAIR];
        assert!(first.iter().chain(&others).all(|pattern| pattern.is_some()));
    }
}
