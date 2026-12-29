//! What the service answers. Fields that this version does not know are ignored. Times stay the text that the server sent.

use std::fmt;

use serde::{Deserialize, Serialize};

use super::{Recipe, RecipeBase};

/// Whom a token belongs to, and where it can be used.
#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
pub struct RecipeAccount {
    /// Who that is.
    pub caller: RecipeCaller,
    /// Their workspaces.
    pub workspaces: Vec<RecipeWorkspace>,
}

/// A person or a machine.
#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
pub struct RecipeCaller {
    /// `user` or `machine`.
    pub kind: String,
    /// What the service calls them.
    pub id: String,
    /// What people call them.
    pub name: String,
}

/// A workspace. Its `Display` is one line with its id first.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecipeWorkspace {
    /// What the service calls it.
    pub id: String,
    /// What the caller is in it.
    pub role: String,
    /// What people call it.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
}

impl fmt::Display for RecipeWorkspace {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let name = self.name.as_ref().map(|name| format!("{name}, ")).unwrap_or_default();
        write!(f, "{}  {name}{}", self.id, self.role)
    }
}

/// A recipe in the list of a workspace.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RecipeSummary {
    /// Its name.
    pub name: String,
    /// What runs its image. A newer service can know more than this version does.
    pub runtime: String,
    /// The system in its image.
    pub guest: String,
    /// What the image is made from.
    pub base: RecipeBase,
    /// The number of its newest version.
    pub latest_version: u64,
    /// The hash of that version.
    pub sha256: String,
    /// When that was saved.
    pub updated_at: String,
    /// Who saved it.
    pub updated_by: String,
    /// The finished image of that version, when it has one.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub image: Option<FinishedImage>,
}

/// A version of a recipe.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RecipeVersion {
    /// The name of the recipe.
    pub name: String,
    /// Its number, from 1.
    pub version: u64,
    /// The hash of its document.
    pub sha256: String,
    /// When it was saved.
    pub created_at: String,
    /// Who saved it.
    pub created_by: String,
    /// The finished image that was made from it, when it has one.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub image: Option<FinishedImage>,
}

/// The finished image of a version.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FinishedImage {
    /// `linux/arm64` or `linux/amd64`.
    pub platform: String,
    /// How many bytes are stored for it.
    pub size: u64,
    /// The hash of the list of its parts.
    pub sha256: String,
    /// When it was uploaded.
    pub created_at: String,
    /// Who uploaded it.
    pub created_by: String,
}

/// How much of its storage a workspace uses.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StorageUsage {
    /// What its images take, in bytes.
    pub used_bytes: u64,
    /// What it may use.
    pub limit_bytes: u64,
}

/// Something that happened to the recipes of a workspace.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecipeEvent {
    /// When.
    pub at: String,
    /// `saved`, `read` or `deleted`, or the same about a finished image: `image-saved` and so on.
    pub action: String,
    /// The name of the recipe.
    pub recipe: String,
    /// Which version. `None` for `deleted`.
    pub version: Option<u64>,
    /// Who did it.
    pub by: String,
}

/// A recipe that was downloaded, checked against its hash and read.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RecipeDownload {
    /// Which one it is.
    pub version: RecipeVersion,
    /// What it says.
    pub recipe: Recipe,
}
