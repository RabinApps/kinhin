//! What a step uses of this machine: the runner's folders and the instance's disk.

use std::fs;
use std::io;
use std::os::unix::fs::MetadataExt as _;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_core::os::{Os, SystemOs};
use tokio::task::spawn_blocking;

use super::cage::Disks;
use super::shares::Shares;
use crate::Error;
use crate::disk::DiskLook;
use crate::layout::Layout;
use crate::request::Share;
use crate::step::{SharedFolder, StepHost};

/// The folders and the disk of one instance.
pub struct Host {
    /// Its files.
    pub layout: Layout,
    /// The folders of the runner.
    pub shares: Shares,
    /// Its disk.
    pub disks: Arc<dyn Disks>,
    /// Asks how much is free.
    pub os: Arc<dyn Os>,
}

/// Runs `work` on a thread that may block.
pub(crate) async fn blocking<T: Send + 'static>(
    work: impl FnOnce() -> Result<T, Error> + Send + 'static,
) -> Result<T, Error> {
    let done = spawn_blocking(work).await;
    done.map_err(io::Error::from).map_err(Error::from).flatten()
}

/// What is left on the disk that is mounted at `volume`; `None` when nothing is, but the folder is on the disk of `root` or
/// missing.
///
/// # Errors
/// Nobody can tell.
pub fn left_on(volume: &str, root: &str) -> io::Result<Option<u64>> {
    let mounted = match fs::symlink_metadata(volume) {
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(None),
        other => other,
    };
    let is_mounted = mounted.and_then(|info| fs::symlink_metadata(root).map(|root| root.dev() != info.dev()));
    is_mounted.and_then(|is_mounted| {
        let space = is_mounted.then(|| SystemOs.disk_space(volume.as_ref()));
        space.map(|space| space.map(|space| space.available)).transpose()
    })
}

#[async_trait]
impl StepHost for Host {
    async fn share(&self, shares: &[Share]) -> Result<Vec<SharedFolder>, Error> {
        let (folders, shares) = (self.shares.clone(), shares.to_vec());
        blocking(move || folders.open(&shares)).await
    }

    async fn take_back(&self) -> Result<(), Error> {
        let folders = self.shares.clone();
        blocking(move || folders.take_back().map_err(Error::from)).await
    }

    async fn discard(&self) -> Result<(), Error> {
        let folders = self.shares.clone();
        blocking(move || folders.discard().map_err(Error::from)).await
    }

    async fn look(&self) -> Result<DiskLook, Error> {
        let (os, disks, layout) = (Arc::clone(&self.os), Arc::clone(&self.disks), self.layout.clone());
        blocking(move || {
            let left = disks.left(&layout);
            let look = left.and_then(|left| {
                let space = os.disk_space(layout.root().as_ref());
                space.map(|space| DiskLook {
                    free: space.available,
                    left,
                })
            });
            look.map_err(Error::from)
        })
        .await
    }
}
