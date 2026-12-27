//! Handing a secret to another process through a FIFO: it never touches a disk, and no argument or variable holds it.

use std::fs;
use std::io;
use std::time::Duration;

use kinhin_domain::Secret;
use tokio::io::AsyncWriteExt as _;
use tokio::net::unix::pipe;
use tokio::time::{sleep, timeout};

const PAUSE: Duration = Duration::from_millis(10);

/// A new FIFO at `path` for this user. One that a killed start left there goes first.
///
/// # Errors
/// It cannot be made.
pub fn make(path: &str) -> io::Result<()> {
    // What cannot be removed is in the way, and the next line says so.
    let _ = fs::remove_file(path);
    make_new(path)
}

#[cfg(target_os = "linux")]
fn make_new(path: &str) -> io::Result<()> {
    use rustix::fs::{CWD, FileType, Mode, mknodat};

    mknodat(CWD, path, FileType::Fifo, Mode::RUSR | Mode::WUSR, 0).map_err(io::Error::from)
}

/// Elsewhere only a program does it without unsafe code.
#[cfg(not(target_os = "linux"))]
fn make_new(path: &str) -> io::Result<()> {
    let made = std::process::Command::new("/usr/bin/mkfifo")
        .args(["-m", "600", path])
        .output();
    made.and_then(|made| {
        let said = String::from_utf8_lossy(&made.stderr).trim().to_owned();
        let failed = || io::Error::other(said);
        made.status.success().then_some(()).ok_or_else(failed)
    })
}

/// Writes `text` into the FIFO at `path` once somebody has it open for reading, closes it, and takes it away.
///
/// # Errors
/// Nobody read it in `patience`.
pub async fn feed(path: &str, text: &Secret<String>, patience: Duration) -> io::Result<()> {
    let write = async {
        loop {
            // Fails while there is no reader.
            if let Ok(mut open) = pipe::OpenOptions::new().open_sender(path) {
                return open.write_all(text.expose().as_bytes()).await;
            }
            sleep(PAUSE).await;
        }
    };
    let written = timeout(patience, write).await;
    // Whoever opened it has it; nobody else gets to.
    let _ = fs::remove_file(path);
    written.map_err(io::Error::from).flatten()
}
