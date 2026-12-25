//! `kinhin config export` and `import`: moving the config to another machine. `ConfigTransfer.swift`.
//!
//! An export has no secret. Tokens are never in a config, and what else is one in it is cut out: Swift exports the address
//! of a webhook as it is. An import refuses such a gap instead of writing it into a config.

use std::path::PathBuf;

use kinhin_config::{Account, Config, redirected_tokens, review, with_export_header, without_export_header};
use kinhin_core::host;
use kinhin_core::os::FileKind;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::redact::MASK;
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_schema::Timestamp;
use tokio::task::spawn_blocking;

use crate::doctor::TokenState;
use crate::{SetupError, TokenOwner, Workshop};

/// The most an import reads. A real config has a few kilobytes.
pub const MAX_IMPORT_BYTES: u64 = 1024 * 1024;

/// Why a config was not exported or imported, without anything secret. An import has changed nothing then.
#[derive(Debug, thiserror::Error)]
#[error("{text}")]
pub struct TransferError {
    text: String,
    category: ErrorCategory,
}

impl TransferError {
    /// The config to import has more than [`MAX_IMPORT_BYTES`].
    #[must_use]
    pub fn too_large() -> Self {
        let most = MAX_IMPORT_BYTES / 1024;
        Self::config(format!("config: the config to import is larger than {most} KB"))
    }

    pub(super) fn config(text: impl Into<String>) -> Self {
        Self {
            text: text.into(),
            category: ErrorCategory::Config,
        }
    }
}

impl CategorizedError for TransferError {
    fn category(&self) -> ErrorCategory {
        self.category
    }
}

/// A config for another machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ConfigExport {
    /// The file.
    pub text: String,
    /// Whether a secret was cut out, which has to be written in again before the import.
    pub is_masked: bool,
}

/// What an import would do. [`Workshop::import_config`] carries it out.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportPlan {
    text: String,
    /// The config file when this was planned.
    current: Option<Vec<u8>>,
    /// The config file.
    pub path: PathBuf,
    /// Where the one that is replaced is kept.
    pub backup: PathBuf,
    /// The config is the one that is there already.
    pub is_unchanged: bool,
    /// What does not fit to this machine, and which stored tokens would go to another server.
    pub warnings: Vec<String>,
    /// The settings that run code, name a server or choose what runs here, as `key = value`.
    pub review: Vec<String>,
    /// The accounts that have no token here, or one that cannot be read.
    pub without_token: Vec<Account>,
}

impl ImportPlan {
    /// Whether there is a config file already.
    #[must_use]
    pub const fn replaces(&self) -> bool {
        self.current.is_some()
    }
}

impl Workshop {
    /// The config file for another machine. It has to load.
    ///
    /// # Errors
    /// When there is none or it does not load.
    pub async fn export_config(&self) -> Result<ConfigExport, TransferError> {
        self.transfer(Self::export).await
    }

    /// Checks `incoming`, the bytes of a config from another machine, and says what its import would do. Changes nothing.
    ///
    /// # Errors
    /// When it is too large, does not load here or has gaps in the place of secrets, or when the config file that is there
    /// could not be kept.
    pub async fn plan_import(&self, incoming: Vec<u8>) -> Result<ImportPlan, TransferError> {
        self.transfer(move |workshop| workshop.plan(incoming)).await
    }

    /// Writes the config of `plan`, and first keeps the one it replaces. A daemon that runs does not hear of it.
    ///
    /// # Errors
    /// When the config file is not the one the plan was made for, or the disk refuses. The config file is as before then.
    pub async fn import_config(&self, plan: ImportPlan) -> Result<(), TransferError> {
        self.transfer(move |workshop| workshop.import(&plan)).await
    }

