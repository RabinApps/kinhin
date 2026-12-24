//! The Unix socket: `RPCHostileFilesystemTests`, `RPCServerSecurityTests`, `RPCClientErrorTests` and
//! `Tests/Contract/lifecycle.test.mjs`. Paths are in `/tmp`, because a socket's path has to be short.

use std::fs;
use std::io::ErrorKind;
use std::os::unix::fs::{FileTypeExt, PermissionsExt, symlink};
use std::os::unix::net::{UnixDatagram, UnixListener as BlockingListener};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::os::{Os, SystemOs};
use kinhin_daemon::{Client, Error, Incoming, Server, Stopped, bind};
use kinhin_schema::rpc::RpcMethod;
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixSocket, UnixStream};
use tokio::task::JoinHandle;
use tokio_util::sync::CancellationToken;

use crate::support::{Engine, quiet_log};

struct Place {
    root: TempDir,
}

impl Place {
    fn new() -> Self {
        let root = tempfile::Builder::new().prefix("kh-").tempdir_in("/tmp").unwrap();
        Self { root }
    }

    fn at(&self, name: &str) -> PathBuf {
        self.root.path().join(name)
    }

    /// Leaves a socket as a killed daemon does.
    fn stale_socket(&self) -> PathBuf {
        let path = self.at("d.sock");
        drop(BlockingListener::bind(&path).unwrap());
        assert!(path.exists());
        path
    }
}

fn mode(path: &Path) -> u32 {
    fs::symlink_metadata(path).unwrap().permissions().mode() & 0o777
}

async fn bind_error(path: &Path) -> Error {
    bind(Arc::new(SystemOs), path).await.err().unwrap()
}

/// A server on `path`.
async fn serve(path: &Path) -> (JoinHandle<Stopped>, CancellationToken) {
    let listener = bind(Arc::new(SystemOs), path).await.unwrap();
    let stop = CancellationToken::new();
    let server = Server::new(Arc::new(Engine::default()), quiet_log(), "1.2.3");
    (tokio::spawn(server.serve(listener, stop.clone())), stop)
}

/// `testServeRestrictsSocketAndDirectoryToTheOwner`, `testClientPingRoundTripsOverARealServerConnection`.
#[tokio::test]
async fn a_client_reaches_a_server_whose_socket_only_the_owner_can_use() {
    let place = Place::new();
    let directory = place.at("support");
    let path = directory.join("d.sock");
    fs::create_dir(&directory).unwrap();
    fs::set_permissions(&directory, PermissionsExt::from_mode(0o755)).unwrap();
    let (serving, stop) = serve(&path).await;
    assert_eq!((mode(&directory), mode(&path)), (0o700, 0o600));
    let client = Client::new(&path);
    assert_eq!(client.ping().await.unwrap().version.unwrap(), "1.2.3");
    assert!(client.command(RpcMethod::Pause, None).await.unwrap().ok);

    stop.cancel();
    assert_eq!(serving.await.unwrap(), Stopped::Finished);
    assert!(!path.exists(), "the end of the server removes its socket");
    assert!(!client.is_alive().await);
}

#[tokio::test]
async fn a_missing_directory_is_made_for_the_owner_only() {
    let place = Place::new();
    let path = place.at("new").join("support").join("d.sock");
    let _listener = bind(Arc::new(SystemOs), &path).await.unwrap();
    assert_eq!(mode(path.parent().unwrap()), 0o700);
}

/// `testAStaleSocketFileIsReplaced`.
#[tokio::test]
async fn a_stale_socket_is_replaced() {
    let place = Place::new();
    let path = place.stale_socket();
    let (_serving, _stop) = serve(&path).await;
    assert!(Client::new(&path).is_alive().await);
}

/// `testASecondServeDoesNotStealALiveDaemonsSocket`.
#[tokio::test]
async fn a_live_daemons_socket_is_never_taken() {
    let place = Place::new();
    let path = place.at("d.sock");
    let (_serving, _stop) = serve(&path).await;
    let error = bind_error(&path).await;
    assert_eq!(
        error.to_string(),
        format!("another daemon is already serving {}", path.display())
    );
    assert!(Client::new(&path).is_alive().await, "the first one still answers");
}

/// A listener that never accepts, with its queue full.
async fn busy(path: &Path) -> (UnixListener, Vec<UnixStream>) {
    let socket = UnixSocket::new_stream().unwrap();
    socket.bind(path).unwrap();
    let listener = socket.listen(1).unwrap();
    let mut queue = Vec::new();
    while let Ok(waiting) = UnixStream::connect(path).await {
        queue.push(waiting);
    }
    (listener, queue)
}

/// `RPCServer.probe` counts a full queue as a daemon. macOS refuses instead, which looks like a stale socket.
#[cfg(target_os = "linux")]
#[tokio::test]
async fn a_daemon_too_busy_to_accept_counts_as_alive() {
    let place = Place::new();
    let path = place.at("d.sock");
    let _busy = busy(&path).await;
    assert!(matches!(bind_error(&path).await, Error::AlreadyServing(_)));
}

