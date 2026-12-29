//! Looks for credentials in a recipe before it leaves this machine: everybody in the workspace can read it, and every
//! version is kept. `RecipeSecretScan.swift`.
//!
//! It says where something is and what it looks like, never the value, and it errs towards saying something. A reference
//! to a secret (`"$TOKEN"`, `$(security …)`) is none, and is left alone.

use std::collections::BTreeSet;
use std::fmt;

use kinhin_core::redact::LogRedactor;
use serde::Serialize;

use super::Recipe;
use super::pattern::{Pattern, after, group, is_match, matches, pattern};
use super::secret_assignments::{assigned, url_has_credentials};

/// Something in a recipe that looks like a credential.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct SecretFinding {
    /// `setup script`, `labels` or `toolchains`.
    pub place: &'static str,
    /// The line of the script, or which value of the list, from 1.
    pub line: usize,
    /// What it looks like, such as `a GitHub token`.
    pub kind: &'static str,
}

const SCRIPT: &str = "setup script";
const IN_URL: &str = "a URL with a password in it";
const PRIVATE_KEY: &str = "a private key";
/// How many lines behind the first one of a private key are read to tell one from a mention.
pub(super) const KEY_LINES: usize = 3;

impl fmt::Display for SecretFinding {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let unit = if self.place == SCRIPT { "line" } else { "value" };
        write!(f, "{}, {unit} {}: {}", self.place, self.line, self.kind)
    }
}

/// Every likely credential in `recipe`, in the order in which a reader meets them. `redactor` knows the tokens of this
/// machine.
#[must_use]
pub fn find_secrets(recipe: &Recipe, redactor: &LogRedactor) -> Vec<SecretFinding> {
    let mut findings = in_script(recipe.provision_script.as_deref().unwrap_or_default(), redactor);
    findings.extend(in_values(&recipe.labels, "labels", redactor));
    let tools = recipe.toolchains.clone().unwrap_or_default();
    let names = [tools.specs, tools.brew, tools.stacks].into_iter().flatten().flatten();
    // The checksum is left out: it is long, looks random, and is public.
    let releases = tools.releases.into_iter().flatten();
    let releases = releases.flat_map(|(tool, release)| [Some(tool), release.repository, release.base_url]);
    let values: Vec<_> = names.chain(releases.flatten()).collect();
    findings.extend(in_values(&values, "toolchains", redactor));
    findings
}

/// Every likely credential in a script.
pub(super) fn in_script(script: &str, redactor: &LogRedactor) -> Vec<SecretFinding> {
    let lines: Vec<_> = script.split('\n').collect();
    let numbered = (1_usize..).zip(&lines);
    let findings = numbered.flat_map(|(line, text)| {
        let following = lines.iter().skip(line).take(KEY_LINES).copied().collect::<Vec<_>>();
        kinds(text, &following, redactor)
            .into_iter()
            .map(move |kind| SecretFinding {
                place: SCRIPT,
                line,
                kind,
            })
    });
    findings.collect()
}

fn in_values(values: &[String], place: &'static str, redactor: &LogRedactor) -> Vec<SecretFinding> {
    let numbered = (1_usize..).zip(values);
    let findings = numbered.flat_map(|(line, value)| {
        let kinds = kinds(value, &[], redactor).into_iter();
        kinds.map(move |kind| SecretFinding { place, line, kind })
    });
    findings.collect()
}

/// What `line` seems to hold, each kind once. `following` is needed for a private key, whose first line says nothing.
fn kinds(line: &str, following: &[&str], redactor: &LogRedactor) -> Vec<&'static str> {
    let found = plain_kinds(line, following, false);
    if !found.is_empty() {
        // The more exact kinds win: a GitHub token that is given to GITHUB_TOKEN is one finding, not two.
        return found;
    }
    let other = assigned(line).or_else(|| redactor.finds_known(line).then_some("a token kinhin has stored"));
    other.into_iter().collect()
}

/// The kinds that look like nothing else: tokens of known shapes, private keys, and URLs with a password. For files that
/// other people wrote, where a name such as `password=` mostly stands before a setting.
pub(super) fn distinct_kinds(line: &str, following: &[&str]) -> Vec<&'static str> {
    // `sk-` also starts the names of CSS classes, so a token has to have a digit in it.
    plain_kinds(line, following, true)
}

