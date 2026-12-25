//! `baked-images.json`: what each image was made from. Ported from `BakedImageStore.swift`; both engines and the command
//! write it, so it is read again before every use.

use std::collections::BTreeMap;
use std::path::Path;
use std::sync::Arc;

use kinhin_config::split_spec;
use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_domain::{Iso8601Date, ToolchainsConfig};
use serde::{Deserialize, Serialize};

use crate::docker::entries;
use crate::project::ProjectImages;
use crate::records::Records;

/// How many versions of a base are remembered.
const HISTORY: usize = 3;

/// What one image was made from.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BakedImage {
    /// Its key: `docker:NAME` for an image of Docker, `container:NAME` for one of Apple's `container`, and only the
    /// name for one of Tart.
    pub image: String,
    /// The name of its base, without a digest.
    pub source: String,
    /// The versions of the base it was made from, the newest first. Empty when nobody knows.
    pub digests: Vec<String>,
    /// When that was.
    pub baked_at: Iso8601Date,
    /// The toolchains in it, as the config names them.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<Vec<String>>,
}

/// The records.
#[derive(Clone)]
pub struct BakedImages {
    records: Records<BakedImage>,
    projects: ProjectImages,
}

impl BakedImages {
    /// The records in the directory `state`.
    #[must_use]
    pub fn new(state: &Path, os: Arc<dyn Os>, clock: Arc<dyn Clock>, log: Log) -> Self {
        let projects = ProjectImages::new(state, Arc::clone(&os), Arc::clone(&clock), log.clone());
        let file = state.join("baked-images.json");
        Self {
            records: Records::new(file, "baked image", os, clock, log),
            projects,
        }
    }

    /// The records of the images for single projects, which are in a file of their own.
    #[must_use]
    pub const fn projects(&self) -> &ProjectImages {
        &self.projects
    }

    /// All of them. A file that cannot be read is moved aside, and counts as empty.
    pub async fn all(&self) -> Vec<BakedImage> {
        self.records.all().await
    }

    /// The record of the image with this key.
    pub async fn of(&self, image: &str) -> Option<BakedImage> {
        self.all().await.into_iter().find(|record| record.image == image)
    }

    /// Remembers that `image` was made from the version `digest` of `source`, with these toolchains. Without a digest
    /// nothing is known about the version: a check then starts with the one it finds.
    pub(crate) async fn baked(
        &self,
        image: &str,
        source: &str,
        digest: Option<String>,
        toolchains: Option<Vec<String>>,
    ) {
        self.change(image, source, move |before| {
            let known = before.map(|before| before.digests).filter(|_| digest.is_some());
            (history(digest, known), toolchains)
        })
        .await;
    }

    /// Takes the version `digest` of `source` as the one that `image` was made from. What is in the image stays.
    pub(crate) async fn baseline(&self, image: &str, source: &str, digest: String) {
        self.change(image, source, |before| {
            let (known, toolchains) = before.map(|before| (before.digests, before.toolchains)).unzip();
            (history(Some(digest), known), toolchains.flatten())
        })
        .await;
    }

    /// Those of `toolchains` that the image with the key `image` does not have yet, or in another version.
    pub async fn missing(&self, image: &str, toolchains: &ToolchainsConfig) -> Vec<String> {
        let record = self.of(image).await;
        let baked = record.and_then(|record| record.toolchains).unwrap_or_default();
        // A record can list several versions of one tool. The last one is what the image runs.
        let latest: BTreeMap<&str, &String> = baked.iter().map(|entry| (split_spec(entry).0, entry)).collect();
        let is_missing = |entry: &String| latest.get(split_spec(entry).0) != Some(&entry);
        entries(toolchains).into_iter().filter(is_missing).collect()
    }

    /// Remembers that `image` got the toolchains `added` on top. What it was made from and when stays: that says how old
    /// the rest of it is. `source` is for an image without a record.
    pub(crate) async fn added(&self, image: &str, source: &str, added: Vec<String>) {
        let (image, source) = (image.to_owned(), source.to_owned());
        let add = move |records: &mut Vec<BakedImage>, now| {
            let is_replaced = |entry: &String| added.iter().any(|new| split_spec(new).0 == split_spec(entry).0);
            if let Some(record) = records.iter_mut().find(|record| record.image == image) {
                let mut toolchains = record.toolchains.take().unwrap_or_default();
                toolchains.retain(|entry| !is_replaced(entry));
                toolchains.extend(added);
                record.toolchains = Some(toolchains);
            } else {
                records.push(BakedImage {
                    image,
                    source,
                    digests: Vec::new(),
                    baked_at: now,
                    toolchains: Some(added),
                });
            }
        };
        self.records.change(add).await;
    }

    /// Forgets `image`, which is gone.
    pub(crate) async fn forget(&self, image: &str) {
        let image = image.to_owned();
        let forget = move |records: &mut Vec<BakedImage>, _| records.retain(|record| record.image != image);
        self.records.change(forget).await;
    }

    /// Replaces the record of `image` by the digests and toolchains that `change` makes of the one before. The digests of
    /// another source belong to another image, so they are not handed over.
    async fn change(
        &self,
        image: &str,
        source: &str,
        change: impl FnOnce(Option<BakedImage>) -> (Vec<String>, Option<Vec<String>>) + Send + 'static,
    ) {
        let (image, source) = (image.to_owned(), source.to_owned());
        let replace = move |records: &mut Vec<BakedImage>, baked_at| {
            let place = records.iter().position(|record| record.image == image);
            let before = place.and_then(|place| records.get(place)).cloned().map(|mut before| {
                if before.source != source {
                    before.digests.clear();
                }
                before
            });
            let (digests, toolchains) = change(before);
            let record = BakedImage {
                image,
                source,
                digests,
                baked_at,
                toolchains,
            };
            match place.and_then(|place| records.get_mut(place)) {
                Some(before) => *before = record,
                None => records.push(record),
            }
        };
        self.records.change(replace).await;
    }
}

/// `newest` before the `known` ones, each once, and only the last few.
fn history(newest: Option<String>, known: Option<Vec<String>>) -> Vec<String> {
    let known = known.into_iter().flatten();
    let known: Vec<String> = known.filter(|digest| Some(digest) != newest.as_ref()).collect();
    newest.into_iter().chain(known).take(HISTORY).collect()
}
