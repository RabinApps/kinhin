//! Finding the tools kinhin runs.

use std::env;
use std::ffi::OsStr;
use std::path::{Path, PathBuf};

use crate::os::Os;

/// Directories searched before `PATH`, so a directory that a job can write to and that comes early on `PATH` cannot
/// replace `tart`, `docker`, `git` and friends.
#[cfg(unix)]
pub const TRUSTED_DIRECTORIES: &[&str] = &[
    "/opt/homebrew/bin",
    "/usr/local/bin",
    "/usr/bin",
    "/bin",
    "/usr/sbin",
    "/sbin",
];

/// None on Windows, where any user may create a folder such as `C:\usr\bin`.
#[cfg(windows)]
pub const TRUSTED_DIRECTORIES: &[&str] = &[];

/// Where a tool's own installer puts it when `PATH` can miss that. Docker Desktop keeps its command in `~/.docker/bin`.
#[must_use]
pub fn installer_directories(name: &str, home: &Path) -> Vec<PathBuf> {
    match name {
        "docker" => vec![home.join(".docker/bin")],
        _ => Vec::new(),
    }
}

/// Finds the executable `name`: in the trusted directories, then on `path` (the value of `PATH`), then in `extra`.
///
/// A path the user `configured` decides alone. When it is not an executable the result is `None`, because looking
/// elsewhere would hide the mistake. An empty one counts as not configured.
#[must_use]
pub fn find(
    os: &dyn Os,
    name: &str,
    configured: Option<&Path>,
    path: Option<&OsStr>,
    extra: &[PathBuf],
) -> Option<PathBuf> {
    let is_executable = |candidate: &PathBuf| os.check_executable(candidate).is_ok();
    if let Some(configured) = configured.filter(|configured| !configured.as_os_str().is_empty()) {
        return Some(configured.to_path_buf()).filter(is_executable);
    }
    let file = format!("{name}{}", env::consts::EXE_SUFFIX);
    let trusted = TRUSTED_DIRECTORIES.iter().map(PathBuf::from);
    // As in Swift, a relative entry counts from the root, not from the current directory.
    let on_path = path
        .into_iter()
        .flat_map(env::split_paths)
        .filter(|directory| !directory.as_os_str().is_empty())
        .map(|directory| Path::new("/").join(directory));
    trusted
        .chain(on_path)
        .chain(extra.iter().cloned())
        .map(|directory| directory.join(&file))
        .find(is_executable)
}
