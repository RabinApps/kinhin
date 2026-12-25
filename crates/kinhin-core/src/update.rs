//! `kinhin update`: finds the newest release, checks who vouches for it, and puts it in the place of this one.
//!
//! `SelfUpdate.swift`, which hands the work to `install.sh`. Here nothing that was downloaded runs before its SHA-256 is the
//! one in the release's `checksums.txt`, and that file has the Ed25519 signature of the key this program was built with.
//!
//! | Module | What it does |
//! |---|---|
//! | `version` | Which release is newer |
//! | `list` | The signed list of a release's files |
//! | `source` | Where releases are, and the downloads |
//! | `origin` | How this copy was installed, which decides who can update it |
//! | `folder` | Replaces the folder of an unpacked archive in one step |
//! | `installer` | Hands a package to Windows Installer |

#[cfg(unix)]
mod folder;
mod installer;
mod list;
mod origin;
mod source;
mod version;

use std::ffi::OsString;
use std::fs::{self, File};
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_domain::{CategorizedError, ErrorCategory, HostArch};
use serde::Serialize;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use crate::command::{CommandError, CommandRunner};
use crate::file_lock::{FileLock, IfHeld};
use crate::os::{OpenHow, Os};
use crate::private_file::{PRIVATE_DIRECTORY_MODE, PRIVATE_FILE_MODE, create_private_directory, write_all};
pub use origin::Origin;
pub use source::{Release, ReleaseSource};
pub use version::ReleaseVersion;

/// Three times the size of the largest package.
const MAX_PACKAGE: u64 = 1 << 30;

/// Why there is no update, or why it was not installed. What was there before still is, except after
/// [`UpdateError::Installer`], where Windows Installer takes back what it did.
#[derive(Debug, thiserror::Error)]
pub enum UpdateError {
    /// Nobody gave this build the key.
    #[error("this build has no update key, so it cannot verify a release; install a release build")]
    NoKey,
    /// This build has a version that no release has.
    #[error("'{0}' is not a version (expected X.Y.Z or X.Y.Z-beta-N)")]
    NotAVersion(String),
    /// A file of the release did not come.
    #[error("could not download {url}: {why}")]
    Download {
        /// Its address.
        url: String,
        /// Why.
        why: String,
    },
    /// Someone changed the list, or signed it with another key.
    #[error("the signature of checksums.txt does not match; refusing to install this release")]
    BadSignature,
    /// The list does not say what it has to.
    #[error("the release's checksums.txt is unusable: {0}")]
    BadList(String),
    /// The file is not the one of the list.
    #[error("{0} does not match its signed checksum; refusing to install it")]
    WrongDigest(String),
    /// The package is not what it says.
    #[error("{0}; refusing to install it")]
    BadPackage(String),
    /// The app that this copy belongs to does it.
    #[error("this kinhin is part of the app, which updates itself: open the app, and look for updates there")]
    AppUpdatesItself,
    /// A package manager does it.
    #[error("a package manager installed this kinhin; run: {0}")]
    PackageManager(String),
    /// Nobody knows how this copy was installed.
    #[error(
        "nothing says how the kinhin at {} was installed, so nothing was changed; the new version is at {page}",
        program.display()
    )]
    Unmanaged {
        /// This program.
        program: PathBuf,
        /// Where to get the new version.
        page: String,
    },
    /// The release has no package for this system.
    #[error("the release has no {0}")]
    NotOffered(String),
    /// Someone else could change what is installed there.
    #[error("{} can be changed by other users, so kinhin does not install anything there", .0.display())]
    SharedFolder(PathBuf),
    /// This user may not change what is installed.
    #[error("this user cannot change {}", .0.display())]
    ReadOnlyFolder(PathBuf),
    /// Something of the user's would be lost.
    #[error("{} is not part of kinhin; move it somewhere else and try again. Nothing was changed", .0.display())]
    InTheWay(PathBuf),
    /// Two updates at once would undo each other.
    #[error("another kinhin update is running; nothing was changed")]
    Busy,
    /// Windows Installer did not do it.
    #[error("{0}")]
    Installer(String),
    /// The disk refused it.
    #[error("could not install the update: {0}")]
    Disk(#[from] io::Error),
    /// The new program or the installer did not run.
    #[error(transparent)]
    Command(CommandError),
    /// The user asked to stop. Nothing was changed.
    #[error("cancelled")]
    Cancelled,
}

