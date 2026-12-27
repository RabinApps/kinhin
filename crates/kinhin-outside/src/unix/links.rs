//! The short link to the folder of an instance: Atlassian's runner splits its command lines at spaces, and the address of
//! a socket is short. `OutsideRunnerLayout.linuxLinkDirectory`.

use std::fs::{self, DirBuilder};
use std::io;
use std::os::unix::fs::{DirBuilderExt as _, MetadataExt as _, symlink};
use std::path::Path;

use kinhin_core::log::Log;
use rustix::process::geteuid;

use crate::Error;
use crate::layout::Layout;
use crate::text::is_plain_path;

/// Where the links of `user` are: `runtime`, which is `$XDG_RUNTIME_DIR`, else the folder of that user in `runtimes`,
/// which is `/run/user`. Each only when it is a folder that nobody else may enter, as systemd makes it. Else
/// `<temporary>/kinhin-<user>`, made so when it is missing. Two processes of a user have to arrive at the same one, also
/// one that was started without the variable.
///
/// # Errors
/// [`Error::Refused`] when none is this user's alone: whoever else could write there could put a link of their own.
pub fn link_directory(runtime: Option<&str>, user: u32, runtimes: &str, temporary: &str) -> Result<String, Error> {
    let own = format!("{runtimes}/{user}");
    let candidates = [runtime, Some(own.as_str())].into_iter().flatten();
    let is_fit = |path: &&str| is_plain_path(path) && !path.contains(' ') && is_of_user_alone(path, user);
    if let Some(found) = { candidates }.find(is_fit) {
        return Ok(found.to_owned());
    }
    let fallback = format!("{temporary}/kinhin-{user}");
    // It may be there; the check tells.
    let _ = DirBuilder::new().mode(0o700).create(&fallback);
    if is_of_user_alone(&fallback, user) {
        Ok(fallback)
    } else {
        let why = format!("{fallback}, which is not a folder of this user's alone (0700)");
        Err(Error::refused(why))
    }
}

/// [`link_directory`] of the user of this process, whose `$XDG_RUNTIME_DIR` is `runtime`.
///
/// # Errors
/// As there.
pub fn own_link_directory(runtime: Option<&str>) -> Result<String, Error> {
    link_directory(runtime, geteuid().as_raw(), "/run/user", "/tmp")
}

/// What was `found`, else no folder: then nothing can start, and `log` says why, but what is there is still found and
/// removed.
#[must_use]
pub fn or_nowhere(found: Result<String, Error>, log: &Log) -> String {
    found.unwrap_or_else(|error| {
        log.warn("engine", &format!("no runner can stay outside its containers: {error}"));
        String::new()
    })
}

/// A folder itself, not a link to one.
fn is_of_user_alone(path: &str, user: u32) -> bool {
    fs::symlink_metadata(path).is_ok_and(|info| info.is_dir() && info.uid() == user && info.mode() & 0o777 == 0o700)
}

/// Makes the link of `layout`, or makes it anew: what cleans up such folders takes away what is old. There is no moment
/// without it.
///
/// # Errors
/// It cannot be made.
pub fn renew(layout: &Layout) -> io::Result<()> {
    let fresh = format!("{}.{}", layout.link(), std::process::id());
    // One that a killed process left.
    let _ = fs::remove_file(&fresh);
    symlink(layout.root(), &fresh).and_then(|()| fs::rename(fresh, layout.link()))
}

/// Takes the link away.
pub fn remove(layout: &Layout) {
    if fs::read_link(layout.link()).is_ok_and(|target| target == Path::new(layout.root())) {
        // It is of no use without the instance, and does no harm.
        let _ = fs::remove_file(layout.link());
    }
}
