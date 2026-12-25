//! The downloads of toolchains that the VMs of single projects share, kept within `toolchain_cache:`.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::{Duration, UNIX_EPOCH};

use async_trait::async_trait;
use kinhin_config::{self as config, Config};
use kinhin_domain::{HostOs, RuntimeError, Timestamp};
use kinhin_runtimes::{CacheBounds, CachePrune, TartRuntime, ToolchainCache};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::machine::size;
use super::{SetupError, ThisMachine, Workshop};
use crate::BoundedCache;

/// The toolchain cache, and the copies of it that VMs have.
struct Downloads {
    tart: TartRuntime,
    cache: ToolchainCache,
    bounds: CacheBounds,
}

#[async_trait]
impl BoundedCache for Downloads {
    async fn prune(&self, now: Timestamp, cancel: &CancellationToken) -> Result<Option<String>, RuntimeError> {
        self.tart.sweep_cache_copies(cancel).await?;
        let (cache, bounds) = (self.cache.clone(), self.bounds);
        let now = UNIX_EPOCH + Duration::try_from_secs_f64(now.unix_seconds()).unwrap_or_default();
        let done = spawn_blocking(move || cache.prune(bounds, now, false));
        // It fails only when the process ends.
        Ok(summary(&done.await.unwrap_or_default()))
    }
}

/// The bounds that `toolchain_cache:` sets.
fn cache_bounds(wanted: &config::ToolchainCache) -> CacheBounds {
    CacheBounds {
        max_gb: u64::try_from(wanted.max_gb).unwrap_or(0),
        max_age_days: size(wanted.max_age_days),
    }
}

/// What a prune did, if it did anything.
fn summary(done: &CachePrune) -> Option<String> {
    let (files, bytes) = done.total();
    let failed = (done.failed > 0).then(|| format!("; {} could not be removed", done.failed));
    let failed = failed.unwrap_or_default();
    (files > 0 || done.failed > 0).then(|| {
        format!(
            "removed {files} old download(s) of toolchains ({}){failed}",
            megabytes(bytes)
        )
    })
}

/// `bytes` for people.
#[must_use]
pub fn megabytes(bytes: u64) -> String {
    const MB: u64 = 1024 * 1024;
    let tenths = bytes.saturating_mul(10) / MB;
    if tenths < 10_240 {
        format!("{}.{} MB", tenths / 10, tenths % 10)
    } else {
        let tenths = bytes / MB * 10 / 1024;
        format!("{}.{} GB", tenths / 10, tenths % 10)
    }
}

impl ThisMachine {
    /// The downloads of toolchains on a machine with `os`. `None` when that is no Mac, or `config` has no VMs or
    /// `auto_prune: false`.
    #[must_use]
    pub fn downloads_on(&self, os: HostOs, config: &Config) -> Option<Arc<dyn BoundedCache>> {
        let is_wanted = os == HostOs::MacOs && config.uses_tart() && config.toolchain_cache.auto_prune;
        is_wanted.then(|| -> Arc<dyn BoundedCache> {
            let settings = self.tart_settings(config);
            Arc::new(Downloads {
                cache: ToolchainCache::new(settings.cache_root()),
                tart: self.tart(os, settings),
                bounds: cache_bounds(&config.toolchain_cache),
            })
        })
    }
}

impl Workshop {
    /// Removes the downloads of toolchains that `toolchain_cache:` does not allow, also when that has `auto_prune: false`:
    /// somebody asked for it. With `is_dry` it only says what would go. Without a config file, the usual bounds count.
    ///
    /// # Errors
    /// [`SetupError`] when there is a config file and it is wrong.
    pub async fn prune_downloads(&self, is_dry: bool) -> Result<CachePrune, SetupError> {
        let workshop = self.clone();
        let work = spawn_blocking(move || {
            let config = match workshop.config() {
                Err(SetupError::NoConfig(_)) => None,
                config => Some(config?),
            };
            let cache = ToolchainCache::new(workshop.toolchain_cache(config.as_ref()));
            let wanted = config.map(|config| config.toolchain_cache).unwrap_or_default();
            Ok(cache.prune(cache_bounds(&wanted), workshop.clock.wall(), is_dry))
        });
        // It fails only when the process ends.
        work.await.unwrap_or(Ok(CachePrune::default()))
    }

    /// Where these downloads are with `config`.
    #[must_use]
    pub fn toolchain_cache(&self, config: Option<&Config>) -> PathBuf {
        let own = config.and_then(|config| config.storage.toolchain_cache_path.as_ref());
        own.map_or_else(|| self.paths.default_toolchain_cache(), PathBuf::from)
    }

    /// The bytes of these downloads.
    pub async fn downloads_size(&self) -> u64 {
        let workshop = self.clone();
        let size = spawn_blocking(move || {
            let folder = workshop.toolchain_cache(workshop.outline().as_ref());
            ToolchainCache::new(folder).size()
        });
        let size = size.await;
        // It fails only when the process ends.
        size.ok().flatten().unwrap_or_default()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_prune_says_what_it_did() {
        let done = |files, bytes, failed| CachePrune {
            removed: [("p1".to_owned(), (files, bytes))].into(),
            failed,
            left: 0,
        };
        assert_eq!(summary(&CachePrune::default()), None);
        let some = "removed 2 old download(s) of toolchains (1.5 MB)";
        assert_eq!(summary(&done(2, 1_572_864, 0)).as_deref(), Some(some));
        let failed = "removed 0 old download(s) of toolchains (0.0 MB); 3 could not be removed";
        assert_eq!(summary(&done(0, 0, 3)).as_deref(), Some(failed));
        assert_eq!(megabytes(50 * 1024 * 1024 * 1024), "50.0 GB");
        assert_eq!(megabytes(1023 * 1024 * 1024), "1023.0 MB");
        assert_eq!(megabytes(u64::MAX), "17179869183.9 GB");
    }
}