/// `testASymlinkPlantedAtTheSocketPathIsRefusedAndItsTargetUntouched`,
/// `testADirectoryPlantedAtTheSocketPathIsNotDeleted` and the contract suite's regular file.
#[tokio::test]
async fn anything_else_at_the_socket_path_is_left_alone() {
    let place = Place::new();
    let (file, directory, link) = (place.at("file"), place.at("directory"), place.at("link"));
    fs::write(&file, "precious").unwrap();
    fs::set_permissions(&file, PermissionsExt::from_mode(0o644)).unwrap();
    fs::create_dir(&directory).unwrap();
    fs::write(directory.join("keep.txt"), "keep").unwrap();
    symlink(&file, &link).unwrap();
    for path in [&file, &directory, &link] {
        let error = bind_error(path).await;
        assert_eq!(
            error.to_string(),
            format!(
                "{} is not a socket directory or socket owned by this user",
                path.display()
            )
        );
    }
    assert_eq!(
        (fs::read_to_string(&file).unwrap(), mode(&file)),
        ("precious".to_owned(), 0o644)
    );
    assert!(directory.join("keep.txt").exists());
    assert_eq!(fs::read_link(&link).unwrap(), file);
}

/// `testASymlinkedSocketDirectoryIsRefusedAndItsTargetKeepsItsMode`.
#[tokio::test]
async fn a_directory_behind_a_symbolic_link_is_refused() {
    let place = Place::new();
    let (real, link) = (place.at("real"), place.at("link"));
    fs::create_dir(&real).unwrap();
    fs::set_permissions(&real, PermissionsExt::from_mode(0o755)).unwrap();
    symlink(&real, &link).unwrap();
    let error = bind_error(&link.join("d.sock")).await;
    assert!(
        matches!(error, Error::UnsafeSocketPath { source: Some(_), .. }),
        "{error}"
    );
    assert_eq!(mode(&real), 0o755);
    assert!(!real.join("d.sock").exists());
}

/// A second user is not at hand, so the machine says that this process runs as one.
#[tokio::test]
async fn another_users_directory_socket_or_connection_is_refused() {
    let place = Place::new();
    let path = place.stale_socket();
    let os = Arc::new(FaultyOs::new());
    os.act_as(4_000_000);
    let error = bind(os.clone(), &path).await.err().unwrap();
    assert!(matches!(&error, Error::UnsafeSocketPath { path, .. } if path == place.root.path()));

    // Now the directory is that user's too, but not the socket in it.
    os.report_owner(4_000_000);
    let error = bind(os.clone(), &path).await.err().unwrap();
    assert!(matches!(&error, Error::UnsafeSocketPath { path: unsafe_path, .. } if *unsafe_path == path));
    assert!(path.exists());

    fs::remove_file(&path).unwrap();
    let mut listener = bind(os, &path).await.unwrap();
    let _connection = UnixStream::connect(&path).await.unwrap();
    assert!(matches!(listener.accept().await.unwrap(), Incoming::Stranger));
}

#[tokio::test]
async fn a_step_the_machine_refuses_stops_the_start() {
    let restrict = "could not restrict";
    let unbound = "could not bind socket at";
    for (call, message) in [
        (Call::FileMetadata, restrict),
        (Call::SetFileMode, restrict),
        (Call::SetMode, restrict),
        (Call::RemoveFile, unbound),
    ] {
        let place = Place::new();
        let path = place.stale_socket();
        let os = FaultyOs::new();
        os.fail(call, 1, ErrorKind::PermissionDenied);
        let error = bind(Arc::new(os), &path).await.err().unwrap();
        assert!(error.to_string().starts_with(message), "{call:?}: {error}");
        assert_eq!(
            path.exists(),
            call != Call::SetMode,
            "{call:?}: a socket of ours that is no use goes"
        );
    }

    let place = Place::new();
    let os = FaultyOs::new();
    os.fail(Call::CreateDir, 1, ErrorKind::PermissionDenied);
    let error = bind(Arc::new(os), &place.at("new").join("d.sock")).await.err().unwrap();
    assert!(error.to_string().starts_with(restrict), "{error}");
}

#[tokio::test]
async fn a_path_that_cannot_be_bound_or_asked_is_an_error() {
    let place = Place::new();
    let directory = place.at("support");
    fs::create_dir(&directory).unwrap();
    let os = FaultyOs::new();
    let gone = directory.clone();
    os.before(Call::SetFileMode, 1, move || fs::remove_dir(gone).unwrap());
    let error = bind(Arc::new(os), &directory.join("d.sock")).await.err().unwrap();
    assert!(matches!(&error, Error::BindFailed { source, .. } if source.kind() == ErrorKind::NotFound));

    // A socket of another type does not say whether someone answers on it.
    let path = place.at("datagram.sock");
    let _other = UnixDatagram::bind(&path).unwrap();
    let error = bind_error(&path).await;
    assert!(matches!(error, Error::BindFailed { .. }), "{error}");
    assert!(fs::symlink_metadata(&path).unwrap().file_type().is_socket());
}

