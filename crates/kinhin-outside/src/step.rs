//! What a step runs in, and what it takes from this machine. Two traits, so that the front end of a runner knows neither
//! containers nor files, and a test can play both.
//!
//! One instance has at most one environment at a time, under the instance's own id, so the fleet's slots, listings and
//! clean-up cover it.

use std::net::Ipv4Addr;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{ShellResult, StepEnvironmentKind, StepSystem};
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::disk::DiskLook;
use crate::frame::Stream;
use crate::request::Share;

/// One folder of this machine that a step's guest gets, to read and write.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StepMount {
    /// Its name, such as `build`.
    pub name: String,
    /// The real folder on this machine, already checked.
    pub host_path: String,
    /// Where the guest sees it.
    pub guest_path: String,
}

/// A folder of the runner that a guest may have.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SharedFolder {
    /// Its name.
    pub name: String,
    /// The real folder that the guest gets.
    pub path: String,
    /// Which folder it is, whatever its name is later. The next step must not have the same one.
    pub inode: u64,
}

/// A running environment.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct StepGuest {
    /// What the runner gets as the address of the guest. Only this process reads it back: a container has none, so it is
    /// a token from a range that no packet goes to (RFC 5737).
    pub address: Ipv4Addr,
    /// What the guest runs.
    pub system: StepSystem,
}

/// Where the output of a command goes, byte for byte.
#[async_trait]
pub trait StepOutput: Send + Sync {
    /// Returns once the bytes are handed over, so a command cannot outrun its reader, or once nobody reads any more.
    async fn write(&self, stream: Stream, data: &[u8]);
}

/// Decides about a guest as soon as its system is known.
pub type Admit<'a> = dyn Fn(StepSystem) -> Result<(), Error> + Send + Sync + 'a;

/// A fresh, throwaway place for one step, while the forge's runner and its credential stay on this machine. It boots on
/// kinhin's strict network with the image and size that kinhin chose, whatever the runner asked for.
#[async_trait]
pub trait StepEnvironment: Send + Sync {
    /// What it is.
    fn kind(&self) -> StepEnvironmentKind;

    /// Everything that can be done before the folders of the step are handed over, such as waiting for the image.
    async fn prepare(&self, cancel: &CancellationToken) -> Result<(), Error>;

    /// Starts it with `mounts` and returns once a command can run in it. `admit` is asked before anything else runs in
    /// it. What it refuses ends the start.
    async fn start(
        &self,
        mounts: &[StepMount],
        admit: &Admit<'_>,
        cancel: &CancellationToken,
    ) -> Result<StepGuest, Error>;

    /// Feeds `script` to a POSIX shell in it. What it prints goes to `output` as it comes when there is one, and is not
    /// in the result then.
    async fn exec(
        &self,
        script: &str,
        output: Option<&dyn StepOutput>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, Error>;

    /// Ends and deletes it. One that is not there is success. It gets no time to go on writing.
    async fn destroy(&self) -> Result<(), Error>;
}

/// The folders and the disk of this machine that a step uses.
#[async_trait]
pub trait StepHost: Send + Sync {
    /// The real folders behind `shares`. Refuses any that is not the one place it belongs to.
    async fn share(&self, shares: &[Share]) -> Result<Vec<SharedFolder>, Error>;

    /// Which folder is there now under `name`.
    async fn inode(&self, name: &str) -> Option<u64>;

    /// Gives the runner what the guest wrote for it to read, and takes the guest's copies away.
    async fn take_back(&self) -> Result<(), Error>;

    /// Empties what a step left in the folders that its guest could write to.
    async fn discard(&self) -> Result<(), Error>;

    /// Empties what one step could leave for the next outside the shared folders.
    async fn sweep(&self) -> Result<(), Error>;

    /// What the disks have left.
    async fn look(&self) -> Result<DiskLook, Error>;
}
