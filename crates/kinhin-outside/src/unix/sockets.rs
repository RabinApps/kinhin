//! The two ways out of the runner's sandbox: Unix sockets in a folder of this user's, each for this user only. On a Mac
//! the way to the internet is a port of this machine.

use std::io;
use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::os::unix::fs::PermissionsExt as _;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use rustix::process::geteuid;
use tokio::net::{TcpListener, TcpStream, UnixListener, UnixStream, lookup_host};
use tokio::sync::Semaphore;
use tokio::time::{sleep, timeout};
use tokio_util::sync::CancellationToken;
use tokio_util::task::TaskTracker;

use crate::relay::{arguments, complain, relay};
use crate::tunnel::{Connection, Network};

/// How long a server on the internet has to answer a connection.
const DIAL_TIME: Duration = Duration::from_secs(10);
/// After a connection could not be accepted, such as with too many open files.
const ACCEPT_PAUSE: Duration = Duration::from_millis(100);

/// What answers the connections to one socket.
#[async_trait]
pub trait Service: Send + Sync + 'static {
    /// Answers `stream` to its end.
    async fn serve(&self, stream: Box<dyn Connection>);

    /// Refuses `stream`, which is one too many.
    async fn turn_away(&self, stream: Box<dyn Connection>);
}

/// Where connections come in.
#[derive(Debug)]
pub enum Listener {
    /// A socket in a private folder. Only processes of the user with this number get an answer.
    Own(UnixListener, u32),
    /// A port of this machine. The kernel does not say who is at the other end.
    Loopback(TcpListener),
}

impl Listener {
    /// A socket at `path`, in a private folder, that only this user may connect to. One that is there already, which nobody
    /// answers any more, is replaced.
    ///
    /// # Errors
    /// It cannot be made.
    pub fn own(path: &str) -> io::Result<Self> {
        // Nothing is there the first time.
        let _ = std::fs::remove_file(path);
        let listener = UnixListener::bind(path)?;
        std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o600))
            .map(|()| Self::Own(listener, geteuid().as_raw()))
    }

    /// A free port that only this machine reaches, picked by the kernel, and its number.
    ///
    /// # Errors
    /// There is none.
    pub fn loopback() -> io::Result<(Self, u16)> {
        let bound = std::net::TcpListener::bind((Ipv4Addr::LOCALHOST, 0));
        let ready = bound.and_then(|listener| listener.set_nonblocking(true).map(|()| listener));
        let listener = ready.and_then(TcpListener::from_std);
        listener.and_then(|listener| {
            let port = listener.local_addr().map(|address| address.port());
            port.map(|port| (Self::Loopback(listener), port))
        })
    }

    /// The next connection; `None` for one of another user's.
    async fn accept(&self) -> io::Result<Option<Box<dyn Connection>>> {
        match self {
            Self::Own(listener, user) => {
                let accepted = listener.accept().await;
                let own = accepted.map(|(stream, _)| Some(stream).filter(|stream| is_of(stream, *user)));
                own.map(|own| own.map(|stream| -> Box<dyn Connection> { Box::new(stream) }))
            }
            Self::Loopback(listener) => {
                let accepted = listener.accept().await;
                accepted.map(|(stream, _)| -> Option<Box<dyn Connection>> { Some(Box::new(stream)) })
            }
        }
    }
}

/// Answers the connections to `listener`, at most `limit` at once, until `stop`. Returns once every answer has ended.
pub async fn serve(listener: Listener, service: Arc<dyn Service>, limit: usize, stop: &CancellationToken) {
    let places = Arc::new(Semaphore::new(limit));
    let answers = TaskTracker::new();
    let accept = async {
        loop {
            match listener.accept().await {
                Ok(Some(stream)) => {
                    let service = Arc::clone(&service);
                    let place = Arc::clone(&places).try_acquire_owned();
                    answers.spawn(async move {
                        match place {
                            Ok(_place) => service.serve(stream).await,
                            Err(_) => service.turn_away(stream).await,
                        }
                    });
                }
                _ => sleep(ACCEPT_PAUSE).await,
            }
        }
    };
    let _: Option<()> = stop.run_until_cancelled(accept).await;
    answers.close();
    answers.wait().await;
}

/// Whether a process of `user` is at the other end.
fn is_of(stream: &UnixStream, user: u32) -> bool {
    stream.peer_cred().is_ok_and(|peer| peer.uid() == user)
}

/// `kinhin __outside-runner-relay <socket> <tool> [arguments]`: hands a call of the runner on to the helper, prints what
/// it says and returns its exit status.
pub async fn relay_command(words: &[String]) -> u8 {
    let mut errors = tokio::io::stderr();
    let (socket, call) = match arguments(words) {
        Ok(found) => found,
        Err(why) => {
            complain(&mut errors, why).await;
            return 1;
        }
    };
    match UnixStream::connect(socket).await {
        Ok(mut stream) => relay(&call, &mut stream, &mut tokio::io::stdout(), &mut errors).await,
        Err(error) => {
            complain(&mut errors, &format!("cannot reach kinhin's helper: {error}")).await;
            1
        }
    }
}

/// The network of this machine.
#[derive(Clone, Copy, Debug)]
pub struct SystemNetwork;

#[async_trait]
impl Network for SystemNetwork {
    async fn resolve(&self, host: &str) -> io::Result<Vec<IpAddr>> {
        let found = timeout(DIAL_TIME, lookup_host((host, 0))).await;
        let found = found.map_err(io::Error::from).flatten();
        found.map(|addresses| addresses.map(|address| address.ip()).collect())
    }

    async fn dial(&self, address: SocketAddr) -> io::Result<Box<dyn Connection>> {
        let stream = timeout(DIAL_TIME, TcpStream::connect(address)).await;
        let stream = stream.map_err(io::Error::from).flatten();
        stream.map(|stream| -> Box<dyn Connection> { Box::new(stream) })
    }
}
