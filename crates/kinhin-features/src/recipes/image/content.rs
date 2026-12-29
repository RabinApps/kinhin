//! What a finished image is made of: the blobs of its OCI layout, each cut into chunks that are named by their hash. The
//! service keeps this as one text, like a recipe. `RecipeImageContent.swift`.

use std::collections::BTreeSet;

use kinhin_domain::LinuxPlatform;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use super::RecipeImageError;
use super::error::invalid;
use crate::recipes::document::{is_digest, is_hash, present, sha256};
use crate::recipes::visible;

const SCHEMA: u64 = 1;
/// The size of every chunk but the last one of a blob.
pub(in crate::recipes) const CHUNK: usize = 33_554_432;
pub(super) const MAX_BLOBS: usize = 500;
pub(super) const MAX_CHUNKS: usize = 1000;
/// More than the longest text within these limits.
const MAX_BYTES: usize = 1 << 20;

/// Its fields are in the order of the alphabet, as in Swift, so that the same image always gives the same text.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(in crate::recipes) struct Content {
    pub(super) blobs: Vec<Blob>,
    /// The digest of the manifest, which is one of the blobs.
    pub(super) manifest: String,
    /// `linux/arm64` or `linux/amd64`.
    pub(super) platform: String,
    schema: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Blob {
    pub(super) chunks: Vec<String>,
    /// `sha256:` and the hash of its own bytes.
    pub(super) digest: String,
    /// How the chunks are packed, unless they are its bytes as they are.
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    pub(super) encoding: Option<Encoding>,
    /// How many bytes it has.
    pub(super) size: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub(super) enum Encoding {
    Gzip,
}

impl Content {
    pub(super) fn new(platform: LinuxPlatform, manifest: String, blobs: Vec<Blob>) -> Self {
        Self {
            blobs,
            manifest,
            platform: platform.as_str().to_owned(),
            schema: SCHEMA,
        }
    }

    /// Its text and the hash of that.
    pub(super) fn document(&self) -> Result<(String, String), RecipeImageError> {
        self.check()?;
        // Everything in it has a JSON form.
        let text = serde_json::to_string(self).unwrap_or_default();
        let hash = sha256(text.as_bytes());
        Ok((text, hash))
    }

    /// Reads a text that was downloaded. Its hash is checked before anything looks inside.
    pub(in crate::recipes) fn read(text: &str, expected: &str) -> Result<Self, RecipeImageError> {
        if text.len() > MAX_BYTES {
            return Err(invalid("its document is too large"));
        }
        if sha256(text.as_bytes()) != expected {
            return Err(RecipeImageError::Damaged("the list of the image's parts"));
        }
        let fields: Map<String, Value> =
            serde_json::from_str(text).map_err(|_| invalid("its document isn't a JSON object"))?;
        // First: a document of a newer version may differ in everything else.
        if fields.get("schema") != Some(&Value::from(SCHEMA)) {
            return Err(invalid("it is in a newer format. Update kinhin"));
        }
        let content = serde_json::from_value(Value::Object(fields)).map_err(|error| {
            let why: String = error.to_string().chars().take(200).collect();
            invalid(format!("one of its fields is wrong: {}. Update kinhin", visible(&why)))
        });
        content.and_then(|content: Self| content.check().map(|()| content))
    }

    /// The platform that it names. [`Content::check`] knows that there is one.
    pub(super) fn platform(&self) -> Result<LinuxPlatform, RecipeImageError> {
        LinuxPlatform::from_raw(&self.platform)
            .ok_or_else(|| invalid("its platform must be linux/arm64 or linux/amd64"))
    }

    /// Whether it names `platform`.
    pub(in crate::recipes) fn is_for(&self, platform: &str) -> bool {
        self.platform == platform
    }

    fn check(&self) -> Result<(), RecipeImageError> {
        let chunks: usize = self.blobs.iter().map(|blob| blob.chunks.len()).sum();
        if self.blobs.len() > MAX_BLOBS || chunks > MAX_CHUNKS {
            return Err(RecipeImageError::TooLarge);
        }
        let digests: BTreeSet<_> = self.blobs.iter().map(|blob| &blob.digest).collect();
        let problem = self.blobs.iter().find_map(Blob::problem);
        let problem = problem.or_else(|| (digests.len() < self.blobs.len()).then_some("a part is listed twice"));
        let problem = problem.or_else(|| (!digests.contains(&self.manifest)).then_some("its manifest is missing"));
        problem.map_or_else(|| self.platform().map(drop), |problem| Err(invalid(problem)))
    }
}

impl Blob {
    fn problem(&self) -> Option<&'static str> {
        if !is_digest(&self.digest) {
            Some("a part has a malformed digest")
        } else if self.size == 0 || self.chunks.is_empty() {
            Some("a part is empty")
        } else if !self.chunks.iter().all(|chunk| is_hash(chunk)) {
            Some("a chunk has a malformed name")
        } else if self.encoding.is_none() && self.size.div_ceil(number(CHUNK)) != number(self.chunks.len()) {
            Some("a part's size doesn't fit its chunks")
        } else {
            None
        }
    }
}

