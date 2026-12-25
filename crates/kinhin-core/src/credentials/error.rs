//! Why a token could not be read or stored. No text here holds a token or a key, nor what a damaged file contains.

use std::io;
use std::time::Duration;

use kinhin_domain::{CategorizedError, ErrorCategory};

use crate::Error;
use crate::paths::Platform;

/// What a [`CredentialStore`](super::CredentialStore) call failed with.
#[derive(Debug, thiserror::Error)]
pub enum CredentialError {
    /// There may be a token, but it could not be read. This is not "no token stored".
    #[error("couldn't read the {account} token from {place}: {source}")]
    Unreadable {
        /// The key of the account.
        account: String,
        /// What messages call the store. It is the Keychain on Linux too, as in Swift.
        place: &'static str,
        /// Why.
        source: StoreError,
    },
    /// The store failed at anything else.
    #[error(transparent)]
    Store(#[from] StoreError),
}

impl CredentialError {
    /// Why it failed, whatever was being done.
    #[must_use]
    pub const fn reason(&self) -> &StoreError {
        match self {
            Self::Unreadable { source, .. } | Self::Store(source) => source,
        }
    }
}

impl CategorizedError for CredentialError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Unreadable { .. } => ErrorCategory::Auth,
            // Swift throws system errors for these, which it does not sort any further.
            Self::Store(_) => ErrorCategory::Other,
        }
    }
}

/// Why the store refused.
#[derive(Debug, thiserror::Error)]
pub enum StoreError {
    /// This build of kinhin cannot keep tokens on this system.
    #[error("this build of kinhin cannot keep tokens on {}", system_name(*.platform))]
    Unavailable {
        /// The system.
        platform: Platform,
    },
    /// The store is locked: it is encrypted, and there is no key.
    #[error(
        "{file} is encrypted and its key is missing; set KINHIN_TOKEN_KEY or KINHIN_TOKEN_KEY_FILE, or restore \
         ~/.config/kinhin/token-key."
    )]
    Locked {
        /// The name of the token file.
        file: String,
    },
    /// This user may not use the store, or another user could tamper with it.
    #[error("{0}")]
    Denied(#[source] Error),
    /// The tool that opens the store's key did not answer in time. It was stopped.
    #[error("systemd-creds did not answer within {} seconds", .0.as_secs())]
    TimedOut(Duration),
    /// The machine refused anything else.
    #[error("{0}")]
    File(#[source] Error),
    /// The key does not open the file, or the file was changed.
    #[error("{file} cannot be decrypted: the key is not the one it was encrypted with, or the file is damaged")]
    WrongKey {
        /// The name of the token file.
        file: String,
    },
    /// It is encrypted in a way this version does not know.
    #[error("{file} is encrypted in a format that this version of kinhin does not know")]
    UnknownFormat {
        /// The name of the token file.
        file: String,
    },
    /// It is not a JSON object of texts.
    #[error("{file} is not a token file (line {line}, column {column})")]
    Malformed {
        /// The name of the token file.
        file: String,
        /// Where it stops making sense.
        line: usize,
        /// Where in that line.
        column: usize,
    },
    /// The key file could not be read.
    // Its path is not named: someone may have put the key itself in the variable.
    #[error("the token key in {place} cannot be read: {source}")]
    KeyFile {
        /// What names the file.
        place: &'static str,
        /// Why.
        source: Error,
    },
    /// The key file holds no key.
    #[error("the token key in {place} is empty")]
    EmptyKey {
        /// What names the file.
        place: &'static str,
    },
    /// `systemd-creds` could not be started.
    #[error("systemd-creds could not be started: {0}")]
    ToolNotStarted(#[source] io::Error),
    /// `systemd-creds` is missing or cannot do this.
    #[error("{0}")]
    Tool(String),
    /// The sealed key is not the one that was sealed.
    #[error("systemd-creds did not give back the key it was given")]
    KeyNotKept,
    /// There is no home directory to put the key in.
    #[error("there is no home directory to keep the token key in")]
    NoHome,
    /// The encryption itself failed.
    #[error("the tokens could not be encrypted")]
    NotEncrypted,
    /// The store of Windows is locked: it opens only for a session with the user's logon.
    #[error(
        "the Windows Credential Manager is closed to this session; sign in to Windows, or let the task or service log \
         on with the password of its user"
    )]
    NoLogon,
    /// Windows has no room for a token or a name of this length.
    #[error("the token or its name is too long for the Windows Credential Manager, which takes at most {limit} bytes")]
    TooLong {
        /// The most it takes.
        limit: u32,
    },
    /// The entry holds something that kinhin did not store, or it is damaged.
    #[error("its entry in the Windows Credential Manager is damaged: it is not a text")]
    NotText,
    /// macOS wants to ask the user first, or was told no.
    #[error(
        "macOS refused: the Keychain is locked, or the entry is from another build of kinhin. Unlock it, then run \
         `kinhin auth repair` in Terminal and answer with Always Allow"
    )]
    KeychainRefused,
    /// macOS did not answer in time.
    #[error("the Keychain did not answer within {} seconds", .0.as_secs())]
    KeychainSilent(Duration),
    /// The entry holds something that kinhin did not store, or it is damaged.
    #[error("its entry in the Keychain is damaged: it is not a text")]
    KeychainNotText,
    /// macOS refused anything else.
    #[error("the Keychain failed: {0}")]
    Keychain(String),
    /// Windows refused anything else.
    #[error("the Windows Credential Manager failed: {0}")]
    CredentialManager(String),
}

