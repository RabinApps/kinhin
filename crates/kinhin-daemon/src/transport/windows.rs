//! The named pipe, which is to Windows what the Unix socket is to the other systems: only the current user can open it.
//! Swift has no counterpart.
//!
//! The names of pipes belong to the whole machine, and any user may take one first. So the daemon only serves on a name
//! that nobody has, and a client only talks to a process of its own user.

use std::fs::OpenOptions;
use std::future::{Ready, ready};
use std::io;
use std::os::windows::fs::OpenOptionsExt;
use std::os::windows::io::OwnedHandle;
use std::path::{Path, absolute};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use interprocess::os::windows::named_pipe::tokio::{DuplexPipeStream, PipeListener};
use interprocess::os::windows::named_pipe::{PipeListenerOptions, PipeMode, pipe_mode};
use interprocess::os::windows::security_descriptor::SecurityDescriptor;
use kinhin_core::os::Os;
use tokio::time::sleep;
use widestring::U16CString;
use winsafe::co::{ERROR, PROCESS, TOKEN, TOKEN_INFORMATION_CLASS};
use winsafe::{ConvertSidToStringSid, HPROCESS, SysResult, TokenInfo};

use super::pipe::{PipeEnd, only_for, pipe_name};
use super::{Incoming, Listen, Stream};
use crate::Error;

type Pipe = DuplexPipeStream<pipe_mode::Bytes>;

/// How many bytes each direction of a pipe holds that nobody has read yet.
const BUFFER_BYTES: u32 = 64 * 1024;
/// How long a client waits before it tries to connect again. Short, because of many that wait only one gets in each time.
const RETRY_DELAY: Duration = Duration::from_millis(10);
/// Reads and writes do not block. The async runtime needs it.
const FILE_FLAG_OVERLAPPED: u32 = 0x4000_0000;
/// The server may see who we are, but not act as us.
const SECURITY_IDENTIFICATION: u32 = 0x0001_0000;

pub(super) fn bind(_os: Arc<dyn Os>, path: &Path) -> Ready<Result<Box<dyn Listen>, Error>> {
    ready(match listen(&name_of(path)) {
        Ok(listener) => Ok(Box::new(PipeServer(listener))),
        Err(source) => Err(not_bound(path, source)),
    })
}

/// Creates the pipe, unless there is one of this name. No other machine can reach it.
fn listen(name: &str) -> io::Result<PipeListener<pipe_mode::Bytes, pipe_mode::Bytes>> {
    user_of(&HPROCESS::GetCurrentProcess())
        .map_err(system_error)
        .and_then(|user| SecurityDescriptor::deserialize(&U16CString::from_str_truncate(only_for(&user))))
        .and_then(|only_us| {
            PipeListenerOptions::new()
                .path(name)
                .mode(PipeMode::Bytes)
                .accept_remote(false)
                .input_buffer_size_hint(BUFFER_BYTES)
                .output_buffer_size_hint(BUFFER_BYTES)
                .security_descriptor(Some(only_us))
                .create_tokio_duplex()
        })
}

/// Why there is no pipe for `path`. Windows says "access denied" when someone has the name.
fn not_bound(path: &Path, source: io::Error) -> Error {
    let is_served = source.kind() == io::ErrorKind::PermissionDenied
        && match open(&name_of(path)) {
            Ok(pipe) => is_ours(pipe.server_process_id()),
            Err(error) => is_busy(&error),
        };
    let path = path.to_path_buf();
    if is_served {
        Error::AlreadyServing(path)
    } else {
        Error::BindFailed { path, source }
    }
}

struct PipeServer(PipeListener<pipe_mode::Bytes, pipe_mode::Bytes>);

#[async_trait]
impl Listen for PipeServer {
    /// Windows has turned other users away already.
    async fn accept(&mut self) -> io::Result<Incoming> {
        self.0.accept().await.map(|pipe| Incoming::Peer(end(pipe)))
    }