/// A size in memory as one of a file.
pub(super) fn number(size: usize) -> u64 {
    u64::try_from(size).unwrap_or(u64::MAX)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The cases of the contract below `key`: a name, a text and its hash.
    fn cases(key: &str) -> Vec<[String; 3]> {
        let text = include_str!("../../../../../Tests/ProContract/fixtures/images.json");
        let cases: Value = serde_json::from_str(text).unwrap();
        let read = |case: &Value| ["name", "content", "sha256"].map(|key| case[key].as_str().unwrap().to_owned());
        cases[key].as_array().unwrap().iter().map(read).collect()
    }

    #[test]
    fn the_documents_of_the_contract_are_read_and_written_back() {
        for [name, text, hash] in cases("valid") {
            let content = Content::read(&text, &hash).unwrap();
            let (text, hash) = content.document().unwrap();
            assert_eq!(Content::read(&text, &hash).unwrap(), content, "{name}");
            let error = Content::read(&format!("{text} "), &hash).unwrap_err();
            assert_eq!(error, RecipeImageError::Damaged("the list of the image's parts"));
        }
    }

    #[test]
    fn the_wrong_documents_of_the_contract_are_refused() {
        let cases = cases("invalid");
        assert!(cases.len() > 10);
        for [name, text, hash] in cases {
            let error = Content::read(&text, &hash).unwrap_err();
            assert_eq!(error, invalid(error.to_string().split_once(": ").unwrap().1), "{name}");
        }
        for text in ["[]", &" ".repeat(MAX_BYTES + 1)] {
            assert!(Content::read(text, &sha256(text.as_bytes())).is_err());
        }
    }

    #[test]
    fn the_limits_hold_for_what_is_written_too() {
        let written = |blobs: usize, chunks: usize| {
            let blob = |number| Blob {
                chunks: vec!["a".repeat(64); chunks],
                digest: format!("sha256:{number:064x}"),
                encoding: Some(Encoding::Gzip),
                size: 1,
            };
            let manifest = format!("sha256:{:064x}", 0);
            let content = Content::new(LinuxPlatform::Amd64, manifest, (0..blobs).map(blob).collect());
            content.document().map(|(text, _)| text.len())
        };
        let odd = Blob {
            chunks: vec!["a".repeat(64); 2],
            digest: format!("sha256:{:064x}", 0),
            encoding: None,
            size: 1,
        };
        assert_eq!(odd.problem(), Some("a part's size doesn't fit its chunks"));
        assert!(written(500, 2).unwrap() < MAX_BYTES);
        assert_eq!(written(501, 1), Err(RecipeImageError::TooLarge));
        assert_eq!(written(1, 1001), Err(RecipeImageError::TooLarge));
    }
}
