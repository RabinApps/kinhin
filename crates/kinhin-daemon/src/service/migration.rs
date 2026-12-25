//! `kinhin config migrate`: the config file with the keys of this version. `ConfigCommands.migrate`.

use std::path::PathBuf;

use kinhin_config::migrate;

use super::TransferError;
use crate::Workshop;

/// What a migration would make of the config file. [`Workshop::write_migration`] carries it out.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ConfigMigration {
    /// The file as it was.
    old: Vec<u8>,
    /// The new text, with its secrets. The old one when `changes` is empty.
    pub text: String,
    /// One line for each key that was translated or removed.
    pub changes: Vec<String>,
    /// One line for each thing that somebody has to look at.
    pub warnings: Vec<String>,
    /// The config file.
    pub path: PathBuf,
    /// Where the old one is kept.
    pub backup: PathBuf,
}

impl Workshop {
    /// Translates the old keys in the config file and says what became of them. Changes nothing.
    ///
    /// # Errors
    /// When there is no config file, or its keys cannot be translated.
    pub async fn plan_migration(&self) -> Result<ConfigMigration, TransferError> {
        self.transfer(Self::migration).await
    }

    /// Writes the text of `plan`, and first keeps the old one. A daemon that runs does not hear of it.
    ///
    /// # Errors
    /// When the config file is not the one the plan was made for, or the disk refuses. The config file is as before then.
    pub async fn write_migration(&self, plan: ConfigMigration) -> Result<(), TransferError> {
        self.transfer(move |workshop| workshop.replace_config(Some(&plan.old), &plan.text, "migrated"))
            .await
    }

    fn migration(&self) -> Result<ConfigMigration, TransferError> {
        let read = self.config_bytes();
        let read = read.and_then(|old| self.config_text(old.clone()).map(|text| (old, text)));
        let (old, text) = read.map_err(|error| self.untransferred(&error))?;
        let migration = migrate(&text).map_err(|error| TransferError::config(error.to_string()))?;
        let (changes, mut warnings) = (migration.changes, migration.warnings);
        if !changes.is_empty()
            && let Err(problem) = self.load(&migration.text)
        {
            warnings.push(format!("the migrated config does not validate yet: {problem}"));
        }
        let harmless = |lines: Vec<String>| {
            let lines = lines.iter();
            lines.map(|line| self.without_secrets(line, None)).collect()
        };
        Ok(ConfigMigration {
            old,
            text: migration.text,
            changes: harmless(changes),
            warnings: harmless(warnings),
            path: self.paths.config(),
            backup: self.config_backup(),
        })
    }
}
