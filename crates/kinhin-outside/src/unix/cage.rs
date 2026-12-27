//! What a system brings to a runner outside its guest: the sandbox that holds it in, and the disk that everything it and its
//! steps can write to is on. [`linux`](crate::linux) and [`mac`](crate::mac) have one each.

use std::io;
use std::sync::Arc;

use async_trait::async_trait;

use super::sockets::Listener;
use crate::Error;
use crate::credential::Credential;
use crate::layout::Layout;
use crate::process_table::ProcessIdentity;

/// The runner that a sandbox is for.
#[derive(Clone, Copy)]
pub struct Contents<'a> {
    /// The files of its instance.
    pub layout: &'a Layout,
    /// The runner package with its JDK, with every link followed.
    pub program: &'a str,
    /// Its credential.
    pub credential: &'a Credential,
    /// The port of the network relay.
    pub relay_port: u16,
}

/// The program that makes the sandbox and runs Java in it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Launch {
    /// The program.
    pub program: String,
    /// Its arguments. The runner's secret is not among them.
    pub arguments: Vec<String>,
    /// All of its variables.
    pub environment: Vec<(&'static str, String)>,
    /// Whether it leads a process group, which a signal then reaches as a whole. Otherwise its first child is the sandbox.
    pub leads_group: bool,
}

/// Holds one runner after the other in.
#[async_trait]
pub trait Cage: Send + Sync {
    /// Makes what the sandbox needs besides the files that every system's needs. Blocks.
    ///
    /// # Errors
    /// Something cannot be made.
    fn prepare(&self, layout: &Layout) -> Result<(), Error>;

    /// Where the network relay listens for a new runner, and the port by which the runner reaches it.
    ///
    /// # Errors
    /// It cannot listen.
    fn listen(&self, layout: &Layout) -> io::Result<(Listener, u16)>;

    /// How the runner starts. Blocks for a moment.
    ///
    /// # Errors
    /// The sandbox cannot be described.
    fn launch(&self, contents: Contents<'_>) -> Result<Launch, Error>;

    /// Makes sure that the sandbox of the program that was started as `launcher` can be ended whatever becomes of this
    /// process. Returns its first process where that is not `launcher` itself. The runner writes to `log`.
    ///
    /// # Errors
    /// There is no sandbox, or nobody could end it, and why.
    async fn hold(
        &self,
        layout: &Layout,
        launcher: &ProcessIdentity,
        log: &str,
    ) -> Result<Option<ProcessIdentity>, Error>;
}

/// Finds and ends the sandbox of an instance from any process.
#[async_trait]
pub trait Reaper: Send + Sync {
    /// What it misses on this machine; `None` when nothing.
    async fn missing(&self) -> Option<String>;

    /// Ends every process in the sandbox of the instance, also one that left the helper's session. Fine when there is none.
    ///
    /// # Errors
    /// Something may still run in it.
    async fn end(&self, layout: &Layout) -> Result<(), Error>;
}

/// The disks of the instances.
#[async_trait]
pub trait Disks: Send + Sync {
    /// Makes a new, empty disk that takes at most `limit` bytes of this machine, and mounts it. What an earlier one held is
    /// gone.
    ///
    /// # Errors
    /// The disk cannot be made or mounted.
    async fn create(&self, layout: &Layout, limit: u64) -> Result<(), Error>;

    /// Unmounts the disk and deletes it. Nothing when there is none.
    ///
    /// # Errors
    /// It is still mounted. Its image stays then.
    async fn remove(&self, layout: &Layout) -> Result<(), Error>;

    /// What is left on the disk; `None` when it is not mounted. Blocks.
    ///
    /// # Errors
    /// The disk does not answer.
    fn left(&self, layout: &Layout) -> io::Result<Option<u64>>;
}

/// All that a helper needs of its system.
#[derive(Clone)]
pub struct Keeping {
    /// Holds its runners in.
    pub cage: Arc<dyn Cage>,
    /// Ends what is left of one.
    pub reaper: Arc<dyn Reaper>,
    /// Makes their disks.
    pub disks: Arc<dyn Disks>,
}
