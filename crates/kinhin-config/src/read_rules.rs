//! What a sandboxed task may not be given to read: whole home folders, keys and kinhin's own files, whatever name they
//! are reached by.

use kinhin_domain::HostOs;

use crate::facts::{FileId, HostProbe};

/// Where macOS mounts the disk with `/Users`. What is below is the same as without it.
const DATA_VOLUME: &str = "/System/Volumes/Data";

/// What a sandboxed task on one machine is kept from, whatever its `allow_read` says.
#[derive(Clone, Copy)]
pub struct ReadRules<'a> {
    /// The system of the machine.
    pub os: HostOs,
    /// The user's home folder.
    pub home: &'a str,
    /// The folder with kinhin's own files.
    pub support_directory: &'a str,
    /// Its files.
    pub probe: &'a dyn HostProbe,
}

impl ReadRules<'_> {
    /// Keys that stay closed inside a folder that `allow_read` opens.
    #[must_use]
    pub fn keys(&self) -> [String; 2] {
        let home = self.home;
        if self.os == HostOs::MacOs {
            [format!("{home}/.ssh"), format!("{home}/Library/Keychains")]
        } else {
            [format!("{home}/.ssh"), format!("{home}/.gnupg")]
        }
    }

    /// Whether the home folder is `path` or in it.
    #[must_use]
    pub fn holds_home(&self, path: &str) -> bool {
        covers(path, self.home)
    }

    /// Why the absolute `path` may not be read, or `None` when it may.
    #[must_use]
    pub fn refusal(&self, path: &str) -> Option<&'static str> {
        let home = self.home;
        let homes = if self.os == HostOs::MacOs { "/Users" } else { "/home" };
        let keys = self.keys();
        let closed: Vec<&str> = keys
            .iter()
            .map(String::as_str)
            .chain([self.support_directory])
            .collect();
        let protected = [&[homes, home], closed.as_slice()].concat();
        spellings(path, &protected, self.probe).iter().find_map(|candidate| {
            let holds = |inner: &str| covers(candidate, inner);
            if holds(home) || holds(homes) {
                Some("it would open a whole home folder or more; name a folder inside it")
            } else if parts(candidate).len() == 2 && covers(homes, candidate) {
                Some("it is another user's home folder")
            } else if closed.iter().any(|closed| holds(closed) || covers(closed, candidate)) {
                Some("it holds or contains keys or kinhin's own files")
            } else {
                None
            }
        })
    }
}

/// The names `path` may be known by: as written, with its links resolved, and with each of its folders that is the same
/// file as one of `protected`, or one above, called by that name. That finds what only the disk knows to be the same: a
/// link, another case, another spelling of a letter.
fn spellings(path: &str, protected: &[&str], probe: &dyn HostProbe) -> Vec<String> {
    let folders = protected.iter().flat_map(|path| ancestors(path));
    let known: Vec<(FileId, String)> = folders
        .filter_map(|(folder, _)| Some((probe.file_id(&folder)?, folder)))
        .collect();
    let mut found = Vec::new();
    for written in [path.to_owned(), probe.resolve_links(path)] {
        found.push(without_data_volume(&written));
        for (folder, rest) in ancestors(&written) {
            let id = probe.file_id(&folder);
            let same = known.iter().filter(|(known, _)| Some(*known) == id);
            found.extend(same.map(|(_, name)| join(&[parts(name), rest.clone()].concat())));
        }
    }
    found
}

fn parts(path: &str) -> Vec<&str> {
    path.split('/').filter(|part| !part.is_empty()).collect()
}

fn join(parts: &[&str]) -> String {
    format!("/{}", parts.join("/"))
}

/// Every folder above `path`, and `path`, each with what is below it.
fn ancestors(path: &str) -> Vec<(String, Vec<&str>)> {
    let parts = parts(path);
    let splits = (0..=parts.len()).map(|count| parts.split_at(count));
    splits.map(|(above, below)| (join(above), below.to_vec())).collect()
}

/// `path` as it is called without the data volume. `/System/Volumes`, which holds the volume, holds everything too.
fn without_data_volume(path: &str) -> String {
    let path = join(&parts(path));
    if folded(&path) == folded("/System/Volumes") {
        return "/".to_owned();
    }
    if covers(DATA_VOLUME, &path) {
        let below = parts(&path).into_iter().skip(parts(DATA_VOLUME).len());
        return join(&below.collect::<Vec<_>>());
    }
    path
}

/// Whether `inner` is `outer` or below it. Case does not matter, as on a Mac's disk.
fn covers(outer: &str, inner: &str) -> bool {
    let (outer, inner) = (folded(outer), folded(inner));
    let below = inner.strip_prefix(outer.trim_end_matches('/'));
    below.is_some_and(|below| below.is_empty() || below.starts_with('/'))
}

/// `name` without case. Going through upper case makes one letter of `s` and the long `ſ`.
fn folded(name: &str) -> String {
    name.to_uppercase().to_lowercase()
}
