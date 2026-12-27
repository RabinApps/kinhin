//! Tart on this machine, for the engine and the doctor. It is only there on a Mac.
//!
//! What the machine is comes as a value, so that the tests on every system see what a Mac does.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::{Config, DEFAULT_IMAGE};
use kinhin_domain::{HostFacts, HostOs, Runtime, RuntimeError, RuntimeHealth, Timestamp, VmPhases};
use kinhin_images::{BakedImages, TartImages};
use kinhin_runtimes::{Host, NetworkOverlap, TartRuntime, TartServices, TartSettings};

use tokio_util::sync::CancellationToken;

use super::ThisMachine;
use super::machine::size;
use crate::BoundedCache;
use crate::tools::tart_blocked;

/// Tart on a Mac.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TartFindings {
    /// Its command, if it is installed.
    pub program: Option<PathBuf>,
    /// Whether it works.
    pub health: RuntimeHealth,
    /// Why it cannot run on this Mac, if it cannot.
    pub blocked: Option<String>,
    /// Whether Softnet is there, without which no strict VM starts.
    pub has_softnet: bool,
    /// Whether the image of the VMs can be used, or why nobody knows. `None` when Tart does not work.
    pub image: Option<Result<TartImage, String>>,
    /// Where `base_image` is, when the config has one and Tart works.
    pub base: Option<TartImage>,
    /// Where each image of `images:` is. Empty when nobody knows.
    pub named: BTreeMap<String, TartImage>,
    /// The networks of VMs whose addresses another network of this Mac has too.
    pub overlaps: Vec<NetworkOverlap>,
}

/// Where the image of the VMs is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TartImage {
    /// On this Mac.
    Local,
    /// In a registry, from which Tart gets it when the first VM starts.
    Registry,
    /// Nowhere, so no VM starts.
    Missing,
}

struct Pulled {
    tart: TartRuntime,
    max_gb: u32,
    max_age_days: u32,
}

#[async_trait]
impl BoundedCache for Pulled {
    async fn prune(&self, now: Timestamp, cancel: &CancellationToken) -> Result<Option<String>, RuntimeError> {
        self.tart.prune_cache(self.max_gb, self.max_age_days, now, cancel).await
    }
}

impl ThisMachine {
    pub(super) fn tart(&self, os: HostOs, settings: TartSettings) -> TartRuntime {
        let services = TartServices {
            common: self.services(),
            launcher: Arc::clone(&self.launcher),
        };
        let runtime = TartRuntime::new(settings, self.naming.clone(), Host { os, ..self.host() }, services);
        runtime.with_swaps(self.swaps.clone())
    }

    /// Without a config.
    fn usual_tart(&self) -> TartSettings {
        TartSettings {
            tart_home: self.environment.get("TART_HOME").map(PathBuf::from),
            // The folder of `Paths::state`.
            ..TartSettings::new(self.support.join("state"))
        }
    }

    pub(super) fn tart_settings(&self, config: &Config) -> TartSettings {
        let (guest, vm, usual) = (&config.guest, &config.vm, self.usual_tart());
        TartSettings {
            binary: guest.tart_path.as_ref().map(PathBuf::from),
            softnet: guest.softnet,
            cpus: size(vm.cpu),
            memory_gb: size(vm.memory_gb),
            disk_gb: vm.disk_gb.map(size),
            boot_timeout: Duration::from_secs(u64::try_from(guest.boot_timeout).unwrap_or(0)),
            tart_home: config.storage.tart_home.as_ref().map(PathBuf::from).or(usual.tart_home),
            toolchain_cache: config.storage.toolchain_cache_path.as_ref().map(PathBuf::from),
            state: usual.state,
        }
    }

    /// Runs the VMs that `config` describes on a machine with `os`. `None` when that is no Mac.
    #[must_use]
    pub fn vms_on(&self, os: HostOs, config: &Config) -> Option<Arc<dyn VmPhases>> {
        (os == HostOs::MacOs).then(|| -> Arc<dyn VmPhases> {
            let settings = self.tart_settings(config);
            let program = settings.binary.clone();
            Arc::new(self.tart_with_outside(self.tart(os, settings), config, program))
        })
    }

    /// What Tart pulled on a machine with `os`. `None` when that is no Mac, or `tart_cache:` in `config` has no bound.
    #[must_use]
    pub fn pulled_on(&self, os: HostOs, config: &Config) -> Option<Arc<dyn BoundedCache>> {
        (os == HostOs::MacOs && config.tart_cache.is_bounded()).then(|| -> Arc<dyn BoundedCache> {
            Arc::new(Pulled {
                tart: self.tart(os, self.tart_settings(config)),
                max_gb: size(config.tart_cache.max_gb),
                max_age_days: size(config.tart_cache.max_age_days),
            })
        })
    }

    /// Makes images for the VMs that `config` describes. `None` when this is no Mac.
    pub(super) fn vm_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<TartImages> {
        let settings = config.map_or_else(|| self.usual_tart(), |config| self.tart_settings(config));
        let os = self.facts.os;
        let runtime = (os == HostOs::MacOs).then(|| Arc::new(self.tart(os, settings)));
        runtime.map(|runtime| TartImages::new(runtime, self.services(), self.workbench(baked)))
    }

    /// Looks at Tart for the doctor, on a machine with `facts`. `None` when that is no Mac, or `config` has no use for it.
    pub async fn tart_findings(&self, facts: &HostFacts, config: Option<&Config>) -> Option<TartFindings> {
        if facts.os != HostOs::MacOs || config.is_some_and(|config| !config.uses_tart()) {
            return None;
        }
        let settings = TartSettings {
            // Whether it is there is told apart from whether Tart works.
            softnet: false,
            ..config.map_or_else(|| self.usual_tart(), |config| self.tart_settings(config))
        };
        let runtime = self.tart(facts.os, settings);
        let health = runtime.health().await;
        let image = config.map_or(DEFAULT_IMAGE, |config| config.image.name.as_str());
        let named: Vec<_> = config.iter().flat_map(|config| &config.images).collect();
        let base = config.and_then(|config| config.image.base_image.as_deref());
        let used = named.iter().map(|image| image.name.as_str()).chain([image]);
        let all: Vec<_> = used.chain(base).collect();
        let missing = if health.is_ready() {
            Some(runtime.missing_images(&all).await.map_err(|error| error.to_string()))
        } else {
            None
        };
        let place = |image: &str, missing: &[&str]| place_of(image, !missing.contains(&image));
        let known = missing.as_ref().and_then(|missing| missing.as_ref().ok());
        let base = base.zip(known).map(|(base, missing)| place(base, missing));
        let known = known.into_iter();
        let named = known.flat_map(|missing| {
            named
                .iter()
                .map(|image| (image.name.clone(), place(&image.name, missing)))
        });
        let named = named.collect();
        let image = missing.map(|missing| missing.map(|missing| place(image, &missing)));
        Some(TartFindings {
            program: runtime.binary(),
            health,
            blocked: tart_blocked(facts),
            has_softnet: runtime.softnet().is_some(),
            image,
            base,
            named,
            overlaps: runtime.network_overlaps(),
        })
    }
}

fn place_of(image: &str, is_here: bool) -> TartImage {
    if is_here {
        TartImage::Local
    } else if image.contains('/') {
        TartImage::Registry
    } else {
        TartImage::Missing
    }
}
