//! The images of single projects, which have the toolchains that `projects:` asks for: how each is named, and
//! `project-images.json`, which says which there are. `ToolchainImageKey.swift` and `ProjectImageStore.swift`; both engines
//! use the same file.

use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;
use std::sync::Arc;

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_domain::{Iso8601Date, ReleaseSettings, Timestamp, ToolchainsConfig};
use serde::{Deserialize, Serialize};
use sha2::{Digest as _, Sha256};

use crate::records::Records;

/// How many characters of the digest are in a key, after its `p`. They are many enough that nobody finds toolchains whose
/// key is that of another repository.
const KEY_LENGTH: usize = 16;
/// The same in the keys that an earlier kinhin made. Nothing asks for such an image any more.
const OLD_KEY_LENGTH: usize = 8;
/// An image counts as used now for this long before the file is written again. Jobs ask for the same one every few seconds.
const USE_SECONDS: f64 = 600.0;
const DAY_SECONDS: f64 = 86_400.0;

/// The repository that a download cache belongs to, and the image that is made with it.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct CacheOwner {
    /// The server of its forge: two can have a repository of one name, whose owners are different people.
    pub server: String,
    /// `owner/name`, in lower case.
    pub name: String,
}

impl CacheOwner {
    /// The repository `repository` on `server`, which is an address or the name of a forge. The scheme, a login in the
    /// address and a `/` at its end do not make another server.
    #[must_use]
    pub fn new(server: &str, repository: &str) -> Self {
        let address = server.split_once("://").map_or(server, |(_, address)| address);
        let address = address.split(['?', '#']).next().unwrap_or_default();
        let (host, path) = address.split_once('/').unwrap_or((address, ""));
        let host = host.rsplit_once('@').map_or(host, |(_, host)| host);
        let server = format!("{host}/{}", path.trim_matches('/'));
        Self {
            server: server.trim().trim_end_matches('/').to_lowercase(),
            name: repository.trim().to_lowercase(),
        }
    }
}

/// An image for the projects that need the same toolchains: what it is made from, and what is installed in it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ProjectBake {
    /// The image that it is a clone of.
    pub base: String,
    /// What is installed in it.
    pub toolchains: ToolchainsConfig,
    /// The repository whose cache it uses. Only that one then gets the image.
    pub cache: Option<CacheOwner>,
}

impl ProjectBake {
    /// What stands for all of it: equal for equal toolchains, whatever their order.
    #[must_use]
    pub fn key(&self) -> String {
        let ToolchainsConfig {
            specs,
            brew,
            stacks,
            releases,
        } = &self.toolchains;
        let mut parts = vec![
            format!("base={}", self.base),
            // Swift says so for an image with Linux too, and both engines have to find the same image.
            "platform=macOS".to_owned(),
            format!("cache={}", self.cache.is_some()),
            format!("specs={}", normalized(specs.as_ref())),
            format!("brew={}", normalized(brew.as_ref())),
            format!("stacks={}", normalized(stacks.as_ref())),
        ];
        let text = |value: &Option<String>| value.clone().unwrap_or_default();
        parts.extend(releases.iter().flatten().map(|(id, settings)| {
            let ReleaseSettings {
                checksum,
                repository,
                base_url,
            } = settings;
            format!(
                "release={id},{},{},{}",
                text(checksum),
                text(repository),
                text(base_url)
            )
        }));
        if let Some(CacheOwner { server, name }) = &self.cache {
            parts.extend([format!("server={server}"), format!("repository={name}")]);
        }
        let digest = Sha256::digest(parts.join("\n"));
        let digits: Vec<String> = digest.iter().map(|byte| format!("{byte:02x}")).collect();
        format!("p{}", digits.concat().chars().take(KEY_LENGTH).collect::<String>())
    }

    /// The name of the image.
    #[must_use]
    pub fn name(&self) -> String {
        format!("{}-{}", self.base, self.key())
    }

