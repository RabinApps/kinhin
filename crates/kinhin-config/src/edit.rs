//! Changing `config.yaml` as a user would: only the lines that say something else now. Comments, order, quotes, line ends
//! and keys that kinhin does not know stay as they are, and an edit that cannot keep them is refused.
//!
//! The Swift editors write some sections again from what they decoded. These change one key at a time, so that a section
//! keeps its comments too.

mod entries;
mod keys;
mod migrate;
mod resize;
mod spot;
mod surgery;
mod tasks;
mod value;

pub use entries::{LINUX_IMAGE, WINDOWS_IMAGE};
pub use migrate::{Migration, migrate};
use std::collections::BTreeMap;

use kinhin_domain::ToolchainsConfig;

use crate::tasks::Task;
use crate::yaml::SyntaxError;

pub use resize::{NewSize, resize};

use entries::{add, set, update};
use surgery::Document;

/// Why an edit is not made.
#[derive(Debug, thiserror::Error)]
#[non_exhaustive]
pub enum EditError {
    /// The text to edit is not YAML.
    #[error("config is not valid YAML — {0}")]
    Syntax(#[from] SyntaxError),
    /// The text to edit has no keys.
    #[error("config is not valid YAML — top level must be a mapping")]
    NotAMapping,
    /// What the edit is about is not there, or is written in a way that only a person can edit.
    #[error("{0}")]
    Unsupported(String),
    /// The new values cannot be right, whatever else the config says.
    #[error("{0}")]
    Validation(String),
}

/// One change to a config.
#[derive(Clone, Debug, PartialEq)]
pub enum Edit {
    /// Changes settings, named by their keys from the top level, such as `vm.cpu`. Setting `container.enabled` or
    /// `docker.enabled` for the first time gives the section the usual values.
    Set(Values),
    /// Adds an entry to a list.
    Add {
        /// The list.
        list: EntryList,
        /// The name of the new entry, which no other has.
        name: String,
        /// Its other keys.
        values: Values,
    },
    /// Changes an entry of a list. Its keys that are not among `values` stay.
    Update {
        /// The list.
        list: EntryList,
        /// The name of the entry.
        name: String,
        /// The name it gets.
        new_name: Option<String>,
        /// The keys that change.
        values: Values,
    },
    /// Removes an entry from a list.
    Remove {
        /// The list.
        list: EntryList,
        /// The name of the entry.
        name: String,
    },
    /// Gives a pool of `container.pools` a copy of `container.toolchains`, unless it has toolchains of its own. A pool
    /// uses either its own or those of the section, so whoever adds to what it inherits has to bring that along.
    OwnToolchains {
        /// The name of the pool.
        pool: String,
    },
    /// Adds a task to `tasks:`, or changes one.
    SaveTask {
        /// The task as the config has it now, or `None` for a new one.
        old: Option<Box<Task>>,
        /// What it is to be.
        new: Box<Task>,
    },
}

/// Keys and what they are set to. A key without a value is removed.
pub type Values = Vec<(String, Option<Setting>)>;

/// A value that a key is set to.
#[derive(Clone, Debug, PartialEq)]
pub enum Setting {
    /// On or off.
    Flag(bool),
    /// A whole number.
    Number(i64),
    /// Text.
    Text(String),
    /// A list of texts.
    List(Vec<String>),
    /// `runtimes.budget`: how much of the machine each runtime gets. A share of 0 is left out.
    Shares(BTreeMap<String, f64>),
    /// All of `toolchains`. Without any, a pool has none, whatever its section has.
    Toolchains(ToolchainsConfig),
}

/// The lists whose entries have names.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EntryList {
    /// `accounts:`.
    Accounts,
    /// `images:`.
    Images,
    /// `container.pools:`.
    ContainerPools,
    /// `runtimes.routes:`. Their name is their pattern.
    Routes,
    /// `alerts.webhooks:`, and the one in `alerts.webhook:`, which is called `default`.
    Webhooks,
}

/// Makes `edits` in `text`, all of them or none. Whether the result loads is for the caller to check.
///
/// # Errors
///
/// When `text` is no config, when an edit names something that is not there, and when one would change something else.
pub fn edit(text: &str, edits: &[Edit]) -> Result<String, EditError> {
    let mut document = Document::read(text)?;
    for edit in edits {
        match edit {
            Edit::Set(values) => set(&mut document, values)?,
            Edit::Add { list, name, values } => add(&mut document, *list, name, values)?,
            Edit::Update {
                list,
                name,
                new_name,
                values,
            } => update(&mut document, *list, name, new_name.as_deref(), values)?,
            Edit::Remove { list, name } => entries::remove(&mut document, *list, name)?,
            Edit::OwnToolchains { pool } => entries::own_toolchains(&mut document, pool)?,
            Edit::SaveTask { old, new } => tasks::save(&mut document, old.as_deref(), new)?,
        }
    }
    Ok(document.into_text())
}