const fn system_name(platform: Platform) -> &'static str {
    match platform {
        Platform::MacOs => "macOS",
        Platform::Linux => "Linux",
        Platform::Windows => "Windows",
    }
}

impl From<Error> for StoreError {
    fn from(error: Error) -> Self {
        let is_denied = match &error {
            Error::Os(source) | Error::NotWritten { source, .. } => source.kind() == io::ErrorKind::PermissionDenied,
            Error::UntrustedOwner { .. } => true,
            Error::NotADirectory
            | Error::NoFileName
            | Error::NotARegularFile
            | Error::TooLarge { .. }
            | Error::GrewPastLimit { .. } => false,
        };
        if is_denied {
            Self::Denied(error)
        } else {
            Self::File(error)
        }
    }
}

/// Keeps only texts: some of these errors hold the bytes of the entry.
impl From<keyring_core::Error> for StoreError {
    fn from(error: keyring_core::Error) -> Self {
        match error {
            keyring_core::Error::NoStorageAccess(_) => Self::NoLogon,
            keyring_core::Error::TooLong(_, limit) => Self::TooLong { limit },
            keyring_core::Error::PlatformFailure(source) => Self::CredentialManager(source.to_string()),
            other => Self::CredentialManager(other.to_string()),
        }
    }
}

impl From<io::Error> for StoreError {
    fn from(error: io::Error) -> Self {
        Error::Os(error).into()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // TokenReadFailureTests.testUnreadableErrorNamesTheAccountAndTheReason
    #[test]
    fn an_unreadable_token_names_its_account_and_the_reason() {
        let error = CredentialError::Unreadable {
            account: "github-pat".to_owned(),
            place: "the Keychain",
            source: StoreError::Tool("User canceled (-128)".to_owned()),
        };
        assert_eq!(
            error.to_string(),
            "couldn't read the github-pat token from the Keychain: User canceled (-128)"
        );
        assert_eq!(error.category(), ErrorCategory::Auth);
        assert_eq!(error.reason().to_string(), "User canceled (-128)");
        let error = CredentialError::from(StoreError::TimedOut(Duration::from_secs(20)));
        assert_eq!(error.to_string(), "systemd-creds did not answer within 20 seconds");
        assert_eq!(error.category(), ErrorCategory::Other);
        assert_eq!(format!("{:?}", error.reason()), "TimedOut(20s)");
    }

    #[test]
    fn only_a_refused_permission_or_owner_is_a_denial() {
        let not_written = |kind: io::ErrorKind| Error::NotWritten {
            source: kind.into(),
            leftover: None,
        };
        for (error, is_denied) in [
            (Error::Os(io::ErrorKind::PermissionDenied.into()), true),
            (not_written(io::ErrorKind::PermissionDenied), true),
            (Error::UntrustedOwner { uid: 501 }, true),
            (Error::Os(io::ErrorKind::StorageFull.into()), false),
            (not_written(io::ErrorKind::StorageFull), false),
            (Error::NotADirectory, false),
            (Error::NotARegularFile, false),
        ] {
            let text = error.to_string();
            let error = StoreError::from(error);
            assert_eq!(matches!(error, StoreError::Denied(_)), is_denied);
            assert_eq!(error.to_string(), text);
        }
        let error = StoreError::from(io::Error::from(io::ErrorKind::PermissionDenied));
        assert_eq!(format!("{error:?}"), "Denied(Os(Kind(PermissionDenied)))");
    }

    #[test]
    fn the_keychain_says_what_to_do() {
        let text = StoreError::KeychainRefused.to_string();
        assert!(text.contains("`kinhin auth repair`"), "{text}");
        let silent = StoreError::KeychainSilent(Duration::from_secs(5)).to_string();
        assert_eq!(silent, "the Keychain did not answer within 5 seconds");
    }

    #[test]
    fn each_system_has_its_name() {
        let names = [Platform::MacOs, Platform::Linux, Platform::Windows].map(system_name);
        assert_eq!(names, ["macOS", "Linux", "Windows"]);
    }
}
