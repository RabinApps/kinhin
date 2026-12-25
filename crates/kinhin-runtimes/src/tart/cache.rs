//! The toolchain cache in the VMs. `ToolchainCacheLayers.swift` and `ToolchainCacheMount.swift`.
//!
//! The bake of a project's image fills the folder of that image. A VM then gets a copy of its own, which costs nothing on APFS
//! until a job writes, and which goes with the VM. So no job writes what another one reads. Under `isolation: none` the
//! jobs of an image share a folder, but not the one of the bakes: the next image would have what a job left there. A
//! strict VM gets nothing.
//!
//! Without the cache a job only takes longer, so nothing here makes a start fail.

use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_bootstrap::toolchains::VM_CACHE_SHARE;
use kinhin_core::os::{FileKind, Os};
use kinhin_core::private_file::create_private_directory;
use kinhin_core::storage::{StoragePlace, require_storage};
use kinhin_domain::{CacheAccess, InstanceId, RepoRoute, RuntimeError};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use crate::Error;
use crate::tool::Tool;

/// The folder of the copies. It is beside the cache, so that both are on one disk.
const COPIES: &str = "toolchain-layers";
/// What the name of a copy ends with that is not complete.
const PARTIAL: &str = ".partial";
/// What the folder ends with that jobs share.
pub(crate) const JOBS: &str = "-jobs";
const COPY: Duration = Duration::from_mins(10);
/// More than any key of an image has.
const MAX_SCOPE: usize = 64;

/// The arguments that share `folder` with a VM.
pub(super) fn share_arguments(folder: &Path) -> [String; 2] {
    ["--dir".to_owned(), format!("{VM_CACHE_SHARE}:{}", folder.display())]
}

/// Removes the folder `path`. One that is not there is fine.
fn remove_folder(files: &dyn Os, path: &Path) -> io::Result<()> {
    match files.remove_dir_all(path) {
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
        result => result,
    }
}

impl TartRuntime {
    /// The folder of the cache that the image with the key `scope` has.
    ///
    /// # Errors
    /// When it cannot be made, or the disk that it is on is away.
    pub(super) fn cache_folder(&self, scope: &str) -> Result<PathBuf, RuntimeError> {
        let is_name = |byte: u8| byte.is_ascii_alphanumeric() || byte == b'-';
        if scope.is_empty() || scope.len() > MAX_SCOPE || !scope.bytes().all(is_name) {
            return Err(Error::CacheScope.into());
        }
        let files = &*self.host.files;
        if let Some(root) = &self.settings.toolchain_cache {
            require_storage(files, StoragePlace::ToolchainCache, root).map_err(Error::Storage)?;
        }
        let folder = self.settings.cache_root().join(scope);
        create_private_directory(files, &folder).map_err(Error::CacheFolder)?;
        Ok(folder)
    }

    /// What the VM `id` gets of the cache, if its route has one and it can be had.
    pub(super) async fn cache_share(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Option<PathBuf> {
        let scope = route.cache_scope.as_deref().unwrap_or_default();
        let folder = match route.cache_access() {
            CacheAccess::Seeded => self.copy_of_cache(id, scope, cancel).await,
            CacheAccess::Writable if scope.is_empty() => Err(Error::CacheScope.into()),
            CacheAccess::Writable => self.cache_folder(&format!("{scope}{JOBS}")),
            CacheAccess::Off => return None,
        };
        folder
            .inspect_err(|error| {
                let text = format!("starting without the toolchain cache: {error}");
                self.services.log.warn(id.as_str(), &text);
            })
            .ok()
    }

    /// A VM that starts again finds its copy as it left it.
    async fn copy_of_cache(
        &self,
        id: &InstanceId,
        scope: &str,
        cancel: &CancellationToken,
    ) -> Result<PathBuf, RuntimeError> {
        let (files, cache) = (&*self.host.files, self.cache_folder(scope)?);
        let copy = self.copies().join(id.as_str());
        let found = files.symlink_metadata(&copy);
        if found.is_ok_and(|info| info.kind == FileKind::Directory) {
            return Ok(copy);
        }
        create_private_directory(files, &self.copies()).map_err(Error::CacheFolder)?;
        let partial = self.copies().join(format!("{id}{PARTIAL}"));
        // Only APFS can clone.
        let cloned = self.copy_folder(&["-c", "-R"], &cache, &partial, cancel).await;
        match cloned {
            Err(RuntimeError::Cancelled) => return Err(RuntimeError::Cancelled),
            Err(_) => self.copy_folder(&["-R"], &cache, &partial, cancel).await?,
            Ok(()) => {}
        }
        files.rename(&partial, &copy).map_err(Error::CacheCopy)?;
        Ok(copy)
    }

    async fn copy_folder(
        &self,
        options: &[&str],
        from: &Path,
        to: &Path,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        remove_folder(&*self.host.files, to).map_err(Error::CacheCopy)?;
        let tool = Tool::new("/bin/cp".into(), self.services.clone());
        let folders = [from, to].map(|folder| folder.display().to_string());
        let arguments = options.iter().map(|option| (*option).to_owned()).chain(folders);
        let copied = tool.run(&tool.command(arguments, COPY), cancel).await?;
        tool.require(copied, "copying the toolchain cache").map(drop)
    }

    fn copies(&self) -> PathBuf {
        self.settings.cache_root().with_file_name(COPIES)
    }

    /// Removes the copy of the VM `id`, which is gone. A job can have put any number of files into it.
    pub(super) async fn drop_cache_copy(&self, id: &InstanceId) -> io::Result<()> {
        self.remove_copies(vec![id.to_string(), format!("{id}{PARTIAL}")]).await
    }

    async fn remove_copies(&self, names: Vec<String>) -> io::Result<()> {
        let (files, folder) = (Arc::clone(&self.host.files), self.copies());
        let mut names = names.into_iter();
        let remove = move || names.try_for_each(|name| remove_folder(&*files, &folder.join(name)));
        // It fails only when the process ends.
        spawn_blocking(remove).await.unwrap_or(Ok(()))
    }

    /// Removes the copies whose VMs somebody removed without kinhin.
    ///
    /// # Errors
    /// When Tart does not say which VMs there are, or a copy stays.
    pub async fn sweep_cache_copies(&self, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        // In this order: a VM is there before its copy.
        let mut names = self.host.files.read_dir(&self.copies()).unwrap_or_default();
        if names.is_empty() {
            return Ok(());
        }
        let vms = self.vms_now(cancel).await?;
        names.retain(|name| {
            let name = name.to_string_lossy();
            let vm = name.strip_suffix(PARTIAL).unwrap_or(&name);
            !vms.iter().any(|other| other.name == vm)
        });
        let names = names.iter().map(|name| name.to_string_lossy().into_owned());
        Ok(self.remove_copies(names.collect()).await.map_err(Error::CacheCopy)?)
    }
}
