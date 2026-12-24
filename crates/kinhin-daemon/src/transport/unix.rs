//! The Unix socket. Ported from `RPCServer.serve`, `RPCServer+Socket.swift` and the connecting half of `RPCClient.send`.

use std::fs::{self, File, OpenOptions};
use std::io;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{FileTypeExt, MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::os::Os;
use kinhin_core::private_file::{PRIVATE_DIRECTORY_MODE, PRIVATE_FILE_MODE, create_private_directory};
use rustix::fs::OFlags;
use tokio::net::{UnixListener, UnixSocket, UnixStream};
use tokio::time::sleep;

use super::{Incoming, Listen, Stream};
use crate::Error;

/// A path has to be shorter than this, which is what macOS has room for. Linux has room for 108.
const PATH_BYTES: usize = 104;
/// How many clients may wait to be accepted.
const BACKLOG: u32 = 8;
/// How long a client waits before it tries to connect again.
const RETRY_DELAY: Duration = Duration::from_millis(100);

pub(super) async fn bind(os: Arc<dyn Os>, path: &Path) -> Result<Box<dyn Listen>, Error> {
    check_length(path)?;
    secure_directory(os.as_ref(), path.parent().unwrap_or(path))?;
    remove_stale_socket(os.as_ref(), path).await?;
    let socket = UnixSocket::new_stream()
        .map_err(Error::SocketCreateFailed)
        .and_then(|socket| {
            socket
                .bind(path)
                .map(|()| socket)
                .map_err(|source| bind_failed(path, source))
        })?;
    // Nobody can connect before `listen`, so the socket is never open to others.
    let listening = os
        .set_mode(path, PRIVATE_FILE_MODE)
        .map_err(|source| permissions_failed(path, source.into()))
        .and_then(|()| socket.listen(BACKLOG).map_err(Error::ListenFailed));
    let listener = match listening {
        Ok(listener) => listener,
        Err(error) => {
            // The next start would remove it as stale anyway.
            os.remove_file(path).ok();
            return Err(error);
        }
    };
    Ok(Box::new(SocketListener {
        listener,
        owner: os.effective_user(),
        identity: identity(path),
        path: path.to_path_buf(),
        os,
    }))
}

struct SocketListener {
    listener: UnixListener,
    /// The only user who may connect.
    owner: u32,
    path: PathBuf,
    /// Which file at `path` is ours.
    identity: Option<(u64, u64)>,
    os: Arc<dyn Os>,
}

#[async_trait]
impl Listen for SocketListener {
    async fn accept(&mut self) -> io::Result<Incoming> {
        let accepted = self.listener.accept().await;
        accepted.map(|(stream, _)| {
            // The mode of the socket keeps others out already; this is the second line.
            if stream.peer_cred().is_ok_and(|peer| peer.uid() == self.owner) {
                Incoming::Peer(Box::new(stream))
            } else {
                Incoming::Stranger
            }
        })
    }

    fn close(self: Box<Self>) -> io::Result<()> {
        drop(self.listener);
        // Someone may have removed ours and put another there.
        if identity(&self.path) != self.identity {
            return Ok(());
        }
        self.os.remove_file(&self.path)
    }
}

/// The device and number of the file at `path`.
fn identity(path: &Path) -> Option<(u64, u64)> {
    fs::symlink_metadata(path)
        .ok()
        .map(|metadata| (metadata.dev(), metadata.ino()))
}

fn check_length(path: &Path) -> Result<(), Error> {
    if path.as_os_str().as_bytes().len() < PATH_BYTES {
        Ok(())
    } else {
        Err(Error::SocketPathTooLong)
    }
}

/// Makes sure that the socket's directory is a real one of this user, and closes it to everyone else: the socket takes
/// commands from whoever reaches it. The mode is set on the open directory, so it cannot land on something else.
fn secure_directory(os: &dyn Os, directory: &Path) -> Result<(), Error> {
    if os.symlink_metadata(directory).is_err() {
        create_private_directory(os, directory).map_err(|source| permissions_failed(directory, source))?;
    }
    let opened = open_directory(directory).map_err(|source| unsafe_path(directory, Some(source)))?;
    let info = os
        .file_metadata(&opened)
        .map_err(|source| permissions_failed(directory, source.into()))?;
    if info.owner != os.effective_user() {
        return Err(unsafe_path(directory, None));
    }
    os.set_file_mode(&opened, PRIVATE_DIRECTORY_MODE)
        .map_err(|source| permissions_failed(directory, source.into()))
}

/// Fails for a symbolic link and for anything that is not a directory.
fn open_directory(directory: &Path) -> io::Result<File> {
    let flags = OFlags::DIRECTORY | OFlags::NOFOLLOW;
    OpenOptions::new()
        .read(true)
        .custom_flags(flags.bits().cast_signed())
        .open(directory)
}

/// Removes the socket that a daemon left behind. One that a process answers on, one of another user and anything that is
/// not a socket stay.
async fn remove_stale_socket(os: &dyn Os, path: &Path) -> Result<(), Error> {
    let Ok(metadata) = fs::symlink_metadata(path) else {
        return Ok(());
    };
    if !metadata.file_type().is_socket() || metadata.uid() != os.effective_user() {
        return Err(unsafe_path(path, None));
    }
    match UnixStream::connect(path).await.map_err(|error| (error.kind(), error)) {
        // A full queue of waiting clients is that of a busy daemon.
        Ok(_) | Err((io::ErrorKind::WouldBlock, _)) => Err(Error::AlreadyServing(path.to_path_buf())),
        Err((io::ErrorKind::ConnectionRefused, _)) => os.remove_file(path).map_err(|source| bind_failed(path, source)),
        Err((_, source)) => Err(bind_failed(path, source)),
    }
}

pub(super) async fn connect(path: &Path) -> Result<Box<dyn Stream>, Error> {
    let failed = |source| Error::ConnectionFailed {
        path: path.to_path_buf(),
        source,
    };
    if !path.exists() {
        return Err(failed(None));
    }
    check_length(path)?;
    let mut refused = false;
    loop {
        let source = match UnixStream::connect(path).await {
            Ok(stream) => return Ok(Box::new(stream)),
            Err(source) => source,
        };
        // Linux: the queue of a busy daemon is full. The caller's time limit ends the wait.
        let is_busy = source.kind() == io::ErrorKind::WouldBlock;
        // Either there is no daemon or, on macOS, its queue is full: worth one more try.
        let is_refused = source.kind() == io::ErrorKind::ConnectionRefused;
        if !is_busy && (refused || !is_refused) {
            return Err(failed(Some(source)));
        }
        refused = is_refused;
        sleep(RETRY_DELAY).await;
    }
}

fn bind_failed(path: &Path, source: io::Error) -> Error {
    Error::BindFailed {
        path: path.to_path_buf(),
        source,
    }
}

fn permissions_failed(path: &Path, source: kinhin_core::Error) -> Error {
    Error::PermissionsFailed {
        path: path.to_path_buf(),
        source,
    }
}

fn unsafe_path(path: &Path, source: Option<io::Error>) -> Error {
    Error::UnsafeSocketPath {
        path: path.to_path_buf(),
        source,
    }
}
