//! `RecipeImageError.swift`.

use kinhin_domain::{CategorizedError, ErrorCategory};

use super::content::{MAX_BLOBS, MAX_CHUNKS};

/// The most places that a message lists.
const SHOWN: usize = 20;

/// Why a finished image cannot be uploaded or downloaded.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum RecipeImageError {
    /// An image of this kind is never uploaded, and why.
    #[error("{0}")]
    NotShareable(String),
    /// The runtime has no such image.
    #[error("there is no image {image} on this machine to upload. Build it with: {build}")]
    NotHere {
        /// Its name.
        image: String,
        /// The command that makes it.
        build: String,
    },
    /// Apple allows its software only on Macs, so an image that has some stays here.
    #[error(
        "the image holds Apple software, which Apple's license doesn't let you upload, so nothing was \
         uploaded:\n{}\nSave the recipe without --with-image; another machine can then add its own copy when it builds",
        places(.0)
    )]
    AppleSoftware(Vec<String>),
    /// There seem to be secrets in it.
    #[error("the image seems to hold secrets, so nothing was uploaded:\n{}", places(.0))]
    SecretsFound(Vec<String>),
    /// A layer could not be searched, so nobody knows what is in it.
    #[error("kinhin can't check what is in the image, so it isn't uploaded: {0}")]
    UnreadableLayer(String),
    /// What the runtime wrote is no image that can be used, and why.
    #[error("the image can't be used: {0}")]
    Unusable(String),
    /// It is over a limit of the service.
    #[error("the image is too large: the service takes at most {MAX_BLOBS} parts and {MAX_CHUNKS} chunks of 32 MB")]
    TooLarge,
    /// The list of its parts breaks a rule of the contract.
    #[error("this isn't a finished image kinhin can use: {0}")]
    InvalidContent(String),
    /// Something that was downloaded is not what the list of the parts says.
    #[error(
        "{0} doesn't match its SHA-256, so it was changed or damaged on the way. Nothing was loaded; try again, and tell \
         the workspace's owner if it happens twice"
    )]
    Damaged(&'static str),
    /// The command of the runtime failed.
    #[error("{0}")]
    Tool(String),
    /// Parts keep going missing on the server.
    #[error("the server lost {0} part(s) of the image while it was being saved. Run the command again")]
    PartsMissing(usize),
    /// The runtime took the image and has another one now.
    #[error("the image was read, but {0}")]
    NotLoaded(String),
    /// The disk refused.
    #[error("the image's temporary files can't be used: {0}")]
    Disk(String),
}

impl CategorizedError for RecipeImageError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Tool(_) | Self::PartsMissing(_) | Self::Damaged(_) | Self::NotLoaded(_) | Self::Disk(_) => {
                ErrorCategory::Runtime
            }
            _ => ErrorCategory::Other,
        }
    }
}

pub(super) fn unusable(why: impl Into<String>) -> RecipeImageError {
    RecipeImageError::Unusable(why.into())
}

pub(super) fn invalid(why: impl Into<String>) -> RecipeImageError {
    RecipeImageError::InvalidContent(why.into())
}

fn places(places: &[String]) -> String {
    let mut lines: Vec<_> = places.iter().take(SHOWN).map(|place| format!("  {place}")).collect();
    let more = places.len().saturating_sub(SHOWN);
    lines.extend((more > 0).then(|| format!("  and {more} more")));
    lines.join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_long_list_is_cut() {
        let found: Vec<_> = (0..22).map(|number| format!("/{number}")).collect();
        let text = RecipeImageError::SecretsFound(found).to_string();
        assert!(text.ends_with("\n  /19\n  and 2 more"), "{text}");
    }
}
