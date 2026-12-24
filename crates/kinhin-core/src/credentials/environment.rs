//! The environment of the process, as a value.

use std::collections::BTreeMap;
use std::ffi::{OsStr, OsString};
use std::fmt;

use kinhin_domain::Secret;

use super::Account;

/// Environment variables: `std::env::vars_os().collect()`. Some hold tokens, so its `Debug` form shows only names.
#[derive(Clone, Default, PartialEq, Eq)]
pub struct Environment(BTreeMap<OsString, OsString>);

impl Environment {
    /// The value of `name`, unless it is empty.
    #[must_use]
    pub fn value(&self, name: &str) -> Option<&OsStr> {
        let value = self.0.get(OsStr::new(name)).map(OsString::as_os_str);
        value.filter(|value| !value.is_empty())
    }

    /// The names of all of them.
    pub fn names(&self) -> impl Iterator<Item = String> {
        self.0.keys().map(|name| name.to_string_lossy().into_owned())
    }

    /// The token in the variable of `account`, without the white space around it. A blank one is none.
    pub(super) fn token(&self, account: &Account) -> Option<Secret<String>> {
        let value = self.value(account.variable())?.to_string_lossy();
        let token = value.trim();
        (!token.is_empty()).then(|| Secret::new(token.to_owned()))
    }

    #[cfg(unix)]
    pub(super) const fn variables(&self) -> &BTreeMap<OsString, OsString> {
        &self.0
    }
}

impl<K: Into<OsString>, V: Into<OsString>> FromIterator<(K, V)> for Environment {
    fn from_iter<I: IntoIterator<Item = (K, V)>>(variables: I) -> Self {
        let variables = variables.into_iter();
        Self(variables.map(|(name, value)| (name.into(), value.into())).collect())
    }
}

impl fmt::Debug for Environment {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.debug_set().entries(self.0.keys()).finish()
    }
}
