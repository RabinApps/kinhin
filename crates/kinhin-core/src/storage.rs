//! The folders that the config can move to another disk, and whether that disk is there. `StoragePreflight.swift`.
//!
//! Nothing falls back to the usual place, and nothing is written below the mount point of a disk that is away: the data
//! would land on the start disk, and be hidden there once the other one is back.

use std::path::{Component, Path, PathBuf};

use kinhin_domain::{CategorizedError, ErrorCategory};

use crate::os::{FileKind, Os, Volume};

/// A folder that has a key of its own in the config.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum StoragePlace {
    /// Tart's VMs and images.
    TartHome,
    /// Everything of Apple's `container`.
    ContainerAppRoot,
    /// The Docker Hub cache.
    RegistryCache,
    /// The downloads of toolchains.
    ToolchainCache,
}

impl StoragePlace {
    /// The key.
    #[must_use]
    pub const fn key(self) -> &'static str {
        match self {
            Self::TartHome => "tart_home",
            Self::ContainerAppRoot => "container_app_root",
            Self::RegistryCache => "registry_cache_path",
            Self::ToolchainCache => "toolchain_cache_path",
        }
    }

    /// What messages call it.
    #[must_use]
    pub const fn title(self) -> &'static str {
        match self {
            Self::TartHome => "Tart home",
            Self::ContainerAppRoot => "Apple container app root",
            Self::RegistryCache => "Docker Hub cache",
            Self::ToolchainCache => "toolchain cache",
        }
    }
}

/// Why nothing may be written to such a folder now.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("{} ({}, {}) is not ready: {problem} — {fix}", place.key(), place.title(), path.display())]
pub struct StorageProblem {
    /// Which one it is.
    pub place: StoragePlace,
    /// Where the config puts it.
    pub path: PathBuf,
    /// What is wrong.
    pub problem: String,
    /// What to do about it.
    pub fix: String,
}

impl CategorizedError for StorageProblem {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}

/// What a look at such a folder found.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StorageState {
    /// Which one it is.
    pub place: StoragePlace,
    /// Where the config puts it.
    pub path: PathBuf,
    /// Where the volume that holds it is mounted, if it could be read.
    pub mount_point: Option<PathBuf>,
    /// Why it cannot be used, if it cannot.
    pub problem: Option<StorageProblem>,
}

/// Checks that `path`, where the config puts `place`, is a folder or can become one, on a disk that is there.
///
/// # Errors
/// The first problem.
pub fn require_storage(os: &dyn Os, place: StoragePlace, path: &Path) -> Result<(), StorageProblem> {
    examine_storage(os, place, path).problem.map_or(Ok(()), Err)
}

/// Looks at `path`, where the config puts `place`.
#[must_use]
pub fn examine_storage(os: &dyn Os, place: StoragePlace, path: &Path) -> StorageState {
    let nearest = path
        .ancestors()
        .find_map(|folder| os.metadata(folder).ok().map(|info| (folder, info.kind)));
    let volume = nearest.and_then(|(folder, _)| os.volume(folder).ok());
    let found = match nearest {
        Some((blocker, kind)) if kind != FileKind::Directory => Some(blocked(place, path, blocker)),
        Some(_) | None => volume_problem(place, path, volume.as_ref()),
    };
    StorageState {
        place,
        path: path.to_owned(),
        mount_point: volume.map(|volume| volume.mount_point),
        problem: found.map(|(problem, fix)| StorageProblem {
            place,
            path: path.to_owned(),
            problem,
            fix,
        }),
    }
}

/// A problem and what to do about it.
type Finding = (String, String);

/// `blocker` is `path` or above it, and no folder.
fn blocked(place: StoragePlace, path: &Path, blocker: &Path) -> Finding {
    let (key, blocker_name) = (place.key(), blocker.display());
    if blocker == path {
        let problem = format!("{blocker_name} exists but is not a directory");
        return (problem, format!("point {key} at a directory"));
    }
    (
        format!("{blocker_name} is a file, so {} cannot be created", path.display()),
        format!("move {blocker_name} aside, or point {key} somewhere else"),
    )
}

fn volume_problem(place: StoragePlace, path: &Path, volume: Option<&Volume>) -> Option<Finding> {
    let expected = expected_mount_point(path);
    let Some(volume) = volume else {
        let fix = expected.map_or_else(
            || "check that the path exists".to_owned(),
            |(_, expected)| format!("check that {expected} is mounted (diskutil list)"),
        );
        return Some((format!("the volume holding {} could not be read", path.display()), fix));
    };
    if let Some((name, expected)) = expected.filter(|(_, expected)| !is_mounted(expected, &volume.mount_point)) {
        let fix = format!(
            "mount {expected} (diskutil mount {}), then retry; kinhin will not use the internal disk instead",
            shell_word(&name)
        );
        return Some((format!("the volume {expected} is not mounted"), fix));
    }
    volume.ignores_ownership.then(|| {
        let mount_point = volume.mount_point.display().to_string();
        let more = match place {
            StoragePlace::ContainerAppRoot => {
                ", then recopy any container files that were copied there before ownership was enabled (launchd rejects \
                 those plists even with the right owner and mode)"
            }
            StoragePlace::TartHome | StoragePlace::RegistryCache | StoragePlace::ToolchainCache => "",
        };
        (
            format!("ownership is disabled on {mount_point}"),
            format!("run `sudo diskutil enableOwnership {}`{more}", shell_word(&mount_point)),
        )
    })
}

/// `NAME` and `/Volumes/NAME` for a path on another disk of a Mac. Any other path is on whatever volume holds it, and there is no disk
/// to wait for. The start disk of a Mac does not tell `volumes` from `Volumes`.
fn expected_mount_point(path: &Path) -> Option<(String, String)> {
    let mut names = path.components().filter_map(|part| match part {
        Component::Normal(name) => Some(name),
        _ => None,
    });
    let is_external = names.next()?.eq_ignore_ascii_case("Volumes");
    let name = names.next().filter(|_| is_external)?.to_string_lossy().into_owned();
    let mount_point = format!("/Volumes/{name}");
    Some((name, mount_point))
}

/// Whether the volume at `mount_point` is the one of `expected`, or inside it. Without its disk, `expected` is on the start
/// disk, also when a folder with that name was left there.
fn is_mounted(expected: &str, mount_point: &Path) -> bool {
    let mount_point = mount_point.to_string_lossy().to_lowercase();
    Path::new(&mount_point).starts_with(expected.to_lowercase())
}

/// `text` as one word of a shell.
fn shell_word(text: &str) -> String {
    let is_plain = |letter: char| letter.is_ascii_alphanumeric() || "/._-".contains(letter);
    if !text.is_empty() && text.chars().all(is_plain) {
        text.to_owned()
    } else {
        format!("'{}'", text.replace('\'', r"'\''"))
    }
}
