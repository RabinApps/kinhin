//! Account names.

use std::fmt;

use crate::ForgeId;

/// The name of an `accounts:` entry: 1 to 32 lowercase ASCII letters, digits, `-` or `_`, starting with a letter or a
/// digit. Names end up in Keychain items and CLI flags, so nothing else is let through.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct AccountName(String);

/// A text that is not an account name.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("'{0}' must be lowercase letters, digits, '-' or '_' (max 32)")]
pub struct InvalidAccountName(pub String);

impl AccountName {
    /// Checks `name`.
    ///
    /// # Errors
    /// [`InvalidAccountName`] when it breaks the rule above.
    pub fn new(name: impl Into<String>) -> Result<Self, InvalidAccountName> {
        let name = name.into();
        let alphanumeric = |byte: u8| byte.is_ascii_lowercase() || byte.is_ascii_digit();
        let starts_well = name.bytes().next().is_some_and(alphanumeric);
        let is_tame = name
            .bytes()
            .all(|byte| alphanumeric(byte) || matches!(byte, b'-' | b'_'));
        if starts_well && is_tame && name.len() <= 32 {
            Ok(Self(name))
        } else {
            Err(InvalidAccountName(name))
        }
    }

    /// The name as text.
    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

/// The name a forge's primary account has.
impl From<ForgeId> for AccountName {
    fn from(forge: ForgeId) -> Self {
        Self(forge.as_str().to_owned())
    }
}

impl fmt::Display for AccountName {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str(&self.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tame_names_pass_unchanged() {
        for name in ["github", "a", "0", "work-2", "my_forge", &"x".repeat(32)] {
            let account = AccountName::new(name).unwrap();
            assert_eq!(account.as_str(), name);
            assert_eq!(account.to_string(), name);
        }
    }

    #[test]
    fn other_names_are_refused_with_the_rule() {
        for name in [
            "",
            "-a",
            "_a",
            "Work",
            "a b",
            "a.b",
            "a/b",
            "é",
            "aé",
            "a\n",
            "a\r\n",
            &"x".repeat(33),
        ] {
            assert_eq!(
                AccountName::new(name),
                Err(InvalidAccountName(name.to_owned())),
                "{name:?}"
            );
        }
        assert_eq!(
            AccountName::new("Work").unwrap_err().to_string(),
            "'Work' must be lowercase letters, digits, '-' or '_' (max 32)"
        );
    }

    #[test]
    fn every_forge_names_a_valid_primary_account() {
        for forge in ForgeId::ALL {
            assert_eq!(AccountName::new(forge.as_str()), Ok(AccountName::from(*forge)));
        }
    }
}