/// `testClientThrowsSocketPathTooLong`.
#[tokio::test]
async fn a_path_of_104_bytes_is_too_long() {
    let place = Place::new();
    let room = 103 - place.root.path().as_os_str().len() - 1;
    let (longest, too_long) = (place.at(&"d".repeat(room)), place.at(&"d".repeat(room + 1)));
    let (_serving, _stop) = serve(&longest).await;
    assert!(Client::new(&longest).is_alive().await);

    assert!(matches!(bind_error(&too_long).await, Error::SocketPathTooLong));
    fs::write(&too_long, "").unwrap();
    let error = Client::new(&too_long).ping().await.unwrap_err();
    assert_eq!(error.to_string(), "socket path too long");
}

#[tokio::test]
async fn closing_removes_only_its_own_socket() {
    let place = Place::new();
    let path = place.at("d.sock");
    let listener = bind(Arc::new(SystemOs), &path).await.unwrap();
    // The number of a removed file can be used again at once, so the old one stays under another name.
    fs::rename(&path, place.at("old")).unwrap();
    fs::write(&path, "someone else's").unwrap();
    listener.close().unwrap();
    assert_eq!(fs::read_to_string(&path).unwrap(), "someone else's");

    let os = Arc::new(FaultyOs::new());
    let path = place.at("e.sock");
    let listener = bind(os.clone(), &path).await.unwrap();
    os.fail(Call::RemoveFile, 1, ErrorKind::PermissionDenied);
    assert_eq!(listener.close().unwrap_err().kind(), ErrorKind::PermissionDenied);
}

/// `testClientThrowsConnectionFailedWhenSocketMissing`, `RPCCommandTests.testCommandThrowsWhenNoDaemonIsListening`.
#[tokio::test(start_paused = true)]
async fn a_client_says_when_there_is_no_daemon() {
    let place = Place::new();
    for (path, refused) in [(place.at("missing"), false), (place.stale_socket(), true)] {
        let client = Client::new(&path);
        assert!(!client.is_alive().await);
        let error = client.command(RpcMethod::Start, None).await.unwrap_err();
        assert_eq!(
            error.to_string(),
            format!(
                "could not connect to daemon at {} — is `kinhin daemon` running?",
                path.display()
            )
        );
        assert!(matches!(&error, Error::ConnectionFailed { source, .. } if source.is_some() == refused));
    }
}

/// `testClientTimesOutWhenDaemonNeverAnswers`.
#[tokio::test(start_paused = true)]
async fn a_client_gives_up_on_a_daemon_that_never_answers() {
    let place = Place::new();
    let path = place.at("d.sock");
    let _listener = UnixListener::bind(&path).unwrap();
    let error = Client::new(&path).ping().await.unwrap_err();
    assert_eq!(error.to_string(), "daemon did not answer in time");
}

/// Section 1 of the protocol: a client must not read one refusal as "no daemon". The clock is paused, so the client's
/// waits take no time.
#[tokio::test(start_paused = true)]
async fn a_client_waits_for_a_busy_daemon() {
    let place = Place::new();
    let path = place.at("d.sock");
    let (listener, queue) = busy(&path).await;
    if cfg!(target_os = "linux") {
        let error = Client::new(&path).ping().await.unwrap_err();
        assert!(matches!(error, Error::Timeout(None)), "{error}");
    }
    let client = Client::new(&path);
    let (answer, ()) = tokio::join!(client.send(RpcMethod::Ping, None, Duration::MAX), async {
        // After its first try, before its second.
        tokio::time::sleep(Duration::from_millis(50)).await;
        for _ in &queue {
            listener.accept().await.unwrap();
        }
        let (mut stream, _) = listener.accept().await.unwrap();
        let (mut reading, mut writing) = stream.split();
        let mut request = String::new();
        BufReader::new(&mut reading).read_line(&mut request).await.unwrap();
        writing.write_all(b"{\"id\":1,\"ok\":true}\n").await.unwrap();
    });
    assert!(answer.unwrap().ok);
}

/// Two daemons that start at the same moment both find nobody. The lock lets one through.
#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn of_two_daemons_at_once_one_serves() {
    let place = Place::new();
    let (path, lock) = (place.at("d.sock"), place.at("daemon.lock"));
    let starts: Vec<_> = (0..8)
        .map(|_| {
            let (path, lock) = (path.clone(), lock.clone());
            tokio::spawn(async move {
                let held = kinhin_daemon::DaemonLock::acquire(&SystemOs, &lock)?;
                Ok::<_, Error>((held, serve(&path).await))
            })
        })
        .collect();
    let mut serving = Vec::new();
    for start in starts {
        match start.await.unwrap() {
            Ok(daemon) => serving.push(daemon),
            Err(error) => assert!(matches!(error, Error::AlreadyRunning), "{error}"),
        }
    }
    assert_eq!(serving.len(), 1);
    assert!(Client::new(&path).is_alive().await);
    assert_eq!(SystemOs.metadata(&lock).unwrap().mode, 0o600);
}
