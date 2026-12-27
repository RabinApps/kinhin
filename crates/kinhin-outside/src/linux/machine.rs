//! The files of this machine, as the sandbox needs to know them, and the files that the sandbox needs.

use std::fs::{self, File, Permissions};
use std::io;
use std::os::unix::fs::PermissionsExt as _;
use std::path::Path;

use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use rustix::process::{getegid, geteuid};

use crate::Error;
use crate::bubblewrap::{Entry, HostFiles, etc_files};
use crate::elf;
use crate::layout::Layout;
use crate::program::LOGBACK;
use crate::request::SHARE_NAMES;
use crate::shims::{RELAY, TOOLS, script};
use crate::unix::links;

/// The files of this machine.
#[derive(Clone, Copy, Debug)]
pub struct SystemFiles;

impl HostFiles for SystemFiles {
    fn entry(&self, path: &str) -> Entry {
        match fs::symlink_metadata(path) {
            Ok(info) if info.is_dir() => Entry::Directory,
            Ok(info) if info.is_file() => Entry::File,
            // Neither, and nothing: only a link says something.
            _ => {
                let target = fs::read_link(path)
                    .ok()
                    .and_then(|target| target.into_os_string().into_string().ok());
                target.map_or(Entry::Missing, Entry::Link)
            }
        }
    }

    fn real_file(&self, path: &str) -> Option<String> {
        let real = fs::canonicalize(path).ok().filter(|real| real.is_file());
        real.and_then(|real| real.into_os_string().into_string().ok())
    }

    fn interpreter(&self, path: &str) -> Option<String> {
        File::open(path)
            .ok()
            .and_then(|mut program| elf::interpreter(&mut program))
    }
}

/// Makes the folders of the runner whose folder is `runner_folder` on the new, empty disk of the instance. The sandbox
/// mounts each of them onto itself, so they are there before it starts. Blocks.
///
/// # Errors
/// One of them cannot be made.
pub fn prepare_disk(os: &dyn Os, layout: &Layout, runner_folder: &str) -> Result<(), Error> {
    let runner = format!("{}/{runner_folder}", layout.work());
    let shares = SHARE_NAMES.map(|name| format!("{runner}/{name}"));
    let on_disk = [layout.work(), runner, layout.temporary()];
    let mut folders = on_disk.iter().chain(&shares);
    let made = folders.try_for_each(|folder| create_private_directory(os, Path::new(folder)));
    made.map_err(Error::from)
}

/// Makes the link, the shims with a copy of `cli`, and what else the sandbox shows a runner that it may not write to.
/// Every runner of the instance gets the same. Blocks.
///
/// # Errors
/// One of them cannot be made.
pub fn prepare(os: &dyn Os, layout: &Layout, cli: &Path) -> Result<(), Error> {
    let fresh = [layout.home(), layout.control(), layout.shims(), layout.sandbox_etc()];
    // A start after a stop finds those of the last runner.
    fresh.iter().try_for_each(|old| remove_folder(Path::new(old)))?;
    let mut folders = fresh.iter();
    folders.try_for_each(|folder| create_private_directory(os, Path::new(folder)))?;
    let home = format!("{}/home", layout.link());
    let mut etc = etc_files(geteuid().as_raw(), getegid().as_raw(), &home)
        .into_iter()
        .map(|(name, text)| (format!("{}/{name}", layout.sandbox_etc()), text))
        .chain([(layout.logback(), LOGBACK.to_owned())]);
    etc.try_for_each(|(path, text)| write_private_file(os, text.as_bytes(), Path::new(&path)))?;
    let linked = links::renew(layout).and_then(|()| install_shims(layout, cli));
    linked.map_err(Error::from)
}

/// `cli` is copied: an update replaces kinhin while this runner goes on.
fn install_shims(layout: &Layout, cli: &Path) -> io::Result<()> {
    let place = |name: &str| format!("{}/{name}", layout.shims());
    let only_run = |path: String| fs::set_permissions(path, Permissions::from_mode(0o500));
    fs::copy(cli, place(RELAY))
        .and_then(|_| only_run(place(RELAY)))
        .and_then(|()| {
            let mut tools = TOOLS.into_iter();
            tools.try_for_each(|tool| fs::write(place(tool), script(tool, layout)).and_then(|()| only_run(place(tool))))
        })
}

/// One that is not there is gone.
fn remove_folder(path: &Path) -> io::Result<()> {
    match fs::remove_dir_all(path) {
        Err(error) if error.kind() != io::ErrorKind::NotFound => Err(error),
        _ => Ok(()),
    }
}