    /// A pipe leaves nothing on the disk.
    fn close(self: Box<Self>) -> io::Result<()> {
        Ok(())
    }
}

pub(super) async fn connect(path: &Path) -> Result<Box<dyn Stream>, Error> {
    let name = name_of(path);
    loop {
        match open(&name) {
            Ok(pipe) => {
                let server = pipe.server_process_id();
                return talk_to(server, pipe, path);
            }
            // The daemon is about to take another client. The caller's time limit ends the wait.
            Err(error) if is_busy(&error) => sleep(RETRY_DELAY).await,
            Err(error) => {
                return Err(Error::ConnectionFailed {
                    path: path.to_path_buf(),
                    source: (error.kind() != io::ErrorKind::NotFound).then_some(error),
                });
            }
        }
    }
}

/// The connection to the process `server`, if that is one of ours. Another user could have taken the name of the pipe to
/// get at what we send.
fn talk_to(server: io::Result<u32>, pipe: Pipe, path: &Path) -> Result<Box<dyn Stream>, Error> {
    if is_ours(server) {
        Ok(end(pipe))
    } else {
        Err(Error::UnsafeSocketPath {
            path: path.to_path_buf(),
            source: None,
        })
    }
}

/// Opens the pipe, without waiting for a server that is busy. `interprocess` can do it too, but would let the server act
/// as us.
fn open(name: &str) -> io::Result<Pipe> {
    OpenOptions::new()
        .read(true)
        .write(true)
        .custom_flags(FILE_FLAG_OVERLAPPED)
        .security_qos_flags(SECURITY_IDENTIFICATION)
        .open(name)
        .and_then(|file| Pipe::try_from(OwnedHandle::from(file)).map_err(io::Error::from))
}

/// Whether there is a server, but each of its instances has a client.
fn is_busy(error: &io::Error) -> bool {
    error.raw_os_error() == Some(ERROR::PIPE_BUSY.raw().cast_signed())
}

/// Without `assume_flushed`, a thread would hold the pipe open until the other end has read everything.
fn end(pipe: Pipe) -> Box<dyn Stream> {
    Box::new(PipeEnd::new(pipe, Pipe::assume_flushed))
}

/// Both ends make a path that depends on the current folder absolute, as Windows does with that of a file.
fn name_of(path: &Path) -> String {
    pipe_name(&absolute(path).unwrap_or(path.to_path_buf()))
}

/// Whether the process with this number runs as our user. One that does not let us see it is not ours, such as a daemon
/// with administrator rights when we have none.
fn is_ours(process: io::Result<u32>) -> bool {
    let user = |process: &HPROCESS| user_of(process).ok();
    process
        .ok()
        .and_then(|id| HPROCESS::OpenProcess(PROCESS::QUERY_LIMITED_INFORMATION, false, id).ok())
        .and_then(|process| user(&process))
        .is_some_and(|owner| user(&HPROCESS::GetCurrentProcess()) == Some(owner))
}

/// The SID of the user that `process` runs as.
fn user_of(process: &HPROCESS) -> SysResult<String> {
    process.OpenProcessToken(TOKEN::QUERY).and_then(|token| {
        let info = token.GetTokenInformation(TOKEN_INFORMATION_CLASS::User);
        info.and_then(|info| sid_in(&info))
    })
}

/// The SID in what a token says about its user.
fn sid_in(info: &TokenInfo) -> SysResult<String> {
    let mut user = Err(ERROR::INVALID_SID);
    if let TokenInfo::User(of_token) = info
        && let Some(sid) = of_token.User.Sid()
    {
        user = ConvertSidToStringSid(sid);
    }
    user
}

fn system_error(error: ERROR) -> io::Error {
    io::Error::from_raw_os_error(error.raw().cast_signed())
}

#[cfg(test)]
mod tests {
    use kinhin_core::os::SystemOs;
    use tokio::net::windows::named_pipe::ServerOptions;

    use super::*;

    /// The process with this number is Windows itself.
    const SYSTEM: u32 = 4;

