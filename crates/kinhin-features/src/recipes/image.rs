//! Finished images: what a recipe made on one machine, for the others to download. Ported from the `RecipeImage…` files.
//!
//! An [`ImageCarrier`] moves one between the runtime of this machine and the service. The runtime writes it to a file, and
//! nothing of it is sent before all of it was searched for what must stay here. The other way round, the runtime reads it
//! only when every part is the one that the service names.
//!
//! All of its futures can be dropped at any time: that stops the work and removes the files.

mod archive;
mod content;
mod download;
mod error;
mod folder;
mod manifest;
mod name;
mod scan;
mod stretch;
mod tool;
mod upload;

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::os::Os;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::{RecipeClient, RecipeError};

pub(super) use content::{CHUNK, Content};
pub use download::{ImageChange, ImagePlan};
pub use error::RecipeImageError;
pub use tool::ImageTool;
pub use upload::PreparedImage;

/// Moves finished images.
#[derive(Clone)]
pub struct ImageCarrier {
    /// Asks the service.
    pub client: RecipeClient,
    /// The runtime that has the image, or gets it.
    pub tool: ImageTool,
    /// Makes the folder for the files.
    pub os: Arc<dyn Os>,
    /// Where that folder goes. The system's own one for temporary files can be in memory, and an image is large.
    pub state: PathBuf,
}

/// How far it is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ImageStep {
    /// The runtime writes the image with this name to a file.
    Exporting(String),
    /// A layer is searched for what must stay here.
    Checking {
        /// Its number, from 1.
        layer: usize,
        /// How many there are.
        of: usize,
    },
    /// So many bytes were sent. What the service has already counts as sent.
    Uploading {
        /// So far.
        done: u64,
        /// In all.
        of: u64,
    },
    /// So many bytes were received.
    Downloading {
        /// So far.
        done: u64,
        /// In all.
        of: u64,
    },
    /// The runtime reads the image with this name.
    Loading(String),
}

/// Hears of every step.
pub type OnImageStep<'a> = dyn FnMut(ImageStep) + Send + 'a;

/// Does `work` where it may block. It is told to stop when the future is dropped.
async fn blocking<T: Send + 'static>(
    work: impl FnOnce(&CancellationToken) -> Result<T, RecipeImageError> + Send + 'static,
) -> Result<T, RecipeError> {
    let stop = CancellationToken::new();
    let _stopped = stop.clone().drop_guard();
    let done = spawn_blocking(move || work(&stop)).await;
    let done = done.unwrap_or_else(|error| Err(RecipeImageError::Disk(error.to_string())));
    done.map_err(RecipeError::from)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn work_that_breaks_down_is_an_error() {
        let error = blocking::<()>(|_| panic!("oh no")).await.unwrap_err();
        assert!(error.to_string().contains("panicked"), "{error}");
    }
}
