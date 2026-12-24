//! What the named pipe on Windows is made of that needs no Windows, so that the tests of every system cover it.

use std::fmt::Write;
use std::io;
use std::path::Path;
use std::pin::Pin;
use std::task::{Context, Poll, ready};

use sha2::{Digest, Sha256};
use tokio::io::{AsyncRead, AsyncWrite, ReadBuf};

/// How many bytes at once are thrown away of what a client sends after its request.
const DISCARD_BYTES: usize = 256;

/// The name of the pipe that stands for the socket at `path`, an absolute path. `docs/rpc-protocol.md` has the rule, for
/// other clients. All users of the machine see the names of all pipes, so this one does not tell the path, which has the
/// user's name in it.
pub(super) fn pipe_name(path: &Path) -> String {
    let path = path.to_string_lossy().replace('/', r"\").to_ascii_lowercase();
    let mut name = r"\\.\pipe\kinhin-".to_owned();
    for byte in Sha256::digest(path) {
        // Writing to a string does not fail.
        let _ = write!(name, "{byte:02x}");
    }
    name
}

/// Who may use a pipe, in the security descriptor definition language: `user`, a SID, owns it and may do everything, and
/// nobody else may do anything. `P` keeps out what the pipe would inherit.
pub(super) fn only_for(user: &str) -> String {
    format!("O:{user}D:P(A;;GA;;;{user})")
}

/// One end of a pipe. Windows throws away what the other end has not read yet when a pipe closes, unlike a socket. So
/// shutting this down waits until the other end has closed, which is after it read its answer.
///
/// Windows can also wait until everything is read. But that blocks a thread for as long as the other end likes, and the
/// daemon could not end before.
pub(super) struct PipeEnd<S> {
    stream: S,
    /// Runs before the stream is dropped.
    let_go: fn(&S),
}

impl<S> PipeEnd<S> {
    pub(super) fn new(stream: S, let_go: fn(&S)) -> Self {
        Self { stream, let_go }
    }
}

impl<S> Drop for PipeEnd<S> {
    fn drop(&mut self) {
        (self.let_go)(&self.stream);
    }
}

impl<S: AsyncRead + Unpin> AsyncRead for PipeEnd<S> {
    fn poll_read(
        mut self: Pin<&mut Self>,
        context: &mut Context<'_>,
        buffer: &mut ReadBuf<'_>,
    ) -> Poll<io::Result<()>> {
        Pin::new(&mut self.stream).poll_read(context, buffer)
    }
}

impl<S: AsyncRead + AsyncWrite + Unpin> AsyncWrite for PipeEnd<S> {
    fn poll_write(mut self: Pin<&mut Self>, context: &mut Context<'_>, bytes: &[u8]) -> Poll<io::Result<usize>> {
        Pin::new(&mut self.stream).poll_write(context, bytes)
    }

    /// Nothing is held back here. The stream's own way is the one that blocks a thread.
    fn poll_flush(self: Pin<&mut Self>, _: &mut Context<'_>) -> Poll<io::Result<()>> {
        Poll::Ready(Ok(()))
    }

    fn poll_shutdown(mut self: Pin<&mut Self>, context: &mut Context<'_>) -> Poll<io::Result<()>> {
        loop {
            let mut bytes = [0; DISCARD_BYTES];
            let mut buffer = ReadBuf::new(&mut bytes);
            let read = ready!(Pin::new(&mut self.stream).poll_read(context, &mut buffer));
            // A pipe that broke has closed too.
            if read.is_err() || buffer.filled().is_empty() {
                return Poll::Ready(Ok(()));
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::time::Duration;

    use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream, duplex};
    use tokio::time::timeout;

    use super::*;

    /// The app has to come to the same name, so it must not change.
    #[test]
    fn the_name_of_the_pipe_follows_from_the_path() {
        let name = pipe_name(Path::new(r"C:\Users\Ann\AppData\Local\Kinhin\daemon.sock"));
        assert_eq!(
            name,
            r"\\.\pipe\kinhin-50f2b2f2d832164f449dd30f80e7b0b6bcc99e54e7b347a84557e84b11986c35"
        );
        // Windows takes these for the same file.
        assert_eq!(
            pipe_name(Path::new("c:/users/ann/appdata/local/KINHIN/daemon.sock")),
            name
        );
        assert_ne!(
            pipe_name(Path::new(r"C:\Users\Bob\AppData\Local\Kinhin\daemon.sock")),
            name
        );
    }

    #[test]
    fn a_pipe_is_for_one_user_only() {
        assert_eq!(only_for("S-1-5-21-7"), "O:S-1-5-21-7D:P(A;;GA;;;S-1-5-21-7)");
    }

    static LET_GO: AtomicUsize = AtomicUsize::new(0);

    fn count(_: &DuplexStream) {
        LET_GO.fetch_add(1, Ordering::SeqCst);
    }

    #[tokio::test(start_paused = true)]
    async fn an_end_waits_for_the_other_end_to_close() {
        let (ours, mut theirs) = duplex(1024);
        let mut ours = PipeEnd::new(ours, count);
        theirs.write_all(b"ask").await.unwrap();
        let mut asked = [0; 3];
        ours.read_exact(&mut asked).await.unwrap();
        ours.write_all(b"answer").await.unwrap();
        ours.flush().await.unwrap();
        // What it still sends is of no interest.
        theirs.write_all(&[7; DISCARD_BYTES + 1]).await.unwrap();
        assert!(timeout(Duration::from_mins(1), ours.shutdown()).await.is_err());
        let mut answer = [0; 6];
        theirs.read_exact(&mut answer).await.unwrap();
        assert_eq!((&asked, &answer), (b"ask", b"answer"));
        drop(theirs);
        ours.shutdown().await.unwrap();
        assert_eq!(LET_GO.load(Ordering::SeqCst), 0);
        drop(ours);
        assert_eq!(LET_GO.load(Ordering::SeqCst), 1);
    }
}