    /// What is in it, for people: `go@1.22.5, node@20`.
    #[must_use]
    pub fn summary(&self) -> String {
        let ToolchainsConfig {
            specs, brew, stacks, ..
        } = &self.toolchains;
        let stacks = stacks.iter().flatten().map(|stack| format!("stack:{stack}"));
        let entries = specs.iter().chain(brew).flatten().cloned().chain(stacks);
        entries.collect::<Vec<_>>().join(", ")
    }
}

/// The image that `name`, the name of an image for projects, is a clone of. `None` for every other name.
#[must_use]
pub fn project_image_base(name: &str) -> Option<&str> {
    let (base, key) = name.rsplit_once("-p")?;
    (!base.is_empty() && is_hex(key, KEY_LENGTH)).then_some(base)
}

/// Whether `text` can be the key of an image for projects, which its part of the toolchain cache is called after.
#[must_use]
pub fn is_project_key(text: &str) -> bool {
    text.strip_prefix('p').is_some_and(|digits| is_hex(digits, KEY_LENGTH))
}

fn is_hex(text: &str, length: usize) -> bool {
    text.len() == length && text.bytes().all(|byte| matches!(byte, b'0'..=b'9' | b'a'..=b'f'))
}

fn normalized(entries: Option<&Vec<String>>) -> String {
    let entries = entries.into_iter().flatten();
    let mut entries: Vec<_> = entries.map(|entry| entry.trim().to_lowercase()).collect();
    entries.sort();
    entries.join(",")
}

/// An image that was made for projects.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProjectImage {
    /// Its name.
    pub name: String,
    /// The part of the name that stands for what is in it.
    pub key: String,
    /// The image that it is a clone of.
    pub base: String,
    /// What is in it, for people.
    pub summary: String,
    /// When it was made.
    pub created_at: Iso8601Date,
    /// When a job last asked for it.
    pub last_used_at: Iso8601Date,
    /// What is in it.
    pub toolchains: StoredToolchains,
    /// Whether it was made with a cache, which its runners get too.
    pub share_cache: bool,
    /// Whose cache that is. Missing in a record from when several repositories shared one.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cache_owner: Option<CacheOwner>,
}

/// Toolchains as the file has them.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StoredToolchains {
    specs: Vec<String>,
    brew: Vec<String>,
    stacks: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    releases: Option<BTreeMap<String, ReleaseSettings>>,
}

impl From<&ToolchainsConfig> for StoredToolchains {
    fn from(toolchains: &ToolchainsConfig) -> Self {
        let list = |entries: &Option<Vec<String>>| entries.clone().unwrap_or_default();
        Self {
            specs: list(&toolchains.specs),
            brew: list(&toolchains.brew),
            stacks: list(&toolchains.stacks),
            releases: toolchains.releases.clone(),
        }
    }
}

impl From<StoredToolchains> for ToolchainsConfig {
    fn from(stored: StoredToolchains) -> Self {
        Self {
            specs: Some(stored.specs),
            brew: Some(stored.brew),
            stacks: Some(stored.stacks),
            releases: stored.releases,
        }
    }
}

/// The part of the toolchain cache that an image was made with, for the VMs that start from it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImageCache {
    /// The key of the image, which is what the cache calls that part.
    pub key: String,
    /// The toolchains whose downloads are in it.
    pub toolchains: ToolchainsConfig,
}

impl ProjectImage {
    fn new(bake: &ProjectBake, created_at: Iso8601Date, last_used_at: Iso8601Date) -> Self {
        Self {
            name: bake.name(),
            key: bake.key(),
            base: bake.base.clone(),
            summary: bake.summary(),
            created_at,
            last_used_at,
            toolchains: StoredToolchains::from(&bake.toolchains),
            share_cache: bake.cache.is_some(),
            cache_owner: bake.cache.clone(),
        }
    }

    /// Whether the name is one that kinhin gives. The file is no reason to remove any other image.
    fn has_own_name(&self) -> bool {
        let is_key = |key: &str| is_hex(key, KEY_LENGTH) || is_hex(key, OLD_KEY_LENGTH);
        let key = self.name.strip_prefix(&self.base);
        key.and_then(|key| key.strip_prefix("-p")).is_some_and(is_key)
    }

    fn is_outdated(&self) -> bool {
        self.has_own_name() && project_image_base(&self.name).is_none()
    }
}

