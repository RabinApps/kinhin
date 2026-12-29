//! A recipe as the one text that the service keeps, and the hash with which both sides check it.

use std::collections::BTreeMap;

use kinhin_domain::{LinuxPlatform, ReleaseSettings, ToolchainsConfig};
use serde::{Deserialize, Deserializer, Serialize, Serializer};
use serde_json::{Map, Value};
use sha2::{Digest, Sha256};

use super::RecipeError;
use super::recipe::{Recipe, RecipeBase, RecipeGuest, RecipeRuntime};
use super::visible::{is_plain, visible};

/// The one version of the format that this kinhin reads and writes.
const SCHEMA: u64 = 1;
const FIELDS: [&str; 9] = [
    "schema",
    "runtime",
    "guest",
    "base",
    "platform",
    "labels",
    "toolchains",
    "dockerInside",
    "provisionScript",
];
/// How a config writes a checksum. A document has only the digits.
const CHECKSUM_PREFIX: &str = "sha256:";

/// The text of a recipe, which is what the service keeps.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecipeDocument {
    /// JSON. The same recipe always gives the same text.
    pub text: String,
    /// The hash of its bytes.
    pub sha256: String,
}

/// The fields of a document. They are in the order of the alphabet, so that the same recipe always gives the same text,
/// here and in Swift: saving it twice then makes one version.
#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Written {
    base: RecipeBase,
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    docker_inside: Option<bool>,
    guest: RecipeGuest,
    labels: Vec<String>,
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    platform: Option<String>,
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    provision_script: Option<String>,
    runtime: RecipeRuntime,
    schema: u64,
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    toolchains: Option<Tools>,
}

#[derive(Serialize, Deserialize)]
struct Tools {
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    brew: Option<Vec<String>>,
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    releases: Option<BTreeMap<String, Release>>,
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    specs: Option<Vec<String>>,
    #[serde(default, deserialize_with = "present", skip_serializing_if = "Option::is_none")]
    stacks: Option<Vec<String>>,
}

#[derive(Serialize, Deserialize)]
struct Release {
    #[serde(skip_serializing_if = "Option::is_none")]
    base_url: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    checksum: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    repository: Option<String>,
}

/// Reads a field that may be missing, but not `null`.
pub(super) fn present<'de, T: Deserialize<'de>, D: Deserializer<'de>>(from: D) -> Result<Option<T>, D::Error> {
    T::deserialize(from).map(Some)
}

impl RecipeDocument {
    /// The most bytes that one may have.
    pub const MAX_BYTES: usize = 262_144;

    /// The document of `recipe`.
    ///
    /// # Errors
    /// When nobody could read it back, or it is too large.
    pub fn of(recipe: &Recipe) -> Result<Self, RecipeError> {
        check(recipe)?;
        // Everything in it has a JSON form.
        let text = serde_json::to_string(recipe).unwrap_or_default();
        if text.len() > Self::MAX_BYTES {
            return Err(RecipeError::TooLarge(Self::MAX_BYTES));
        }
        let sha256 = sha256(text.as_bytes());
        Ok(Self { text, sha256 })
    }

    /// Reads a document that was downloaded. Its hash is checked before anything looks inside.
    ///
    /// # Errors
    /// When it is another one, or no recipe that this version accepts.
    pub fn read(text: &str, expected: &str) -> Result<Recipe, RecipeError> {
        if text.len() > Self::MAX_BYTES {
            return Err(RecipeError::TooLarge(Self::MAX_BYTES));
        }
        if sha256(text.as_bytes()) != expected {
            return Err(RecipeError::HashMismatch);
        }
        let fields: Map<String, Value> = serde_json::from_str(text).map_err(|_| invalid("it isn't a JSON object"))?;
        // First: a document of a newer version may differ in everything else.
        match fields.get("schema").and_then(Value::as_u64) {
            Some(SCHEMA) => {}
            Some(newer) => {
                return Err(invalid(format!(
                    "it has version {newer} of the recipe format, and this kinhin reads version {SCHEMA}. Update kinhin"
                )));
            }
            None => return Err(invalid("it doesn't say which version of the recipe format it has")),
        }
        if let Some(unknown) = fields.keys().find(|key| !FIELDS.contains(&key.as_str())) {
            // Never dropped in silence: the image made here would differ from the one that the recipe describes.
            let unknown = short(unknown);
            return Err(invalid(format!(
                "it has a field this kinhin doesn't know, '{unknown}'. Update kinhin"
            )));
        }
        let written: Written = serde_json::from_value(Value::Object(fields)).map_err(|error| {
            let why: String = error.to_string().chars().take(200).collect();
            invalid(format!("one of its fields is wrong: {}", visible(&why)))
        })?;
        let recipe = Recipe::try_from(written)?;
        check(&recipe).map(|()| recipe)
    }
}

/// The fields of its document.
impl Serialize for Recipe {
    fn serialize<S: Serializer>(&self, into: S) -> Result<S::Ok, S::Error> {
        Written::from(self).serialize(into)
    }
}

impl From<&Recipe> for Written {
    fn from(recipe: &Recipe) -> Self {
        Self {
            base: recipe.base.clone(),
            docker_inside: recipe.docker_inside,
            guest: recipe.guest,
            labels: recipe.labels.clone(),
            platform: recipe.platform.map(|platform| platform.as_str().to_owned()),
            provision_script: recipe.provision_script.clone(),
            runtime: recipe.runtime,
            schema: SCHEMA,
            toolchains: recipe.toolchains.clone().map(Tools::from),
        }
    }
}

impl TryFrom<Written> for Recipe {
    type Error = RecipeError;

