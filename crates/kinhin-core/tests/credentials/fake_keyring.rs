//! A stand-in for the Windows Credential Manager, on every system. Like the real one it does not tell capitals from small
//! letters, also holds the entries of other programs, and has room for 2,560 bytes per entry.

use std::any::Any;
use std::collections::{BTreeMap, HashMap};
use std::sync::{Arc, Mutex};

use keyring_core::api::{CredentialApi, CredentialStoreApi};
use keyring_core::{Credential, Entry, Error, Result};

const LIMIT: usize = 2560;

/// A call that can fail.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Step {
    Build,
    Search,
    Read,
    Write,
    Remove,
}

type Specifiers = Option<(String, String)>;

#[derive(Default)]
struct State {
    /// By name, in small letters.
    entries: BTreeMap<String, (Specifiers, Vec<u8>)>,
    failure: Option<(Step, Error)>,
}

/// One user's store. A clone is the same store.
#[derive(Clone, Default)]
pub(crate) struct FakeKeyring(Arc<Mutex<State>>);

impl FakeKeyring {
    /// Makes the next `step` fail with `error`.
    pub(crate) fn fail(&self, step: Step, error: Error) {
        self.0.lock().unwrap().failure = Some((step, error));
    }

    /// Stores `bytes` as another program would.
    pub(crate) fn plant(&self, specifiers: Option<(&str, &str)>, bytes: &[u8]) {
        let specifiers = specifiers.map(|(service, user)| (service.to_owned(), user.to_owned()));
        self.entry(specifiers).set_secret(bytes).unwrap();
    }

    /// The names of all entries.
    pub(crate) fn names(&self) -> Vec<String> {
        self.0.lock().unwrap().entries.keys().cloned().collect()
    }

    fn entry(&self, specifiers: Specifiers) -> FakeEntry {
        let name = specifiers.as_ref().map(|(service, user)| format!("{user}@{service}"));
        FakeEntry {
            keyring: self.clone(),
            name: name.unwrap_or_else(|| "foreign".to_owned()).to_lowercase(),
            specifiers,
        }
    }

    fn enter(&self, step: Step) -> Result<()> {
        let failure = &mut self.0.lock().unwrap().failure;
        match failure.take_if(|(planned, _)| *planned == step) {
            Some((_, error)) => Err(error),
            None => Ok(()),
        }
    }
}

impl CredentialStoreApi for FakeKeyring {
    fn vendor(&self) -> String {
        "a test".to_owned()
    }

    fn id(&self) -> String {
        "fake".to_owned()
    }

    fn build(&self, service: &str, user: &str, modifiers: Option<&HashMap<&str, &str>>) -> Result<Entry> {
        assert_eq!(modifiers, Some(&HashMap::from([("persistence", "Local")])));
        self.enter(Step::Build)?;
        let entry = self.entry(Some((service.to_owned(), user.to_owned())));
        Ok(Entry::new_with_credential(Arc::new(entry)))
    }

    fn search(&self, _spec: &HashMap<&str, &str>) -> Result<Vec<Entry>> {
        self.enter(Step::Search)?;
        let specifiers: Vec<_> = self
            .0
            .lock()
            .unwrap()
            .entries
            .values()
            .map(|(of, _)| of.clone())
            .collect();
        let entries = specifiers.into_iter().map(|of| Arc::new(self.entry(of)));
        Ok(entries.map(|entry| Entry::new_with_credential(entry)).collect())
    }

    fn as_any(&self) -> &dyn Any {
        self
    }
}

struct FakeEntry {
    keyring: FakeKeyring,
    name: String,
    specifiers: Specifiers,
}

impl CredentialApi for FakeEntry {
    fn set_secret(&self, secret: &[u8]) -> Result<()> {
        self.keyring.enter(Step::Write)?;
        if secret.len() > LIMIT {
            return Err(Error::TooLong("secret".to_owned(), 2560));
        }
        let entry = (self.specifiers.clone(), secret.to_vec());
        self.keyring.0.lock().unwrap().entries.insert(self.name.clone(), entry);
        Ok(())
    }

    fn get_secret(&self) -> Result<Vec<u8>> {
        self.keyring.enter(Step::Read)?;
        let state = self.keyring.0.lock().unwrap();
        let entry = state.entries.get(&self.name);
        entry.map(|(_, bytes)| bytes.clone()).ok_or(Error::NoEntry)
    }

    fn delete_credential(&self) -> Result<()> {
        self.keyring.enter(Step::Remove)?;
        let removed = self.keyring.0.lock().unwrap().entries.remove(&self.name);
        removed.map(drop).ok_or(Error::NoEntry)
    }

    fn get_credential(&self) -> Result<Option<Arc<Credential>>> {
        Ok(None)
    }

    fn get_specifiers(&self) -> Option<(String, String)> {
        self.specifiers.clone()
    }

    fn as_any(&self) -> &dyn Any {
        self
    }
}
