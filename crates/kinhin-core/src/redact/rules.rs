//! The formats of common credentials.
//!
//! The patterns are those of `LogRedactor.swift`, for an engine whose time is linear in the text and which has no
//! look-around: what Swift looks behind at is matched and kept, and [`password_length`] does what it looks ahead for.

use regex::{NoExpand, Regex};

use super::MASK;
use What::{AfterGroup, All, UrlPassword};

/// What is masked of a match.
#[derive(Clone, Copy)]
enum What {
    /// All of it.
    All,
    /// What follows its first group.
    AfterGroup,
    /// Nothing of the match, but the password of a URL right behind it.
    UrlPassword,
}

/// The patterns, in the order they are applied.
const RULES: &[(&str, What)] = &[
    // A PEM private key, across lines when the text holds them. A block that is cut short is masked to the end.
    (
        r"(?s)-----BEGIN [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----.*?(?:-----END [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----|\z)",
        All,
    ),
    // Webhook URLs whose path is the secret: Slack, Discord, Teams and other `/webhook…/` paths, and the hosted services
    // where the first segment of the path is the secret.
    (
        r#"(?i)(https?://hooks\.slack\.com/(?:services|workflows|triggers)/)[^\s'"<>)]+"#,
        AfterGroup,
    ),
    (
        r#"(?i)(https?://(?:[a-z0-9-]+\.)?discord(?:app)?\.com/api(?:/v\d+)?/webhooks/)[^\s'"<>)]+"#,
        AfterGroup,
    ),
    (
        r#"(?i)(https?://[^\s'"<>/]+/(?:[^\s'"<>]{0,200}?/)?webhooks?[a-z0-9]*/)[^\s'"<>)]+"#,
        AfterGroup,
    ),
    (
        r#"(?i)(https?://(?:ntfy\.sh|webhook\.site|hc-ping\.com|hooks\.zapier\.com|hooks\.airtable\.com)/)[^\s'"<>?#)]+"#,
        AfterGroup,
    ),
    (r#"(?i)(api\.telegram\.org/bot)[^/\s'"]+"#, AfterGroup),
    // Signed query parameters (`sig=` of Azure Logic Apps).
    (r#"(?i)([?&](?:sig|signature|auth)=)[^&\s'"<>]+"#, AfterGroup),
    // JWTs (header and payload both start with `eyJ`), AWS access key ids, `sk-` keys (OpenAI, Anthropic), Stripe keys,
    // npm tokens and Slack tokens.
    (
        r"\beyJ[A-Za-z0-9_-]{5,}\.eyJ[A-Za-z0-9_-]{5,}(?:\.[A-Za-z0-9_-]+)?",
        All,
    ),
    (r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b", All),
    (r"\bsk-[A-Za-z0-9_-]{20,}", All),
    (r"\b[sr]k_(?:live|test)_[A-Za-z0-9]{16,}", All),
    (r"\bnpm_[A-Za-z0-9]{30,}", All),
    (r"\bxox[abposr]-[A-Za-z0-9-]{10,}", All),
    // GitHub tokens, then those of GitLab, Bitbucket (Atlassian) and Buildkite.
    (r"\bgh[pousr]_[A-Za-z0-9]{20,}", All),
    (r"\bgithub_pat_[A-Za-z0-9_]{20,}", All),
    (r"\bgl(?:pat|rt|cbt|ptt|oas)-[A-Za-z0-9_-]{10,}", All),
    (r"\bAT(?:CTT|ATT)[A-Za-z0-9_=.-]{20,}", All),
    (r"\bbkua_[A-Za-z0-9]{20,}", All),
    // GitLab's header.
    (r#"(?i)(private-token:?\s*)[^\s'"]+"#, AfterGroup),
    // Authorization headers.
    (
        r#"(?i)(authorization["']?[:=]?\s*["']?(?:token|bearer|basic)(?:\s|%20|\+)+)[^\s'"]+"#,
        AfterGroup,
    ),
    // Command line flags: `--token abc`, `--token 'abc'`, `--token=abc`.
    (
        r#"(?i)(--(?:token|pat|password)[\s=]+)(?:'[^']*'|"[^"]*"|[^\s'"]+)"#,
        AfterGroup,
    ),
    // Bearer credentials outside a header.
    (r"(?i)\b(bearer(?:\s|%20|\+)+)[A-Za-z0-9._~+/=%-]{16,}", AfterGroup),
    // Bitbucket app passwords, and GitLab's old registration tokens.
    (r"\bATBB[A-Za-z0-9]{20,}", All),
    (r"\bGR1[0-9a-f]{20,}", All),
    // Passwords in a URL, `scheme://user:password@host`: the part in front of one.
    (r"://[^/\s:@]{1,128}:", UrlPassword),
    // `key=value` and `key: value`, with JSON-quoted keys (`"token": "x"`) too. The key may end a longer name
    // (`GITHUB_TOKEN`), but only after `_` or `-` with a letter or digit in front.
    (
        r#"(?i)((?:\b|[A-Za-z0-9][_-])(?:access_?token|api[_-]?key|password|secret_?(?:access_?)?key|secret|token|pat)["']?\s*[=:]\s*)(?:'[^']*'|"[^"]*"|[^\s,;'"}]+)"#,
        AfterGroup,
    ),
];

/// The longest password looked for in a URL, in characters.
const MAX_URL_PASSWORD: usize = 1024;

/// The compiled patterns.
pub(super) struct Rules(Vec<(Regex, What)>);

impl Rules {
    pub(super) fn compile() -> Result<Self, regex::Error> {
        let compile = |(pattern, what): &(&str, What)| Regex::new(pattern).map(|pattern| (pattern, *what));
        RULES.iter().map(compile).collect::<Result<_, _>>().map(Self)
    }

    /// `text` with what looks like a credential masked.
    pub(super) fn apply(&self, text: String) -> String {
        self.0.iter().fold(text, |text, (pattern, what)| match what {
            All => pattern.replace_all(&text, NoExpand(MASK)).into_owned(),
            AfterGroup => pattern.replace_all(&text, format!("${{1}}{MASK}")).into_owned(),
            UrlPassword => mask_url_passwords(pattern, &text),
        })
    }
}

fn mask_url_passwords(user: &Regex, text: &str) -> String {
    let mut masked = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(found) = user.find(rest) {
        let (before, after) = rest.split_at(found.end());
        if let Some(length) = password_length(after) {
            masked.push_str(before);
            masked.push_str(MASK);
            rest = after.split_at(length).1;
        } else {
            // The colon at the end can start the next match.
            let (before, after) = rest.split_at(found.end() - 1);
            masked.push_str(before);
            rest = after;
        }
    }
    masked + rest
}

/// How long the password is that `text` starts with; `None` when it starts with none. It ends at an `@` and can hold a
/// `/`, so a port with a path (`443/owner/name@v1`) must not be taken for one. It cannot hold `://`, where another URL
/// starts.
fn password_length(text: &str) -> Option<usize> {
    let after_digits = text.trim_start_matches(|character: char| character.is_ascii_digit());
    let is_port = after_digits.len() < text.len()
        && !after_digits.starts_with(|character: char| character != '/' && !character.is_whitespace());
    let mut start = text.char_indices().take(MAX_URL_PASSWORD + 1);
    let end = start.find(|(_, character)| *character == '@' || character.is_whitespace());
    end.filter(|(length, character)| *character == '@' && *length > 0 && !is_port)
        .map(|(length, _)| length)
        .filter(|length| !text.split_at(*length).0.contains("://"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_password_ends_at_the_host() {
        for (text, expected) in [
            ("pass@host", Some(4)),
            ("pa/ss@host", Some(5)),
            ("443@host", Some(3)),
            ("443x/y@host", Some(6)),
            ("443/owner/name@v1", None),
            ("443", None),
            ("443 a@b", None),
            ("@host", None),
            ("pass", None),
            ("pass word@host", None),
            ("a://b@host", None),
            (&("é".repeat(1024) + "@"), Some(2048)),
            (&("é".repeat(1025) + "@"), None),
        ] {
            assert_eq!(password_length(text), expected, "{text}");
        }
    }

    #[test]
    fn every_password_of_a_line_is_masked() {
        let rules = Rules::compile().unwrap();
        for (text, expected) in [
            ("a://u:p1@h b://v:p2@i", "a://u:[REDACTED]@h b://v:[REDACTED]@i"),
            ("a://u:://v:p2@i", "a://u:://v:[REDACTED]@i"),
            ("a://h:443/x b://v:p2@i.", "a://h:443/x b://v:[REDACTED]@i."),
        ] {
            assert_eq!(rules.apply(text.to_owned()), expected);
        }
    }
}