/// How many images for projects are kept, and for how long.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ProjectImageLimits {
    /// `max_project_images`; 0 is no limit.
    pub most: usize,
    /// How many days an image that nobody asks for is kept; 0 is no limit.
    pub max_age_days: u32,
}

/// The records of the images for projects.
#[derive(Clone)]
pub struct ProjectImages {
    records: Records<ProjectImage>,
}

impl ProjectImages {
    pub(crate) fn new(state: &Path, os: Arc<dyn Os>, clock: Arc<dyn Clock>, log: Log) -> Self {
        let file = state.join("project-images.json");
        Self {
            records: Records::new(file, "project image", os, clock, log),
        }
    }

    /// All of them. The image itself may be gone.
    pub async fn all(&self) -> Vec<ProjectImage> {
        self.records.all().await
    }

    /// What the VMs of the image `name` get of the toolchain cache. `None` when it was made without one, or when nobody
    /// knows whose it is.
    pub async fn cache_of(&self, name: &str) -> Option<ImageCache> {
        let mut images = self.all().await.into_iter();
        let has_cache = |image: &ProjectImage| image.name == name && image.share_cache && image.cache_owner.is_some();
        let ProjectImage { key, toolchains, .. } = images.find(has_cache)?;
        let toolchains = toolchains.into();
        Some(ImageCache { key, toolchains })
    }

    /// Remembers that the image of `bake` was made from its base as that was at `begun`.
    pub(crate) async fn made(&self, bake: &ProjectBake, begun: Timestamp) {
        let bake = bake.clone();
        let add = move |records: &mut Vec<ProjectImage>, now| {
            let made = ProjectImage::new(&bake, Iso8601Date::from(begun), now);
            records.retain(|record| record.name != made.name);
            records.push(made);
        };
        self.records.change(add).await;
    }

    /// Notes that jobs ask for the images `names` now.
    pub async fn used(&self, names: BTreeSet<String>, now: Timestamp) {
        let is_used = move |record: &ProjectImage| {
            let age = now.seconds_since(record.last_used_at.timestamp());
            names.contains(&record.name) && age > USE_SECONDS
        };
        if self.all().await.iter().any(&is_used) {
            let touch = move |records: &mut Vec<ProjectImage>, now: Iso8601Date| {
                for record in records.iter_mut().filter(|record| is_used(record)) {
                    record.last_used_at = now;
                }
            };
            self.records.change(touch).await;
        }
    }

    /// Forgets the image `name`, which is gone.
    pub(crate) async fn forget(&self, name: &str) {
        let name = name.to_owned();
        let forget = move |records: &mut Vec<ProjectImage>, _| records.retain(|record| record.name != name);
        self.records.change(forget).await;
    }
}

/// The images of `records` that go: those with an old key, those nobody asked for in a long time, and then those that were
/// not asked for the longest until there are few enough. Never one of `in_use`, nor one with a name that is not kinhin's.
#[must_use]
pub fn plan_project_prune(
    records: &[ProjectImage],
    limits: ProjectImageLimits,
    in_use: &BTreeSet<String>,
    now: Timestamp,
) -> Vec<String> {
    let is_free = |record: &&ProjectImage| record.has_own_name() && !in_use.contains(&record.name);
    let mut free: Vec<_> = records.iter().filter(is_free).collect();
    free.sort_by_key(|record| record.last_used_at);
    let most_seconds = f64::from(limits.max_age_days) * DAY_SECONDS;
    let is_old = |record: &ProjectImage| {
        let age = now.seconds_since(record.last_used_at.timestamp());
        record.is_outdated() || (limits.max_age_days > 0 && age > most_seconds)
    };
    let (mut doomed, rest): (Vec<_>, Vec<_>) = free.into_iter().partition(|record| is_old(record));
    if limits.most > 0 {
        let left = records.len().saturating_sub(doomed.len());
        doomed.extend(rest.into_iter().take(left.saturating_sub(limits.most)));
    }
    doomed.into_iter().map(|record| record.name.clone()).collect()
}

#[cfg(test)]
mod tests;