impl CategorizedError for UpdateError {
    fn category(&self) -> ErrorCategory {
        match self {
            // It ran, and someone else has to do something.
            Self::AppUpdatesItself
            | Self::PackageManager(_)
            | Self::Unmanaged { .. }
            | Self::NotOffered(_)
            | Self::SharedFolder(_)
            | Self::ReadOnlyFolder(_)
            | Self::InTheWay(_)
            | Self::Cancelled => ErrorCategory::Other,
            Self::NoKey
            | Self::NotAVersion(_)
            | Self::Download { .. }
            | Self::BadSignature
            | Self::BadList(_)
            | Self::WrongDigest(_)
            | Self::BadPackage(_)
            | Self::Busy
            | Self::Installer(_)
            | Self::Disk(_)
            | Self::Command(_) => ErrorCategory::Runtime,
        }
    }
}

impl From<CommandError> for UpdateError {
    fn from(error: CommandError) -> Self {
        match error {
            CommandError::Cancelled => Self::Cancelled,
            error => Self::Command(error),
        }
    }
}

/// What an update is doing now.
#[derive(Clone, Copy, Debug, PartialEq, Serialize)]
#[serde(tag = "step", rename_all = "camelCase")]
pub enum Progress {
    /// It gets the package.
    Download {
        /// How much is there, from 0 to 1.
        fraction: f64,
    },
    /// It checks the package.
    Verify,
    /// It replaces the old version. From here on it cannot be cancelled.
    Install,
}

/// Is told what an update does.
pub type OnProgress<'a> = dyn FnMut(Progress) + Send + 'a;

/// What `kinhin update --check --json` prints.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Check {
    /// The version of this program.
    pub current: String,
    /// The newest one, when that is newer.
    pub latest: Option<String>,
    /// Whether there is a newer one.
    pub available: bool,
    /// How this copy was installed: [`Origin::source`].
    pub source: &'static str,
    /// Whether `kinhin update --yes` can install it.
    pub can_apply: bool,
    /// What the user types when it cannot, if a command does it.
    pub command: Option<String>,
}

/// How the newer release gets here.
enum Way {
    /// The folder of the archive is replaced.
    #[cfg(unix)]
    Folder { asset: String, folder: PathBuf },
    /// Windows Installer does it.
    Installer { asset: String },
}

/// A package that was downloaded and is what its release says. It is removed when this goes.
pub struct Package {
    /// Open, so that nobody can change it on Windows. It has to be closed before the folder goes.
    file: File,
    staging: Staging,
    way: Way,
    #[cfg(unix)]
    version: ReleaseVersion,
    /// Keeps a second update out.
    _lock: FileLock,
}

/// This copy of kinhin, and what an update of it works with.
pub struct Updater {
    /// Where releases come from.
    pub source: ReleaseSource,
    /// The version of this program.
    pub current: String,
    /// This program, without symbolic links.
    pub program: PathBuf,
    /// How it was installed.
    pub origin: Origin,
    /// The processor that it runs on.
    pub arch: HostArch,
    /// Where kinhin keeps its state, for the lock.
    pub state: PathBuf,
    /// A folder of this user's alone, where a package waits for Windows Installer.
    pub downloads: PathBuf,
    /// `SystemRoot`: the folder of Windows.
    pub system_root: Option<OsString>,
    /// The file system.
    pub os: Arc<dyn Os>,
    /// Runs the new program and Windows Installer.
    pub runner: Arc<dyn CommandRunner>,
}