    fn try_from(written: Written) -> Result<Self, RecipeError> {
        // The two exact spellings only. A config also takes short ones.
        let platform = written.platform.as_deref().map(|platform| {
            LinuxPlatform::from_raw(platform).ok_or_else(|| invalid("platform must be linux/arm64 or linux/amd64"))
        });
        Ok(Self {
            runtime: written.runtime,
            guest: written.guest,
            base: written.base,
            platform: platform.transpose()?,
            labels: written.labels,
            toolchains: written.toolchains.map(ToolchainsConfig::from),
            docker_inside: written.docker_inside,
            provision_script: written.provision_script,
        })
    }
}

impl From<ToolchainsConfig> for Tools {
    fn from(config: ToolchainsConfig) -> Self {
        let release = |settings: ReleaseSettings| Release {
            base_url: settings.base_url,
            checksum: settings.checksum.map(|checksum| digits(&checksum)),
            repository: settings.repository,
        };
        let releases = config
            .releases
            .map(|releases| releases.into_iter().map(|(tool, settings)| (tool, release(settings))));
        Self {
            brew: config.brew,
            releases: releases.map(Iterator::collect),
            specs: config.specs,
            stacks: config.stacks,
        }
    }
}

impl From<Tools> for ToolchainsConfig {
    fn from(tools: Tools) -> Self {
        let settings = |release: Release| ReleaseSettings {
            checksum: release
                .checksum
                .map(|checksum| format!("{CHECKSUM_PREFIX}{}", digits(&checksum))),
            repository: release.repository,
            base_url: release.base_url,
        };
        let releases = tools
            .releases
            .map(|releases| releases.into_iter().map(|(tool, release)| (tool, settings(release))));
        Self {
            specs: tools.specs,
            brew: tools.brew,
            stacks: tools.stacks,
            releases: releases.map(Iterator::collect),
        }
    }
}

fn digits(checksum: &str) -> String {
    let lower = checksum.to_lowercase();
    lower.strip_prefix(CHECKSUM_PREFIX).unwrap_or(&lower).to_owned()
}

/// The lowercase hexadecimal SHA-256 of `bytes`.
pub(super) fn sha256(bytes: &[u8]) -> String {
    hexadecimal(&Sha256::digest(bytes))
}

pub(super) fn hexadecimal(digest: &[u8]) -> String {
    digest
        .iter()
        .fold(String::new(), |text, byte| format!("{text}{byte:02x}"))
}

/// Whether `text` is 64 lowercase hexadecimal digits.
pub(super) fn is_hash(text: &str) -> bool {
    text.len() == 64 && text.bytes().all(|byte| matches!(byte, b'0'..=b'9' | b'a'..=b'f'))
}

/// Whether `text` is `sha256:` and such a hash.
pub(super) fn is_digest(text: &str) -> bool {
    text.strip_prefix(CHECKSUM_PREFIX).is_some_and(is_hash)
}

/// What the types alone do not say. Checked for the documents written here too, so that a recipe which could not be read
/// back is never saved.
pub(super) fn check(recipe: &Recipe) -> Result<(), RecipeError> {
    let problem = if !is_image_name(&recipe.base.reference) {
        "base.reference must be an image name such as ghcr.io/owner/image:tag, without a digest"
    } else if recipe.base.digest.as_deref().is_some_and(|digest| !is_digest(digest)) {
        "base.digest must be sha256: and 64 lowercase hex digits"
    } else if recipe.runtime == RecipeRuntime::Tart && recipe.platform.is_some() {
        "platform isn't used with tart"
    } else if recipe.runtime != RecipeRuntime::Tart && recipe.guest != RecipeGuest::Linux {
        "guest must be linux for docker and container"
    } else if recipe.runtime != RecipeRuntime::Container && recipe.docker_inside.is_some() {
        "dockerInside is only for container"
    } else if !recipe.labels.iter().all(|label| is_plain_text(label)) {
        "a label is empty or has control characters"
    } else {
        return recipe.toolchains.as_ref().map_or(Ok(()), check_toolchains);
    };
    Err(invalid(problem))
}

fn check_toolchains(tools: &ToolchainsConfig) -> Result<(), RecipeError> {
    let mut names = [&tools.specs, &tools.brew, &tools.stacks]
        .into_iter()
        .flatten()
        .flatten();
    if !names.all(|name| is_plain_text(name)) {
        return Err(invalid("a toolchain's name is empty or has control characters"));
    }
    for (tool, release) in tools.releases.iter().flatten() {
        let mut texts = [Some(tool), release.repository.as_ref(), release.base_url.as_ref()]
            .into_iter()
            .flatten();
        if !texts.all(|text| is_plain_text(text)) {
            return Err(invalid("toolchains.releases has an empty value or control characters"));
        }
        let checksum = release.checksum.as_deref();
        if checksum.is_some_and(|checksum| !is_digest(&checksum.to_lowercase())) {
            return Err(invalid(format!(
                "the checksum of {} must be 64 hex digits",
                short(tool)
            )));
        }
    }
    Ok(())
}

fn is_image_name(name: &str) -> bool {
    name.len() <= 512
        && name.starts_with(|first: char| first.is_ascii_alphanumeric())
        && name
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"._/:-".contains(&byte))
}

/// Whether `text` fits on one line and shows what it is.
fn is_plain_text(text: &str) -> bool {
    !text.trim().is_empty() && is_plain(text)
}

/// The start of a name from a document, for a message.
fn short(name: &str) -> String {
    visible(&name.chars().take(40).collect::<String>())
}

fn invalid(why: impl Into<String>) -> RecipeError {
    RecipeError::InvalidDocument(why.into())
}
