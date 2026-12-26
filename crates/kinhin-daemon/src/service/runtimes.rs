//! Where jobs run on this machine, and how large its instances are, for the `runtimes` command.

use std::collections::BTreeMap;

use kinhin_config::{Config, Docker, LINUX_IMAGE, NewSize, resize};
use kinhin_core::host;
use kinhin_domain::{HostSandboxMode, LinuxPlatform, RuntimeHealth, RuntimeId};
use kinhin_features::workflow::route::Offer;
use kinhin_fleet::{PoolLabels, RuntimePlace};
use tokio::task::spawn_blocking;

use super::accounts::saved;
use crate::doctor;
pub use crate::doctor::Room;
use crate::workshop::{ChangeError, SetupError, WantedContainers};
use crate::{ConfigChange, Refusal, Workshop};

/// The runtimes of a config. `RuntimesPaneViewModel`
#[derive(Clone, Debug)]
pub struct RuntimesOverview {
    /// The config.
    pub config: Config,
    /// The runtimes that take jobs, in the order of their names.
    pub places: Vec<RuntimePlace>,
    /// Where a job runs that no route is about.
    pub default: RuntimeId,
    /// How each runtime does that this system can have, whether the config uses it or not. Empty without a look.
    pub health: BTreeMap<RuntimeId, RuntimeHealth>,
}

impl Workshop {
    /// How many instances of `config`'s default runtime the machine has room for, if it uses one.
    #[must_use]
    pub fn room(&self, config: &Config) -> Option<Room> {
        doctor::room(host::OS, config, &self.outside.resources())
    }

    /// Where jobs run with the config file as it is now. With `looks`, also whether each runtime works.
    ///
    /// # Errors
    /// When there is no config, it does not load, or this engine cannot serve it.
    pub async fn runtimes_overview(&self, looks: bool) -> Result<RuntimesOverview, SetupError> {
        let workshop = self.clone();
        let read = spawn_blocking(move || {
            let config = workshop.config()?;
            let settings = workshop.fleet_settings(&config, &workshop.outside.resources())?;
            Ok::<_, SetupError>((config, settings.places(), settings.default_runtime()))
        });
        let (config, places, default) = read.await??;
        let health = if looks {
            let has_host = places.iter().any(|place| place.runtime == RuntimeId::Host);
            self.health_of_runtimes(&config, has_host).await
        } else {
            BTreeMap::new()
        };
        Ok(RuntimesOverview {
            config,
            places,
            default,
            health,
        })
    }

    /// Where a job of `config` runs that no route is about, and what one can ask for to run on `runtime`: the labels of each
    /// pool there that takes jobs, the usual one first. The machine itself answers also when no route leads to it yet.
    ///
    /// # Errors
    /// When this engine cannot serve `config`.
    pub fn offers(&self, config: &Config, runtime: RuntimeId) -> Result<(RuntimeId, Vec<Offer>), SetupError> {
        let settings = self.fleet_settings(config, &self.outside.resources())?;
        let offers = settings.pool_labels(runtime).into_iter();
        let offer = |PoolLabels { labels, registered }| Offer { labels, registered };
        Ok((settings.default_runtime(), offers.map(offer).collect()))
    }

    async fn health_of_runtimes(&self, config: &Config, has_host: bool) -> BTreeMap<RuntimeId, RuntimeHealth> {
        let platform = LinuxPlatform::native(self.outside.resources().arch);
        let usual = Docker::new(LINUX_IMAGE.to_owned(), platform);
        let docker = config.docker.as_ref().unwrap_or(&usual);
        let host = async {
            // What a route asks for does not change whether there is an agent.
            let host = has_host.then(|| self.outside.host_runtime(HostSandboxMode::Unisolated))?;
            Some(host.health().await)
        };
        // One that nothing uses is looked at as if there were no config.
        let used = Some(config).filter(|config| config.uses_tart());
        let (docker, container, tart, hyperv, host) = tokio::join!(
            self.outside.examine_docker(Some(docker)),
            self.outside.examine_container(Some(config), WantedContainers::Any),
            self.outside.examine_tart(used),
            self.hyperv_health(Some(config)),
            host,
        );
        let found = [
            (RuntimeId::Docker, docker.health),
            (RuntimeId::AppleContainer, container.map(|found| found.health)),
            (RuntimeId::Tart, tart.map(|found| found.health)),
            (RuntimeId::HyperV, hyperv),
            (RuntimeId::Host, host),
        ];
        let known = found
            .into_iter()
            .filter_map(|(runtime, health)| Some((runtime, health?)));
        known.collect()
    }

    /// Gives the instances of `runtime` another size in the config file, or those of its container pool `pool`. Those that
    /// run keep theirs. A daemon that runs does not hear of it.
    ///
    /// # Errors
    /// When there is nothing of that name, the size is too small, or the file would not load with it. Nothing is changed
    /// then.
    pub async fn resize_instances(
        &self,
        runtime: RuntimeId,
        pool: Option<String>,
        size: NewSize,
    ) -> Result<(), Refusal> {
        let change = move |workshop: &Self| {
            // Before the text is read, so that a change in between is found.
            let revision = workshop.config_revision();
            let text = workshop.config_bytes().and_then(|bytes| workshop.config_text(bytes));
            let resized = text
                .map_err(ChangeError::from)
                .and_then(|text| resize(&text, runtime, pool.as_deref(), size).map_err(ChangeError::from));
            let changed = resized.and_then(|text| workshop.change_config(&revision, &ConfigChange::Text(text)));
            let outcome = changed.map_err(|error| Refusal::new(workshop.without_secrets(&error.to_string(), None)));
            outcome.and_then(|outcome| saved(&outcome))
        };
        self.away(change).await.flatten()
    }
}
