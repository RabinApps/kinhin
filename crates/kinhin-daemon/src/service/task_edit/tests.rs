use std::cell::RefCell;
use std::collections::BTreeMap;

use kinhin_core::credentials::StoreError;

use super::*;

/// Saves two secrets, `a` over an old value and the new `b`, in a store where the `broken` changes fail. Returns the
/// outcome and what the store has then.
fn saved_with(broken: &[&str], save: Result<(), Refusal>) -> (Result<(), String>, String) {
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
    let done = with_secrets(swap, &secrets, || save).map_err(|why| why.reason().to_owned());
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
    let refused = || Err(Refusal::new("no"));
    let failed = |why: String| Err(why);
    assert_eq!(saved_with(&[], Ok(())), (Ok(()), "task:a=new task:b=new".to_owned()));
    assert_eq!(
        saved_with(&[], refused()),
        (failed("no".to_owned()), "task:a=old".to_owned())
    );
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
