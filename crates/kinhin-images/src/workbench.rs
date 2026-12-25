//! What every bake needs from the rest of the process.

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::clock::Clock;
use kinhin_core::os::Os;
use tokio::task::spawn_blocking;

use crate::script::ProvisionScript;
use crate::{BakedImages, ImageError, RunnerFeeds};

/// What making an image needs besides the tool that does it.
#[derive(Clone)]
pub struct Workbench {
    /// This machine's files.
    pub files: Arc<dyn Os>,
    /// The user's home directory.
    pub home: PathBuf,
    /// Tells the time.
    pub clock: Arc<dyn Clock>,
    /// Where the versions of the runner agents are.
    pub feeds: RunnerFeeds,
    /// Where it is written down what an image was made from.
    pub baked: BakedImages,
}

impl Workbench {
    /// Reads the user's script at `path`, if there is one.
    pub(crate) async fn script(&self, path: Option<String>) -> Result<Option<ProvisionScript>, ImageError> {
        let (files, home) = (Arc::clone(&self.files), self.home.clone());
        let read = spawn_blocking(move || {
            let read = path.map(|path| ProvisionScript::read(&*files, &path, &home));
            read.transpose()
        });
        // It fails only when the process ends.
        read.await.unwrap_or(Ok(None))
    }
}
