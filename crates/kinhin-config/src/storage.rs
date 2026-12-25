//! `tart_home` and the other keys that move large folders to another disk.

use std::path::Path;

use kinhin_core::storage::StoragePlace;

use crate::error::Result;
use crate::text::trim_spaces;
use crate::written;

/// Where the large folders are. `None` is the usual place. Each path is absolute, without a slash at its end.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Storage {
    /// `tart_home`: Tart's VMs and images.
    pub tart_home: Option<String>,
    /// `container_app_root`: everything of Apple container.
    pub container_app_root: Option<String>,
    /// `registry_cache_path`: the Docker Hub cache.
    pub registry_cache_path: Option<String>,
    /// `toolchain_cache_path`: the downloads of toolchains.
    pub toolchain_cache_path: Option<String>,
}

impl Storage {
    /// The folders that the config names.
    pub fn configured(&self) -> impl Iterator<Item = (StoragePlace, &Path)> {
        let places = [
            (StoragePlace::TartHome, &self.tart_home),
            (StoragePlace::ContainerAppRoot, &self.container_app_root),
            (StoragePlace::RegistryCache, &self.registry_cache_path),
            (StoragePlace::ToolchainCache, &self.toolchain_cache_path),
        ];
        let named = places.into_iter();
        named.filter_map(|(place, path)| Some((place, Path::new(path.as_deref()?))))
    }
}

const TOOLCHAIN_CACHE: &str = "toolchain_cache_path";

/// Reads the four keys. Whether the disks are there is not checked: the config has to load without them too.
pub(crate) fn read(written: &written::Config) -> Result<Storage> {
    let storage = Storage {
        tart_home: path(written.tart_home.as_deref(), "tart_home")?,
        container_app_root: path(written.container_app_root.as_deref(), "container_app_root")?,
        registry_cache_path: path(written.registry_cache_path.as_deref(), "registry_cache_path")?,
        toolchain_cache_path: path(written.toolchain_cache_path.as_deref(), TOOLCHAIN_CACHE)?,
    };
    // This one is mounted as `path:name`.
    let mounted = storage.toolchain_cache_path.as_deref();
    if let Some(path) = mounted.filter(|path| path.contains(|c: char| c == ':' || c.is_ascii_control())) {
        invalid!("{TOOLCHAIN_CACHE} must not contain ':' or control characters, got '{path}'");
    }
    check_apart(&storage)?;
    Ok(storage)
}

fn path(raw: Option<&str>, key: &str) -> Result<Option<String>> {
    let Some(path) = raw.map(trim_spaces) else {
        return Ok(None);
    };
    if path.is_empty() {
        invalid!("{key} must not be empty (remove the key to use the default location)");
    }
    if path.contains(['\n', '\u{b}', '\u{c}', '\r', '\u{85}', '\u{2028}', '\u{2029}', '\0']) {
        invalid!("{key} must be a single-line path");
    }
    if path.starts_with('~') {
        invalid!("{key} must be an absolute path; write the home folder out ({key}: /Users/…)");
    }
    if !path.starts_with('/') {
        invalid!("{key} must be an absolute path starting with /, got '{path}'");
    }
    let parts: Vec<&str> = path.split('/').filter(|part| !part.is_empty()).collect();
    if parts.iter().any(|part| matches!(*part, "." | "..")) {
        invalid!("{key} must not contain '.' or '..' components, got '{path}'");
    }
    if parts.is_empty() {
        invalid!("{key} must not be the root directory /");
    }
    if let ["Volumes", volume] = parts.as_slice() {
        invalid!("{key} must be a directory on the volume, not the volume itself; use /Volumes/{volume}/<folder>");
    }
    Ok(Some(format!("/{}", parts.join("/"))))
}

/// Tart and Apple container each own all of their folder, so none may be in another.
fn check_apart(storage: &Storage) -> Result<()> {
    let paths = [
        ("tart_home", &storage.tart_home),
        ("container_app_root", &storage.container_app_root),
        ("registry_cache_path", &storage.registry_cache_path),
        (TOOLCHAIN_CACHE, &storage.toolchain_cache_path),
    ];
    let mut paths = paths
        .into_iter()
        .filter_map(|(key, path)| Some((key, path.as_deref()?)));
    while let Some(first) = paths.next() {
        paths.clone().try_for_each(|second| check_pair(first, second))?;
    }
    Ok(())
}

fn check_pair(first: (&str, &str), second: (&str, &str)) -> Result<()> {
    if first.1 == second.1 {
        invalid!(
            "{} and {} are the same directory ({}); give each its own directory",
            first.0,
            second.0,
            first.1
        );
    }
    for ((outer_key, outer), (inner_key, inner)) in [(first, second), (second, first)] {
        if inner.strip_prefix(outer).is_some_and(|rest| rest.starts_with('/')) {
            let parent = outer.rsplit_once('/').map_or("", |(parent, _)| parent);
            invalid!(
                "{inner_key} ({inner}) is inside {outer_key} ({outer}); give each its own sibling directory under \
                 {parent}/"
            );
        }
    }
    Ok(())
}