impl Updater {
    /// The newest release, if it is newer than this program. There is no way to an older one: whoever could offer an old
    /// release, with its valid signature, could bring back its mistakes.
    ///
    /// The app is not looked for when it updates itself.
    ///
    /// # Errors
    /// When the release cannot be read or nobody vouches for it.
    pub async fn newer(&self) -> Result<Option<Release>, UpdateError> {
        if self.origin == Origin::App {
            return Ok(None);
        }
        let current = ReleaseVersion::parse(&self.current);
        let current = current.ok_or_else(|| UpdateError::NotAVersion(self.current.clone()))?;
        let release = self.source.latest().await?;
        Ok(Some(release).filter(|release| release.version() > &current))
    }

    /// Says what `newer` found, and changes nothing.
    #[must_use]
    pub fn check(&self, newer: Option<&Release>) -> Check {
        let way = newer.map(|release| self.way(release));
        let command = match &way {
            Some(Err(UpdateError::PackageManager(command))) => Some(command.clone()),
            _ => None,
        };
        Check {
            current: self.current.clone(),
            latest: newer.map(|release| release.version().to_string()),
            available: newer.is_some(),
            source: self.origin.source(),
            can_apply: way.is_some_and(|way| way.is_ok()),
            command,
        }
    }

    /// Why [`install`](Self::install) would refuse `release`, as far as one can tell before it is here.
    ///
    /// # Errors
    /// The reason.
    pub fn can_install(&self, release: &Release) -> Result<(), UpdateError> {
        self.way(release).map(drop)
    }

    fn way(&self, release: &Release) -> Result<Way, UpdateError> {
        if self.origin == Origin::App {
            return Err(UpdateError::AppUpdatesItself);
        }
        let page = self.source.page(release.version());
        let program = self.program.clone();
        let unmanaged = || UpdateError::Unmanaged { program, page };
        let asset = self.origin.asset(release.version(), self.arch);
        if let Some(asset) = &asset
            && !release.offers(asset)
        {
            return Err(UpdateError::NotOffered(asset.clone()));
        }
        if let Some(command) = self.origin.command(asset.as_deref()) {
            return Err(UpdateError::PackageManager(command));
        }
        let asset = asset.ok_or_else(unmanaged)?;
        #[cfg(unix)]
        if self.origin == Origin::Tar {
            let folder = folder::replaceable(&*self.os, &self.program)?;
            return Ok(Way::Folder { asset, folder });
        }
        // Nobody packs an archive for Windows.
        #[cfg(windows)]
        if self.origin == Origin::Tar {
            return Err(UpdateError::NotOffered(asset));
        }
        Ok(Way::Installer { asset })
    }

    /// Downloads the package of `release` and checks it. Nothing is replaced yet, and no other update can begin while the
    /// package is there.
    ///
    /// # Errors
    /// Any [`UpdateError`].
    pub async fn download(
        &self,
        release: &Release,
        cancel: &CancellationToken,
        on_progress: &mut OnProgress<'_>,
    ) -> Result<Package, UpdateError> {
        let way = self.way(release)?;
        let lock = self.lock()?;
        let (asset, staging) = match &way {
            #[cfg(unix)]
            Way::Folder { asset, folder } => (asset, folder::staging(folder)),
            Way::Installer { asset } => {
                create_private_directory(&*self.os, &self.downloads).map_err(disk)?;
                (asset, self.downloads.join("update"))
            }
        };
        let staging = Staging::new(&self.os, staging)?;
        let file = self.fetch(release, asset, &staging, cancel, on_progress).await?;
        Ok(Package {
            file,
            staging,
            way,
            #[cfg(unix)]
            version: release.version().clone(),
            _lock: lock,
        })
    }

    /// Puts `package` in the place of this version. A daemon that runs is left alone.
    ///
    /// # Errors
    /// Any [`UpdateError`]. The old version stays.
    pub async fn install(
        &self,
        package: Package,
        cancel: &CancellationToken,
        on_progress: &mut OnProgress<'_>,
    ) -> Result<(), UpdateError> {
        // What is named last goes first: the file is closed before its folder goes, and the lock outlives both.
        let Package {
            _lock,
            staging,
            file,
            way,
            #[cfg(unix)]
            version,
        } = package;
        if cancel.is_cancelled() {
            return Err(UpdateError::Cancelled);
        }
        match way {
            #[cfg(unix)]
            Way::Folder { folder, .. } => self.replace(&version, file, staging, folder, cancel, on_progress).await,
            Way::Installer { asset } => {
                on_progress(Progress::Install);
                // Nobody can change the file while it is open here.
                let result = self.run_installer(&staging.path.join(&asset)).await;
                drop(file);
                result
            }
        }
    }