    #[tokio::test]
    async fn a_client_does_not_talk_to_a_server_of_another_user() {
        let folder = tempfile::tempdir().unwrap();
        let path = folder.path().join("daemon.sock");
        let _listener = listen(&name_of(&path)).unwrap();
        let pipe = open(&name_of(&path)).unwrap();
        let error = talk_to(Ok(SYSTEM), pipe, &path).err().unwrap();
        assert!(error.to_string().ends_with("owned by this user"));
    }

    #[test]
    fn only_a_process_that_shows_our_user_is_ours() {
        assert!(is_ours(Ok(std::process::id())));
        assert!(!is_ours(Ok(SYSTEM)));
        assert!(!is_ours(Err(io::ErrorKind::Other.into())));
    }

    #[test]
    fn only_what_a_token_says_about_its_user_has_our_sid() {
        let token = HPROCESS::GetCurrentProcess().OpenProcessToken(TOKEN::QUERY).unwrap();
        let other = token.GetTokenInformation(TOKEN_INFORMATION_CLASS::Elevation).unwrap();
        assert_eq!(sid_in(&other), Err(ERROR::INVALID_SID));
    }

    #[test]
    fn an_error_of_windows_keeps_its_meaning() {
        assert_eq!(
            system_error(ERROR::ACCESS_DENIED).kind(),
            io::ErrorKind::PermissionDenied
        );
    }

    /// Such as one that another user made to be in the way. This one cannot be opened for reading and writing.
    #[tokio::test]
    async fn a_name_that_something_else_has_is_not_served() {
        let folder = tempfile::tempdir().unwrap();
        let path = folder.path().join("daemon.sock");
        let _taken = ServerOptions::new()
            .access_outbound(false)
            .create(name_of(&path))
            .unwrap();
        let error = bind(Arc::new(SystemOs), &path).await.err().unwrap();
        assert!(error.to_string().starts_with("could not bind socket"));
        let error = connect(&path).await.err().unwrap();
        assert!(error.to_string().starts_with("could not connect") && std::error::Error::source(&error).is_some());
    }

    /// Reads who may use the pipe as any program can, with the .NET that comes with Windows.
    #[tokio::test]
    async fn only_our_user_may_use_the_pipe() {
        const SCRIPT: &str = "
            $ErrorActionPreference = 'Stop'
            $sid = [System.Security.Principal.SecurityIdentifier]
            $all = [int][System.IO.Pipes.PipeAccessRights]::FullControl
            $both = [System.IO.Pipes.PipeDirection]::InOut
            $pipe = [System.IO.Pipes.NamedPipeClientStream]::new('.', $env:KINHIN_TEST_PIPE, $both)
            $pipe.Connect(10000)
            $security = $pipe.GetAccessControl()
            'we are ' + [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            'owner ' + $security.GetOwner($sid).Value
            'closed to inheritance ' + $security.AreAccessRulesProtected
            foreach ($rule in $security.GetAccessRules($true, $true, $sid)) {
                $has_all = ([int]$rule.PipeAccessRights -band $all) -eq $all
                [string]$rule.AccessControlType + ' ' + $rule.IdentityReference.Value + ' ' + $has_all
            }";
        let folder = tempfile::tempdir().unwrap();
        let name = name_of(&folder.path().join("daemon.sock"));
        let _listener = listen(&name).unwrap();
        let output = std::process::Command::new("powershell")
            .args(["-NoProfile", "-NonInteractive", "-Command", SCRIPT])
            .env("KINHIN_TEST_PIPE", name.trim_start_matches(r"\\.\pipe\"))
            .output()
            .unwrap();
        let text = String::from_utf8_lossy(&output.stdout).replace('\r', "");
        let user = user_of(&HPROCESS::GetCurrentProcess()).unwrap();
        assert_eq!(
            text,
            format!("we are {user}\nowner {user}\nclosed to inheritance True\nAllow {user} True\n")
        );
    }
}
