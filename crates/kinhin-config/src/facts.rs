//! What loading a config needs to know about this machine.

use kinhin_domain::{HostFacts, InstanceNaming};

use crate::telemetry::CaFileError;

/// What a config is checked against besides its own text.
#[derive(Clone, Copy)]
pub struct Facts<'a> {
    /// The machine the config is for, which need not be this one.
    pub host: HostFacts,
    /// Which names belong to runner VMs.
    pub naming: &'a InstanceNaming,
    /// The user's home folder.
    pub home: &'a str,
    /// The folder with kinhin's own files.
    pub support_directory: &'a str,
    /// The IANA name of the time zone the machine is in.
    pub time_zone: &'a str,
    /// What only the machine itself can answer.
    pub probe: &'a dyn HostProbe,
}

/// Questions to the machine that come up while a config is checked.
pub trait HostProbe {
    /// Whether `name` is an IANA time zone.
    fn is_time_zone(&self, name: &str) -> bool;

    /// Reads the certificates in the PEM file at `path`, an absolute path.
    ///
    /// # Errors
    /// [`CaFileError`] when it cannot be read, or holds no certificate or a broken one.
    fn check_ca_file(&self, path: &str) -> Result<(), CaFileError>;

    /// What tells the file at `path` from every other, following links. `None` when there is no such file.
    fn file_id(&self, path: &str) -> Option<FileId>;

    /// `path` with every link in it resolved, as far as it exists.
    fn resolve_links(&self, path: &str) -> String;
}

/// A file, whatever name it is reached by.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct FileId {
    /// The disk it is on.
    pub device: u64,
    /// Its number there.
    pub file: u64,
}

impl Facts<'_> {
    /// `path` with the home folder for a leading `~`.
    pub(crate) fn expand(&self, path: &str) -> String {
        expand_home(path, self.home)
    }
}

/// `path` with `home` for a leading `~`.
#[must_use]
pub fn expand_home(path: &str, home: &str) -> String {
    match path.strip_prefix('~') {
        Some(rest) if rest.is_empty() || rest.starts_with('/') => format!("{home}{rest}"),
        _ => path.to_owned(),
    }
}