    /// Keeps a second update out until it is dropped.
    fn lock(&self) -> Result<FileLock, UpdateError> {
        create_private_directory(&*self.os, &self.state).map_err(disk)?;
        let lock = FileLock::acquire(&*self.os, &self.state.join("update.lock"), IfHeld::Fail);
        lock.map_err(|error| match error.kind() {
            io::ErrorKind::WouldBlock => UpdateError::Busy,
            _ => UpdateError::Disk(error),
        })
    }

    /// Downloads `asset` into `staging`. The file that comes back is open, and is what the release's list says.
    async fn fetch(
        &self,
        release: &Release,
        asset: &str,
        staging: &Staging,
        cancel: &CancellationToken,
        on_progress: &mut OnProgress<'_>,
    ) -> Result<File, UpdateError> {
        let path = staging.path.join(asset);
        let how = OpenHow::CreateNew {
            mode: PRIVATE_FILE_MODE,
        };
        let file = self.os.open(&path, how)?;
        on_progress(Progress::Download { fraction: 0.0 });
        let mut shown = 0;
        let mut written = 0;
        let mut take = |chunk: &[u8], total: Option<u64>| {
            written += u64::try_from(chunk.len()).unwrap_or_default();
            // One line for each percent is enough.
            let percent = total
                .and_then(|total| (written * 100).checked_div(total))
                .unwrap_or(shown);
            if percent > shown {
                shown = percent.min(100);
                let fraction = f64::from(u32::try_from(shown).unwrap_or_default()) / 100.0;
                on_progress(Progress::Download { fraction });
            }
            write_all(&*self.os, &file, chunk)
        };
        let download = self.source.download(release, asset, MAX_PACKAGE, &mut take);
        let done = cancel.run_until_cancelled(download).await;
        done.unwrap_or(Err(UpdateError::Cancelled))?;
        drop(file);
        on_progress(Progress::Verify);
        let (release, asset) = (release.clone(), asset.to_owned());
        blocking(move || {
            let package = installer::open_alone(&path).map_err(UpdateError::Disk);
            package.and_then(|mut package| release.verify(&asset, &mut package).map(|()| package))
        })
        .await
    }
}

/// Does `work`, which waits for the disk, where it holds up nothing else.
async fn blocking<T: Send + 'static>(
    work: impl FnOnce() -> Result<T, UpdateError> + Send + 'static,
) -> Result<T, UpdateError> {
    let done = spawn_blocking(work).await;
    done.map_err(io::Error::from)
        .map_err(UpdateError::Disk)
        .and_then(|result| result)
}

/// An error of this crate about a folder.
fn disk(error: crate::Error) -> UpdateError {
    match error {
        crate::Error::Os(error) => UpdateError::Disk(error),
        error => UpdateError::Disk(io::Error::other(error)),
    }
}

/// A folder of this update's own, which goes with it.
struct Staging {
    path: PathBuf,
}

impl Staging {
    /// Makes it anew. What an update that was cut short left there goes first; the lock says that none is running.
    fn new(os: &Arc<dyn Os>, path: PathBuf) -> Result<Self, UpdateError> {
        remove(&**os, &path)?;
        os.create_dir(&path, PRIVATE_DIRECTORY_MODE)?;
        Ok(Self { path })
    }
}

impl Drop for Staging {
    fn drop(&mut self) {
        // What stays goes with the next update.
        fs::remove_dir_all(&self.path).ok();
    }
}

/// Removes a folder with all that is in it, if it is there. Of a symbolic link only the link goes.
fn remove(os: &dyn Os, folder: &Path) -> io::Result<()> {
    match os.remove_dir_all(folder) {
        Err(error) if error.kind() != io::ErrorKind::NotFound => Err(error),
        _ => Ok(()),
    }
}
