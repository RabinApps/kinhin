//! What the commands have in common that show something again and again.

use std::future::Future;
use std::time::Duration;

use kinhin_core::redact::LogRedactor;
use kinhin_core::terminal::sanitize;
use kinhin_domain::Redactor;
use serde_json::Value;

use crate::failure::Failure;
use crate::process::Machine;

/// How long a view stays before it is made again.
pub(super) const REFRESH: Duration = Duration::from_secs(2);
/// What stands below a view that is made again.
pub(super) const REFRESHING: &str = "(refreshing every 2s — Ctrl-C to exit)";

/// Does `work`, which only reads, until it is done or the user presses Ctrl-C. That is how one leaves a view, so it is no
/// failure.
pub(super) async fn until_left(
    machine: &Machine,
    work: impl Future<Output = Result<u8, Failure>>,
) -> Result<u8, Failure> {
    let asked = machine.listen_in_terminal()?;
    tokio::select! {
        biased;
        () = asked => Ok(0),
        result = work => result,
    }
}

/// `text` of a forge on a single line, so that a name cannot pretend to be a line of ours.
pub(super) fn one_line(text: &str) -> String {
    sanitize(text).replace(['\n', '\t'], " ")
}

/// `text` without control characters and with its tokens masked. Once more after the control characters are gone, because
/// one can stand in the middle of a token.
pub(super) fn clean(text: &str, redactor: &LogRedactor) -> String {
    redactor.redact(&sanitize(&redactor.redact(text)))
}

/// The dates in the documents of the RPC that [`with_dates`] knows.
const DATES: [&str; 6] = [
    "createdAt",
    "enqueuedAt",
    "fetchedAt",
    "finishedAt",
    "startedAt",
    "updatedAt",
];

/// `document` with dates that a script can read, instead of the numbers of the RPC. Not for one whose keys are names that
/// somebody chose.
pub(super) fn with_dates(mut document: Value) -> Value {
    match &mut document {
        Value::Object(fields) => {
            for (key, value) in fields {
                let date = serde_json::from_value::<kinhin_schema::ReferenceDate>(value.clone());
                *value = match date {
                    Ok(date) if DATES.contains(&key.as_str()) => date.timestamp().to_iso8601().into(),
                    _ => with_dates(value.take()),
                };
            }
        }
        Value::Array(entries) => entries.iter_mut().for_each(|entry| *entry = with_dates(entry.take())),
        _ => {}
    }
    document
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_control_character_hides_no_token() {
        let redactor = LogRedactor::new().unwrap();
        let (start, end) = ("ghp_0123456789abcdef", "ghijABCDEFGHIJ012345");
        for text in [
            format!("x \u{1b}[2J{start}{end}"),
            format!("{start}\u{1b}[31m{end}"),
            format!("{start}{end}"),
        ] {
            let clean = clean(&text, &redactor);
            assert!(!clean.contains(start) && !clean.contains(end), "{clean}");
        }
        assert_eq!(clean("a\u{7} b\n", &redactor), "a b\n");
    }
}
