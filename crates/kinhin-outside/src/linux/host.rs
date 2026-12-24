//! What a step uses of this machine: the runner's folders and the instance's disk.

use std::io;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandRunner};
use kinhin_core::os::Os;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::machine::SystemFiles;
use super::shares::Shares;
use super::volume::Mounts;
use crate::Error;
use crate::bubblewrap::{Sandbox, Tools};
use crate::disk::DiskLook;
use crate::layout::Layout;
use crate::request::{SHARE_NAMES, Share};
use crate::step::{SharedFolder, StepHost};

const SWEEP_TIME: Duration = Duration::from_mins(1);

/// The sandbox of one runner, made again for each command in it.
#[derive(Clone, Debug)]
pub struct Place {
    /// The files of the instance.
    pub layout: Layout,
    /// The runner package, with every link followed.
    pub program: String,
    /// The folder of the runner below `work`.
    pub runner_folder: String,
    /// The programs.
    pub tools: Tools,
}

impl Place {
    /// The sandbox on this machine as it is now.
    #[must_use]
    pub fn sandbox(&self) -> Sandbox<'_> {
        Sandbox {
            layout: &self.layout,
            program: &self.program,
            runner_folder: &self.runner_folder,
            tools: &self.tools,
            files: &SystemFiles,
        }
    }
}

/// The folders and the disk of one instance.
pub struct Host {
    /// Its sandbox.
    pub place: Arc<Place>,
    /// The folders of the runner.
    pub shares: Shares,
    /// What is mounted.
    pub mounts: Arc<dyn Mounts>,
    /// Asks how much is free.
    pub os: Arc<dyn Os>,
    /// Runs the clean-up.
    pub commands: Arc<dyn CommandRunner>,
}

/// Runs `work` on a thread that may block.
pub(super) async fn blocking<T: Send + 'static>(
    work: impl FnOnce() -> Result<T, Error> + Send + 'static,
) -> Result<T, Error> {
    let done = spawn_blocking(work).await;
    done.map_err(io::Error::from).map_err(Error::from).flatten()
}

#[async_trait]
impl StepHost for Host {
    async fn share(&self, shares: &[Share]) -> Result<Vec<SharedFolder>, Error> {
        let (folders, shares) = (self.shares.clone(), shares.to_vec());
        blocking(move || folders.open(&shares)).await
    }

    async fn inode(&self, name: &str) -> Option<u64> {
        // One look at a folder on this machine.
        self.shares.inode(name)
    }

    async fn take_back(&self) -> Result<(), Error> {
        let folders = self.shares.clone();
        blocking(move || folders.take_back().map_err(Error::from)).await
    }

    async fn discard(&self) -> Result<(), Error> {
        let folders = self.shares.clone();
        blocking(move || folders.discard().map_err(Error::from)).await
    }

    /// Runs in the runner's own sandbox, so that no link in there can lead the removal astray. What the runner keeps
    /// outside its shares belongs to no step.
    async fn sweep(&self) -> Result<(), Error> {
        let keep = SHARE_NAMES.join("|");
        let script = format!(
            "shopt -s dotglob nullglob\nfor entry in \"$1\"/*; do rm -rf \"$entry\"; done\n\
             for entry in \"$2\"/*; do case \"${{entry##*/}}\" in {keep}) ;; *) rm -rf \"$entry\" ;; esac; done\n"
        );
        let layout = &self.place.layout;
        let folders = vec![layout.temporary(), self.shares.runner_work().to_owned()];
        let command = Command {
            timeout: SWEEP_TIME,
            directory: Some(PathBuf::from(layout.home())),
            ..Command::new(
                &self.place.tools.bubblewrap,
                self.place.sandbox().script_arguments(&script, folders)?,
            )
        };
        let done = self.commands.run(&command, &CancellationToken::new()).await;
        if done.is_ok_and(|result| result.succeeded()) {
            Ok(())
        } else {
            Err(Error::unavailable(
                layout.instance().as_str(),
                "cleaning up after a step failed",
            ))
        }
    }

    async fn look(&self) -> Result<DiskLook, Error> {
        let (os, mounts, layout) = (
            Arc::clone(&self.os),
            Arc::clone(&self.mounts),
            self.place.layout.clone(),
        );
        blocking(move || {
            let left = mounts.left(&layout.volume(), layout.root());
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