    /// Does `work` away from the async threads.
    pub(super) async fn transfer<T: Send + 'static>(
        &self,
        work: impl FnOnce(&Self) -> Result<T, TransferError> + Send + 'static,
    ) -> Result<T, TransferError> {
        let workshop = self.clone();
        let done = spawn_blocking(move || work(&workshop)).await;
        done.unwrap_or_else(|error| Err(self.untransferred(&error.into())))
    }

    /// `error` without what it quotes of a secret.
    pub(super) fn untransferred(&self, error: &SetupError) -> TransferError {
        TransferError {
            text: self.without_secrets(&error.to_string(), None),
            category: error.category(),
        }
    }

    fn export(&self) -> Result<ConfigExport, TransferError> {
        let text = self.config_bytes().and_then(|bytes| self.config_text(bytes));
        let text = text.map_err(|error| self.untransferred(&error))?;
        let config = self.incoming(&text)?;
        let shown = self.view(&text, Some(&config));
        let is_masked = shown.text() != text;
        let from = format!(
            "from {} at {}.",
            host::name(),
            Timestamp::from(self.clock.wall()).to_iso8601()
        );
        let tokens = format!("tokens are not included; they stay on that {}.", host::OS.noun());
        let gap = format!("{MASK} stands for a secret that was cut out: write the value in before the import.");
        let mut header = vec![
            from.as_str(),
            &tokens,
            "on the other machine run: kinhin config import <this file>",
        ];
        header.extend(is_masked.then_some(gap.as_str()));
        Ok(ConfigExport {
            text: with_export_header(shown.text(), &header),
            is_masked,
        })
    }

    /// `text` as a config of this machine.
    fn incoming(&self, text: &str) -> Result<Config, TransferError> {
        let loaded = self.load(text).map_err(|error| self.untransferred(&error.into()));
        loaded.map(|loaded| loaded.config)
    }

    fn plan(&self, incoming: Vec<u8>) -> Result<ImportPlan, TransferError> {
        if u64::try_from(incoming.len()).is_ok_and(|size| size > MAX_IMPORT_BYTES) {
            return Err(TransferError::too_large());
        }
        let incoming = String::from_utf8(incoming)
            .map_err(|_| TransferError::config("config: the config to import is not valid UTF-8"))?;
        let current = self.current_config()?;
        let before = current.as_deref().and_then(|bytes| std::str::from_utf8(bytes).ok());
        let config_before = before.and_then(|text| self.load(text).ok()).map(|loaded| loaded.config);
        // An export that comes back to where it was made still has the gaps, but nothing to import either.
        let is_own = |text: &&str| self.view(text, config_before.as_ref()).text() == without_export_header(&incoming);
        let text = before.filter(is_own).unwrap_or(without_export_header(&incoming));
        if before != Some(text) {
            refuse_gaps(&incoming)?;
        }
        let config = self.incoming(text)?;
        let mut warnings = Vec::from_iter(self.missing_tart(&config));
        let (mut with_token, mut without_token) = (Vec::new(), Vec::new());
        for account in &config.accounts {
            let state = self.token_state(&TokenOwner::of(account).account());
            if state != TokenState::Missing {
                with_token.push(&account.name);
            }
            if state != TokenState::Stored {
                without_token.push(account.clone());
            }
            if let TokenState::Unreadable(why) = state {
                let place = self.credentials.place();
                warnings.push(format!("could not check {place} for account {}: {why}", account.name));
            }
        }
        warnings.extend(redirected_tokens(
            &config,
            config_before.as_ref(),
            host::OS,
            |account| with_token.contains(&&account.name),
        ));
        let harmless = |lines: Vec<String>| -> Vec<_> {
            let lines = lines.iter();
            lines.map(|line| self.without_secrets(line, Some(&config))).collect()
        };
        Ok(ImportPlan {
            is_unchanged: before == Some(text),
            text: text.to_owned(),
            path: self.paths.config(),
            backup: self.config_backup(),
            warnings: harmless(warnings),
            review: harmless(review(&config, host::OS)),
            without_token,
            current,
        })
    }

    /// The config file, if there is one. One that cannot be read could not be kept, so it is not replaced.
    fn current_config(&self) -> Result<Option<Vec<u8>>, TransferError> {
        let path = self.paths.config();
        // The new file would take the place of the link, and the one it leads to would silently be of no use any more.
        let found = self.os.symlink_metadata(&path);
        if found.is_ok_and(|found| found.kind == FileKind::Symlink) {
            let text = format!("{} is a link, which kinhin does not replace", path.display());
            return Err(TransferError::config(text));
        }
        match self.config_bytes() {
            Ok(bytes) => Ok(Some(bytes)),
            Err(SetupError::NoConfig(_)) => Ok(None),
            Err(error) => Err(self.untransferred(&error)),
        }
    }

    fn missing_tart(&self, config: &Config) -> Option<String> {
        let path = config.guest.tart_path.as_ref()?;
        self.os.metadata(path.as_ref()).is_err().then(|| {
            let noun = host::OS.noun();
            format!("tart_path {path} does not exist on this {noun}; fix or remove it after the import")
        })
    }

    fn import(&self, plan: &ImportPlan) -> Result<(), TransferError> {
        self.replace_config(plan.current.as_deref(), &plan.text, "imported")
    }

    /// Where the config is kept that another one replaces.
    pub(super) fn config_backup(&self) -> PathBuf {
        self.paths.support().join("config.yaml.bak")
    }

    /// Makes `new` the config file, if that still holds `current`, which is kept. `done` says what this was to do.
    pub(super) fn replace_config(&self, current: Option<&[u8]>, new: &str, done: &str) -> Result<(), TransferError> {
        if self.current_config()?.as_deref() != current {
            return Err(TransferError::config(format!(
                "config.yaml was changed by someone else at the same moment, so nothing was {done}. Try again"
            )));
        }
        let os = &*self.os;
        let kept = create_private_directory(os, self.paths.support()).and_then(|()| {
            let keep = |bytes: &[u8]| write_private_file(os, bytes, &self.config_backup());
            current.map_or(Ok(()), keep)
        });
        let written = kept.and_then(|()| write_private_file(os, new.as_bytes(), &self.paths.config()));
        written.map_err(|error| TransferError {
            text: format!("nothing was {done}: {error}"),
            category: error.category(),
        })
    }
}

/// Refuses a config in which a secret was cut out: with the mask as its value it would load, and not work.
fn refuse_gaps(incoming: &str) -> Result<(), TransferError> {
    let header = incoming.lines().count() - without_export_header(incoming).lines().count();
    let lines = incoming.lines().enumerate().skip(header);
    let gaps = lines.filter(|(_, line)| line.contains(MASK));
    let gaps: Vec<_> = gaps.map(|(before, _)| (before + 1).to_string()).collect();
    if gaps.is_empty() {
        return Ok(());
    }
    Err(TransferError::config(format!(
        "config: the config to import has {MASK} where a secret was cut out (line {}). Write the value in first",
        gaps.join(", ")
    )))
}