fn plain_kinds(line: &str, following: &[&str], needs_digit: bool) -> Vec<&'static str> {
    let has = |pattern: &Pattern| {
        let mut found = matches(pattern, line).map(|found| group(&found, 0));
        found.any(|token| !is_placeholder(token) && (!needs_digit || token.contains(char::is_numeric)))
    };
    let mut found: Vec<_> = TOKENS
        .iter()
        .filter(|(_, pattern)| has(pattern))
        .map(|(kind, _)| *kind)
        .collect();
    // Two patterns share a kind.
    found.dedup();
    if holds_private_key(line, following) {
        found.push(PRIVATE_KEY);
    }
    if found.is_empty() && url_has_credentials(line) {
        found.push(IN_URL);
    }
    found
}

/// The shapes of the tokens that services hand out. The log redactor masks most of them too.
static TOKENS: [(&str, Pattern); 21] = [
    ("a GitHub token", pattern!(r"\bgh[pousr]_[A-Za-z0-9]{20,}")),
    ("a GitHub token", pattern!(r"\bgithub_pat_[A-Za-z0-9_]{20,}")),
    (
        "a GitLab token",
        pattern!(r"\bgl(?:pat|rt|cbt|ptt|oas)-[A-Za-z0-9_-]{10,}"),
    ),
    ("a GitLab runner registration token", pattern!(r"\bGR1[0-9a-f]{20,}")),
    ("an AWS access key", pattern!(r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b")),
    ("a Slack token", pattern!(r"\bxox[abposr]-[A-Za-z0-9-]{10,}")),
    (
        "a Slack webhook URL",
        pattern!(r"(?i)hooks\.slack\.com/(?:services|workflows|triggers)/[A-Za-z0-9]{5,}/[A-Za-z0-9/]{8,}"),
    ),
    (
        "a Discord webhook URL",
        pattern!(r"(?i)discord(?:app)?\.com/api(?:/v\d+)?/webhooks/\d{5,}/[A-Za-z0-9_-]{20,}"),
    ),
    ("a Stripe key", pattern!(r"\b[sr]k_(?:live|test)_[A-Za-z0-9]{16,}")),
    ("a Stripe webhook secret", pattern!(r"\bwhsec_[A-Za-z0-9+/=]{20,}")),
    ("an npm token", pattern!(r"\bnpm_[A-Za-z0-9]{30,}")),
    ("an API key", pattern!(r"\bsk-[A-Za-z0-9_-]{20,}")),
    ("a Google API key", pattern!(r"\bAIza[A-Za-z0-9_-]{35}")),
    ("a PyPI token", pattern!(r"\bpypi-[A-Za-z0-9_-]{40,}")),
    ("a Docker Hub token", pattern!(r"\bdckr_[a-z]{3}_[A-Za-z0-9_-]{20,}")),
    ("a Hugging Face token", pattern!(r"\bhf_[A-Za-z0-9]{30,}")),
    ("an age private key", pattern!(r"\bAGE-SECRET-KEY-1[A-Z0-9]{50,}")),
    ("an Atlassian token", pattern!(r"\bAT(?:CTT|ATT)[A-Za-z0-9_=.-]{20,}")),
    ("a Bitbucket app password", pattern!(r"\bATBB[A-Za-z0-9]{20,}")),
    ("a Buildkite token", pattern!(r"\bbkua_[A-Za-z0-9]{20,}")),
    (
        "a signed web token (JWT)",
        pattern!(r"\beyJ[A-Za-z0-9_-]{5,}\.eyJ[A-Za-z0-9_-]{5,}(?:\.[A-Za-z0-9_-]+)?"),
    ),
];

/// `ghp_xxxxxxxxxxxxxxxxxxxx`, `AKIAIOSFODNN7EXAMPLE`: written to show a shape. A real token of these lengths never has so
/// few different characters.
pub(super) fn is_placeholder(value: &str) -> bool {
    let last: BTreeSet<_> = value.chars().rev().take(12).collect();
    last.len() <= 3 || value.to_lowercase().contains("example")
}

static KEY_HEADER: Pattern = pattern!("-----BEGIN [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----");
static KEY_BODY: Pattern = pattern!(r#"^(?:\\n|\\r|[\s"'#|>+-])*(?:[A-Za-z0-9+/=]{16,}|Proc-Type:|Comment:|Version:)"#);

/// A header with something behind it, on the same line or on the next one that is not blank. A header alone is a mention,
/// as in `grep "BEGIN PRIVATE KEY"`.
fn holds_private_key(line: &str, following: &[&str]) -> bool {
    let next = following.iter().find(|line| !line.trim().is_empty()).copied();
    let is_body = |text: &str| is_match(&KEY_BODY, text);
    matches(&KEY_HEADER, line).any(|header| is_body(after(&header, line)) || next.is_some_and(is_body))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_pattern_is_one() {
        assert!(TOKENS.iter().all(|(_, pattern)| pattern.is_some()));
        assert!(KEY_HEADER.is_some() && KEY_BODY.is_some());
    }
}
