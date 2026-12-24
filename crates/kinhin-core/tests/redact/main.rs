//! Masking credentials: `LogRedactorTests` and `LogRedactorHostileTests` in Swift.
#![cfg(test)]

mod chunked;
mod excerpts;
mod rules;
mod secrets;

use std::sync::LazyLock;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::Redactor;

/// A redactor that knows `secrets`.
fn knowing(secrets: &[&str]) -> LogRedactor {
    let redactor = LogRedactor::new().unwrap();
    for secret in secrets {
        redactor.register_secret(secret);
    }
    redactor
}

/// Masks with the rules alone.
fn redact(text: &str) -> String {
    static RULES: LazyLock<LogRedactor> = LazyLock::new(|| knowing(&[]));
    RULES.redact(text)
}
