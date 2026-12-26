//! The errors of this crate.

use kinhin_core::credentials::CredentialError;
use kinhin_domain::{CategorizedError, DateError, ErrorCategory, RuntimeError};

/// Why an image could not be made, followed or removed. The texts are Swift's.
#[derive(Debug, thiserror::Error)]
pub enum ImageError {
    /// A step of making it failed. The image of that name is the one from before.
    #[error("container image provisioning failed: {0}")]
    Provisioning(String),
    /// The same for an image of Tart.
    #[error("image provisioning failed: {0}")]
    VmProvisioning(String),
    /// Nobody could use it: there is no token for any forge.
    #[error("no platform credentials: store at least one platform token first (kinhin auth set --account NAME)")]
    NoCredentials,
    /// The user's script cannot be run.
    #[error("user provision script '{path}': {why}")]
    ProvisionScript {
        /// The script.
        path: String,
        /// Why not.
        why: String,
    },
    /// There is nothing in it.
    #[error("user provision script '{path}': script is empty")]
    EmptyProvisionScript {
        /// The script.
        path: String,
    },
    /// A release feed or a registry did not give a usable answer.
    #[error("runner release feed '{feed}' returned an unusable payload: {why}")]
    MalformedFeed {
        /// What was asked.
        feed: String,
        /// What is wrong with the answer.
        why: String,
    },
    /// The registry shows this image to nobody without an account, or does not have it.
    #[error(
        "'{reference}' is not a public image on {host}, so kinhin cannot follow it (a locally built image has no \
         registry)"
    )]
    NotOnRegistry {
        /// The image.
        reference: String,
        /// The registry.
        host: String,
    },
    /// Toolchains for an image of Windows containers.
    #[error(
        "kinhin installs toolchains in Linux images only, and {0} is for Windows. Install what jobs need with \
         docker.provision_script, a PowerShell script"
    )]
    Windows(String),
    /// There is no image to add something to.
    #[error("{0} is not built yet")]
    NotBuilt(String),
    /// Somebody made the image again while something was added to the one before. The new one stays.
    #[error("{0} was made again in the meantime; run the same command again")]
    Replaced(String),
    /// A third one would never get an address.
    #[error("two VMs are running, the most macOS allows; run the same command again when one is free")]
    NoFreeVm,
    /// Two at once would take each other's files for ones that were left behind.
    #[error("another kinhin is making an image for Apple containers right now; try again when it is done")]
    ContainerWorkHeld,
    /// The files that are needed to make an image for Apple containers cannot be written.
    #[error("the files for making images of Apple containers cannot be used: {0}")]
    ContainerFiles(#[source] kinhin_core::Error),
    /// Some of the images to remove are still there.
    #[error("image deletion failed for {} target(s): {}", .0.len(), .0.join("; "))]
    Deletion(Vec<String>),
    /// The clock of this machine shows a time that nothing can be named after.
    #[error("the clock of this machine is wrong: {0}")]
    Clock(#[from] DateError),
    /// The stored tokens cannot be read, so nobody knows which agents the image needs.
    #[error(transparent)]
    Credentials(#[from] CredentialError),
    /// Docker could not be used, or the caller cancelled the work.
    #[error(transparent)]
    Runtime(#[from] RuntimeError),
}

impl ImageError {
    /// Whether the caller cancelled the work.
    #[must_use]
    pub const fn is_cancelled(&self) -> bool {
        matches!(self, Self::Runtime(RuntimeError::Cancelled))
    }
}

impl CategorizedError for ImageError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Runtime(error) => error.category(),
            Self::Credentials(error) => error.category(),
            _ => ErrorCategory::Runtime,
        }
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::credentials::StoreError;
    use kinhin_core::paths::Platform;

    use super::*;

    #[test]
    fn an_error_from_below_keeps_its_category() {
        let platform = Platform::MacOs;
        let unreadable = CredentialError::from(StoreError::Unavailable { platform });
        let category = unreadable.category();
        assert_eq!(ImageError::from(unreadable).category(), category);
    }
}
