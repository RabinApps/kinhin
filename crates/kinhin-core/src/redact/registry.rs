//! The secrets this process knows.

use std::collections::{BTreeMap, VecDeque};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use super::forms::derived_forms;
use super::matcher::Needle;

/// The shortest value worth masking, in characters.
const MIN_CHARACTERS: usize = 8;
/// How many registration secrets are kept.
const REGISTRATION_LIMIT: usize = 256;

/// Every secret to mask. The lock is a leaf: it is held only to copy pointers or to add a prepared secret.
#[derive(Default)]
pub(super) struct Registry {
    secrets: Mutex<Secrets>,
}

#[derive(Default)]
struct Secrets {
    /// Credentials that were loaded or entered, with their other forms.
    known: BTreeMap<String, Arc<Needle>>,
    /// Material minted for one runner each, newest last.
    registrations: VecDeque<Arc<Needle>>,
}

impl Registry {
    pub(super) fn add_known(&self, secret: &str) {
        let Some(secret) = worth_masking(secret) else {
            return;
        };
        let forms = derived_forms(secret).into_iter();
        let added: Vec<(String, Arc<Needle>)> = forms
            .filter(|form| worth_masking(form).is_some())
            .chain([secret.to_owned()])
            .map(|form| {
                let needle = Arc::new(Needle::new(&form));
                (form, needle)
            })
            .collect();
        self.secrets().known.extend(added);
    }

    pub(super) fn add_registration(&self, secret: &str) {
        let Some(secret) = worth_masking(secret) else {
            return;
        };
        let needle = Arc::new(Needle::new(secret));
        let mut secrets = self.secrets();
        secrets.registrations.retain(|other| *other != needle);
        secrets.registrations.push_back(needle);
        if secrets.registrations.len() > REGISTRATION_LIMIT {
            secrets.registrations.pop_front();
        }
    }

    /// Every secret to look for.
    pub(super) fn needles(&self) -> Vec<Arc<Needle>> {
        let secrets = self.secrets();
        secrets.known.values().chain(&secrets.registrations).cloned().collect()
    }

    fn secrets(&self) -> MutexGuard<'_, Secrets> {
        // No change to the lists can stop half way, so they are whole after a panic too.
        self.secrets.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

/// `secret` without the white space around it, unless it is too short.
fn worth_masking(secret: &str) -> Option<&str> {
    Some(secret.trim()).filter(|secret| secret.chars().count() >= MIN_CHARACTERS)
}
