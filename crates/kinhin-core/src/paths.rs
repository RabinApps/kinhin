//! Where kinhin keeps its files.

use std::ffi::{OsStr, OsString};
use std::io;
use std::path::{Path, PathBuf};

use crate::os::Os;
use crate::private_file::{
    PRIVATE_DIRECTORY_MODE, PRIVATE_FILE_MODE, create_directories, create_private_directory, directory_of,
};
use crate::{Error, Warning};

/// The systems that have their own convention for where an application keeps its files.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Platform {
    /// `~/Library/Application Support`.
    MacOs,
    /// `$XDG_DATA_HOME`, or `~/.local/share`.
    Linux,
    /// `%LOCALAPPDATA%`.
    Windows,
}

impl Platform {
    /// The system this was built for.
    #[cfg(target_os = "macos")]
    pub const CURRENT: Self = Self::MacOs;
    /// The system this was built for.
    #[cfg(target_os = "linux")]
    pub const CURRENT: Self = Self::Linux;
    /// The system this was built for.
    #[cfg(windows)]
    pub const CURRENT: Self = Self::Windows;
}

/// What decides where the files are. The command reads these once at startup and passes them on.
#[derive(Debug, Clone, Default)]
pub struct Surroundings {
    /// The user's home directory.
    pub home: PathBuf,
    /// The current directory, which a relative `KINHIN_SUPPORT_DIR` counts from.
    pub working_directory: PathBuf,
    /// `KINHIN_SUPPORT_DIR`: moves every support file. Keep it short, because the daemon's socket is inside and the path of
    /// a Unix socket is limited to about 100 bytes.
    pub support_directory: Option<OsString>,
    /// `XDG_DATA_HOME`, for Linux. Ignored unless it is absolute.
    pub xdg_data_home: Option<OsString>,
    /// `LOCALAPPDATA`, for Windows.
    pub local_app_data: Option<OsString>,
}

/// The locations of kinhin's files.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Paths {
    support: PathBuf,
    legacy_support: Option<PathBuf>,
}

impl Paths {
    /// The locations on `platform`.
    #[must_use]
    pub fn new(platform: Platform, surroundings: &Surroundings) -> Self {
        let applications = match platform {
            Platform::MacOs => surroundings.home.join("Library/Application Support"),
            Platform::Linux => non_empty(surroundings.xdg_data_home.as_deref())
                .filter(|directory| directory.has_root())
                .map_or_else(|| surroundings.home.join(".local/share"), Path::to_path_buf),
            Platform::Windows => non_empty(surroundings.local_app_data.as_deref())
                .map_or_else(|| surroundings.home.join("AppData").join("Local"), Path::to_path_buf),
        };
        let support = non_empty(surroundings.support_directory.as_deref()).map_or_else(
            || applications.join("Kinhin"),
            |directory| surroundings.working_directory.join(directory),
        );
        // No build from before the rename ran on Windows, so a folder with that name there is someone else's.
        let legacy_support = (platform != Platform::Windows).then(|| applications.join("Orchard"));
        Self {
            support,
            legacy_support,
        }
    }

    /// The support directory, which holds everything below.
    #[must_use]
    pub fn support(&self) -> &Path {
        &self.support
    }

    /// The support directory of builds from before kinhin had its name.
    #[must_use]
    pub fn legacy_support(&self) -> Option<&Path> {
        self.legacy_support.as_deref()
    }

    /// The configuration file.
    #[must_use]
    pub fn config(&self) -> PathBuf {
        self.support.join("config.yaml")
    }

    /// The copy of the configuration file from before its last change.
    #[must_use]
    pub fn config_backup(&self) -> PathBuf {
        self.support.join("config.yaml.bak")
    }

    /// The directory of the logs.
    #[must_use]
    pub fn logs(&self) -> PathBuf {
        self.support.join("logs")
    }

    /// The directory of the state files.
    #[must_use]
    pub fn state(&self) -> PathBuf {
        self.support.join("state")
    }

    /// The toolchain download cache, unless `toolchain_cache_path:` moves it.
    #[must_use]
    pub fn default_toolchain_cache(&self) -> PathBuf {
        self.support.join("toolchain-cache")
    }
}

fn non_empty(value: Option<&OsStr>) -> Option<&Path> {
    value.filter(|value| !value.is_empty()).map(Path::new)
}

/// What became of the support directory of a build from before kinhin had its name.
#[derive(Debug)]
pub enum Migration {
    /// There is none, or the new one exists already.
    NotNeeded,
    /// It was moved to the new name.
    Moved,
    /// It is still under the old name, and a new empty directory is used.
    Failed(Error),
}

/// What [`prepare_support_directories`] did. The caller logs it.
#[derive(Debug)]
pub struct Prepared {
    /// What became of the support directory of an old build.
    pub migration: Migration,
    /// What failed. None of it stops the start: the first write into a directory that is not usable reports the reason.
    pub warnings: Vec<Warning>,
}

/// Moves the support directory of an old build, creates the private directories, and closes files to other users that
/// earlier builds left readable.
pub fn prepare_support_directories(os: &dyn Os, paths: &Paths) -> Prepared {
    let mut warnings = Vec::new();
    let migration = migrate_legacy_support(os, paths).unwrap_or_else(|error| Migration::Failed(error.into()));
    for directory in [paths.support().to_path_buf(), paths.logs(), paths.state()] {
        let secured = secure_directory(os, &directory);
        warnings.extend(secured.err().map(|error| Warning {
            what: format!("securing {}", directory.display()),
            error,
        }));
    }
    for file in exposed_files(os, paths) {
        let restricted = os.set_mode(&file, PRIVATE_FILE_MODE);
        warnings.extend(restricted.err().map(|error| Warning {
            what: format!("restricting {}", file.file_name().unwrap_or_default().display()),
            error: Error::Os(error),
        }));
    }
    Prepared { migration, warnings }
}

/// Moves the old support directory when it exists and the new one does not.
fn migrate_legacy_support(os: &dyn Os, paths: &Paths) -> io::Result<Migration> {
    let Some(legacy) = paths.legacy_support() else {
        return Ok(Migration::NotNeeded);
    };
    if os.metadata(legacy).is_err() || os.metadata(paths.support()).is_ok() {
        return Ok(Migration::NotNeeded);
    }
    create_directories(os, directory_of(paths.support()), 0o777)?;
    os.rename(legacy, paths.support())?;
    Ok(Migration::Moved)
}

/// Creates the directory, or closes one to other users that an older build made with the default umask.
fn secure_directory(os: &dyn Os, directory: &Path) -> Result<(), Error> {
    create_private_directory(os, directory)?;
    os.set_mode(directory, PRIVATE_DIRECTORY_MODE)?;
    Ok(())
}

/// The configuration, its backup and the live and rotated logs, as far as they exist.
fn exposed_files(os: &dyn Os, paths: &Paths) -> Vec<PathBuf> {
    // No logs directory just means there are no logs to close.
    let names = os.read_dir(&paths.logs()).unwrap_or_default();
    let logs = names
        .into_iter()
        .filter(|name| name.as_encoded_bytes().starts_with(b"kinhin.log"))
        .map(|name| paths.logs().join(name));
    [paths.config(), paths.config_backup()]
        .into_iter()
        .chain(logs)
        .filter(|file| os.metadata(file).is_ok())
        .collect()
}
