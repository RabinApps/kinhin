//! How the two sides reach each other, behind two small traits, so that the server and the client know nothing of sockets
//! and tests can connect them in memory.

#[cfg_attr(unix, path = "transport/unix.rs")]
#[cfg_attr(windows, path = "transport/windows.rs")]
mod platform;
// Only Windows uses it, but the tests of every system cover it.
#[cfg(any(windows, test))]
mod pipe;

use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_core::os::Os;
use tokio::io::{AsyncRead, AsyncWrite};

use crate::Error;

/// A connection. Dropping it closes it.
pub trait Stream: AsyncRead + AsyncWrite + Send + Unpin {}

impl<T: AsyncRead + AsyncWrite + Send + Unpin> Stream for T {}

/// A connection that was just accepted.
pub enum Incoming {
    /// The other side runs as our user.
    Peer(Box<dyn Stream>),
    /// It runs as someone else, or the machine does not say. It is closed already.
    Stranger,
}

/// Where a server gets its connections from.
#[async_trait]
pub trait Listen: Send {
    /// Waits for the next connection. Dropping the future loses none.
    async fn accept(&mut self) -> io::Result<Incoming>;

    /// Takes no more connections and removes what [`bind`] left on the disk.
    ///
    /// # Errors
    ///
    /// When that cannot be removed. The next daemon then replaces it.
    fn close(self: Box<Self>) -> io::Result<()>;
}

/// How a client reaches the daemon.
#[async_trait]
pub trait Connect: Send + Sync {
    /// Opens a connection. The caller limits the time.
    async fn connect(&self) -> Result<Box<dyn Stream>, Error>;
}

/// Listens on the daemon's socket at `path`, which only this user can reach: its directory gets the mode `0700`, the
/// socket `0600`, and the listener tells other users apart. A socket that nobody answers on is replaced.
///
/// On Windows a named pipe takes the place of the socket. Its name follows from `path`, where nothing is then.
///
/// # Errors
///
/// When a process answers on the socket, when something else is at the path or its directory, such as a symbolic link or a
/// file of another user, which is then left alone, or when the machine refuses a step.
pub async fn bind(os: Arc<dyn Os>, path: &Path) -> Result<Box<dyn Listen>, Error> {
    platform::bind(os, path).await
}

/// The daemon's socket, as a client sees it.
#[derive(Clone, Debug)]
pub struct DaemonSocket {
    path: PathBuf,
}

impl DaemonSocket {
    /// The socket at `path`. Nothing connects yet.
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }
}

#[async_trait]
impl Connect for DaemonSocket {
    /// A daemon that is only busy refuses too, so a refusal is tried once more.
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        platform::connect(&self.path).await
    }
}
