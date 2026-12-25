//! `projects:`: what single repositories need.

use std::collections::BTreeSet;

use kinhin_domain::{IsolationMode, ToolchainsConfig};

use crate::error::Result;
use crate::value::isolation;
use crate::{toolchains, written};

/// One repository, or every repository of an owner.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Project {
    /// `owner/name` or `owner/*`.
    pub pattern: String,
    /// `repo_file`: the repository's own config file says what its jobs need.
    pub repo_file: bool,
    /// What its jobs need, when no file of its own says so.
    pub toolchains: Option<ToolchainsConfig>,
    /// `share_cache`: its images and runners use the host's toolchain cache.
    pub share_cache: bool,
    /// The isolation of its jobs, or `None` for the fleet's.
    pub isolation: Option<IsolationMode>,
}

impl Project {
    /// The entry of `projects` for `repository` (`owner/name`): the one that names it, or else the first for its owner.
    #[must_use]
    pub fn of<'a>(projects: &'a [Self], repository: &str) -> Option<&'a Self> {
        let matching = || projects.iter().filter(|project| project.matches(repository));
        matching()
            .find(|project| project.is_exact())
            .or_else(|| matching().next())
    }

    /// Whether this is about `repository` (`owner/name`). Case does not matter.
    #[must_use]
    pub fn matches(&self, repository: &str) -> bool {
        let repository = repository.to_lowercase();
        let pattern = self.pattern.to_lowercase();
        match pattern.strip_suffix('*') {
            Some(owner) => repository.starts_with(owner),
            None => repository == pattern,
        }
    }

    fn is_exact(&self) -> bool {
        !self.pattern.ends_with('*')
    }
}

pub(crate) fn read(written: &[written::Project]) -> Result<Vec<Project>> {
    let mut patterns = BTreeSet::new();
    let mut projects = Vec::with_capacity(written.len());
    for entry in written {
        let pattern = entry.pattern.as_deref().unwrap_or_default();
        if pattern.is_empty() {
            invalid!("projects entries need a non-empty pattern");
        }
        if !is_pattern(pattern) {
            invalid!("projects pattern '{pattern}' must be owner/name or owner/*");
        }
        if !patterns.insert(pattern.to_lowercase()) {
            invalid!("duplicate projects pattern '{pattern}'");
        }
        let toolchains = entry.toolchains.as_ref();
        projects.push(Project {
            pattern: pattern.to_owned(),
            repo_file: entry.repo_file.unwrap_or(false),
            toolchains: toolchains.map(|written| toolchains::read(written, true)).transpose()?,
            share_cache: entry.share_cache.unwrap_or(false),
            isolation: isolation(entry.isolation.as_deref(), &format!("projects '{pattern}' isolation"))?,
        });
    }
    Ok(projects)
}

fn is_pattern(pattern: &str) -> bool {
    pattern.split_once('/').is_some_and(|(owner, name)| {
        let is_name = |part: &str| !part.is_empty() && !part.contains(['*', '/', '@']);
        is_name(owner) && (name == "*" || is_name(name))
    })
}
