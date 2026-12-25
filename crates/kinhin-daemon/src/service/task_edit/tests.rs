use std::cell::RefCell;
use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::credentials::{SessionTokens, Settings, StoreError};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::paths::Platform;
use kinhin_core::redact::LogRedactor;

use super::*;

/// Saves two secrets, `a` over an old value and the new `b`, in a store where the `broken` changes fail. Returns the
/// outcome and what the store has then.
fn saved_with(broken: &[&str], save: Result<(), NotSaved>) -> (Result<(), String>, String) {
    let values = RefCell::new(BTreeMap::from([("task:a".to_owned(), "old".to_owned())]));
    let swap = |account: &Account, value: Option<&Secret<String>>| {
        let (key, value) = (account.key().to_owned(), value.map(|value| value.expose().clone()));
        let change = format!("{key}={}", value.as_deref().unwrap_or("-"));
        if broken.contains(&change.as_str()) {
            return Err(CredentialError::from(StoreError::NoHome));
        }
        let mut values = values.borrow_mut();
        let old = match value {
            Some(value) => values.insert(key, value),
            None => values.remove(&key),
        };
        Ok(old.map(Secret::new))
    };
    let secrets = ["a", "b"].map(|item| (Account::task(item), Secret::new("new".to_owned())));
    let save = || save.map(|()| ConfigEditReplyOutcome::Saved);
    let done = with_secrets(swap, &secrets, save).map(drop);
    let done = done.map_err(|why| why.into_refusal().into_reason());
    let left: Vec<_> = values
        .borrow()
        .iter()
        .map(|(key, value)| format!("{key}={value}"))
        .collect();
    (done, left.join(" "))
}

#[test]
fn all_secrets_are_saved_or_none() {
    let no_home = "there is no home directory to keep the token key in";
    let refused = || Err(Refusal::new("no").into());
    let failed = |why: String| Err(why);
    assert_eq!(saved_with(&[], Ok(())), (Ok(()), "task:a=new task:b=new".to_owned()));
    assert_eq!(
        saved_with(&[], refused()),
        (failed("no".to_owned()), "task:a=old".to_owned())
    );
    let (why, left) = saved_with(&[], Err(NotSaved::Conflict));
    assert_eq!((why, left.as_str()), (failed(conflict().into_reason()), "task:a=old"));
    assert_eq!(
        saved_with(&["task:b=new"], Ok(())),
        (failed(format!("nothing was saved: {no_home}")), "task:a=old".to_owned())
    );
    // The first one is put back even when the second one cannot be.
    assert_eq!(
        saved_with(&["task:b=-"], refused()),
        (
            failed(format!("no — and a secret still has its new value: {no_home}")),
            "task:a=old task:b=new".to_owned()
        )
    );
}

#[test]
fn a_refusal_shows_no_secret() {
    let redactor = LogRedactor::new().unwrap();
    let shown = |why: NotSaved| why.redacted(&redactor).into_refusal().into_reason();
    let token = format!("ghp_{}", "a1B2".repeat(9));
    let refused = shown(Refusal::new(format!("no {token}")).into());
    assert!(refused.starts_with("no ") && !refused.contains(&token), "{refused}");
    assert_eq!(shown(NotSaved::Conflict), conflict().into_reason());
}

#[test]
fn a_swap_tells_what_was_there() {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    let (clock, sink) = (Arc::new(SystemClock::new()), Box::new(std::io::sink()));
    let (log, _writer) = Log::new(LogOptions::default(), Arc::clone(&redactor), clock, sink);
    let environment = [("KINHIN_TOKEN_STORE", "env"), ("KINHIN_TOKEN_TASK_A", "old")];
    let settings = Settings {
        os: Arc::new(SystemOs),
        log,
        redactor,
        platform: Platform::CURRENT,
        support: PathBuf::new(),
        environment: environment.into_iter().collect(),
        session: SessionTokens::default(),
    };
    let new = Secret::new("new".to_owned());
    let swapped = |item: &str, value| {
        let old = swap(&settings, &Account::task(item), value).unwrap();
        old.map(|old| old.expose().clone())
    };
    assert_eq!(swapped("a", Some(&new)).as_deref(), Some("old"));
    // Also this store has it as long as the program runs.
    assert_eq!(swapped("a", None).as_deref(), Some("new"));
    assert_eq!(swapped("b", None), None);
}
