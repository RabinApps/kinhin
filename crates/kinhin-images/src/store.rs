//! `baked-images.json`: what each image was made from. Ported from `BakedImageStore.swift`; both engines and the command
//! write it, so it is read again before every use.

use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::UNIX_EPOCH;

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::{Load, MAX_BYTES, load};
use kinhin_domain::{Iso8601Date, Timestamp};
use serde::{Deserialize, Serialize};
use tokio::task::spawn_blocking;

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
    parts: Arc<Parts>,
}

struct Parts {
    os: Arc<dyn Os>,
    clock: Arc<dyn Clock>,
    log: Log,
    file: PathBuf,
    /// Held from reading to writing, so that two bakes in this process do not lose each other's record.
    turn: Mutex<()>,
}

impl BakedImages {
    /// The records in the directory `state`.
    #[must_use]
    pub fn new(state: &Path, os: Arc<dyn Os>, clock: Arc<dyn Clock>, log: Log) -> Self {
        let file = state.join("baked-images.json");
        let turn = Mutex::default();
        Self {
            parts: Arc::new(Parts {
                os,
                clock,
                log,
                file,
                turn,
            }),
        }
    }

    /// All of them. A file that cannot be read is moved aside, and counts as empty.
    pub async fn all(&self) -> Vec<BakedImage> {
        self.blocking(Parts::read).await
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

    /// Forgets `image`, which is gone.
    pub(crate) async fn forget(&self, image: &str) {
        let image = image.to_owned();
        self.blocking(move |parts| {
            let _turn = parts.turn.lock().unwrap_or_else(PoisonError::into_inner);
            let mut records = parts.read();
            records.retain(|record| record.image != image);
            parts.write(&records);
        })
        .await;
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
        self.blocking(move |parts| {
            let _turn = parts.turn.lock().unwrap_or_else(PoisonError::into_inner);
            let mut records = parts.read();
            let place = records.iter().position(|record| record.image == image);
            let before = place.and_then(|place| records.get(place)).cloned().map(|mut before| {
                if before.source != source {
                    before.digests.clear();
                }
                before
            });
            let (digests, toolchains) = change(before);
            let Some(baked_at) = parts.now() else { return };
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
            parts.write(&records);
        })
        .await;
    }

    /// Does `work`, which waits for the disk, where it holds up nothing else.
    async fn blocking<T: Default + Send + 'static>(&self, work: impl FnOnce(&Parts) -> T + Send + 'static) -> T {
        let parts = Arc::clone(&self.parts);
        // It fails only when the process ends.
        spawn_blocking(move || work(&parts)).await.unwrap_or_default()
    }
}

impl Parts {
    fn read(&self) -> Vec<BakedImage> {
        let decode = |bytes: &[u8]| serde_json::from_slice(bytes);
        match load(&*self.os, &self.file, self.clock.wall(), MAX_BYTES, decode) {
            Load::Missing => Vec::new(),
            Load::Loaded(records) => records,
            Load::Corrupt(corrupt) => {
                self.log.error("images", &corrupt.to_string());
                if let Some(warning) = &corrupt.not_moved {
                    self.log.warn("images", &warning.to_string());
                }
                Vec::new()
            }
        }
    }

    /// A record that is lost costs a baseline, not an image, so a failure is only logged.
    fn write(&self, records: &[BakedImage]) {
        // Everything in a record has a JSON form.
        let bytes = serde_json::to_vec(records).unwrap_or_default();
        // The first record can come before anything else has made the directory.
        let folder = self.file.parent().unwrap_or(&self.file);
        let written = create_private_directory(&*self.os, folder)
            .and_then(|()| write_private_file(&*self.os, &bytes, &self.file));
        if let Err(error) = written {
            let text = format!("persisting {} baked image record(s) failed: {error}", records.len());
            self.log.warn("images", &text);
        }
    }

    /// The time, unless the clock is set to a year that no record can hold.
    fn now(&self) -> Option<Iso8601Date> {
        let since_1970 = self.clock.wall().duration_since(UNIX_EPOCH).unwrap_or_default();
        let now = Timestamp::from_unix_seconds(since_1970.as_secs_f64()).ok();
        now.map(Iso8601Date::from)
    }
}

/// `newest` before the `known` ones, each once, and only the last few.
fn history(newest: Option<String>, known: Option<Vec<String>>) -> Vec<String> {
    let known = known.into_iter().flatten();
    let known: Vec<String> = known.filter(|digest| Some(digest) != newest.as_ref()).collect();
    newest.into_iter().chain(known).take(HISTORY).collect()
}
