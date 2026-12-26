//! The runtimes of this machine, for a benchmark.

use std::sync::Arc;

use kinhin_config::{Config, Docker, LINUX_IMAGE};
use kinhin_core::host::{HostResources, chip};
use kinhin_domain::{LinuxPlatform, Runtime, VmPhases};
use kinhin_features::bench::{Bench, Guests, Reports, SharedFleet};

use crate::{Outside, SetupError, Workshop};

/// Those that the fleet uses too, with what the config gives its runners.
struct GuestsHere {
    outside: Arc<dyn Outside>,
    config: Config,
}

/// The Docker that is `configured`, or the usual one for a machine that is `native`. It runs `platform`, if that says one.
pub(super) fn docker(configured: Option<Docker>, native: LinuxPlatform, platform: Option<LinuxPlatform>) -> Docker {
    let mut docker = configured.unwrap_or_else(|| Docker::new(LINUX_IMAGE.to_owned(), native));
    docker.platform = platform.map_or(docker.platform, Into::into);
    docker
}

impl Guests for GuestsHere {
    fn docker(&self, platform: Option<LinuxPlatform>) -> Arc<dyn Runtime> {
        let native = LinuxPlatform::native(self.resources().arch);
        let docker = docker(self.config.docker.clone(), native, platform);
        // How much a step outside its container leaves free. A benchmark has no such steps.
        self.outside.runtime(&docker, 0)
    }

    fn apple(&self) -> Option<Arc<dyn Runtime>> {
        self.outside.apple_runtime(&self.config)
    }

    fn tart(&self) -> Option<Arc<dyn VmPhases>> {
        self.outside.tart_runtime(&self.config)
    }

    fn resources(&self) -> HostResources {
        self.outside.resources()
    }
}

impl Workshop {
    /// Runs benchmarks here with what `config` says. `fleet` is the one that shares the machine, if there is one.
    ///
    /// # Errors
    /// When this machine cannot do what the config asks for.
    pub fn bench(&self, config: Config, fleet: Option<Arc<dyn SharedFleet>>) -> Result<Bench, SetupError> {
        let settings = self.fleet_settings(&config, &self.outside.resources())?;
        Ok(Bench {
            guests: Arc::new(GuestsHere {
                outside: Arc::clone(&self.outside),
                config: config.clone(),
            }),
            config,
            fleet,
            host_sandbox: settings.host_sandbox(),
            video: self.video_runner(),
            video_image: self.video_image(),
            reports: self.bench_reports(),
            folder: self.paths.support().join("bench"),
            lock: self.paths.state().join("bench.lock"),
            os: Arc::clone(&self.os),
            facts: self.host,
            chip,
            home: self.home.clone(),
            path: self.credentials.environment.value("PATH").map(Into::into),
            clock: Arc::clone(&self.clock),
            log: self.log.clone(),
            redactor: Arc::clone(&self.redactor),
            naming: self.naming.clone(),
            version: env!("CARGO_PKG_VERSION").to_owned(),
        })
    }

    /// The reports of all benchmarks here, of the Swift product too.
    #[must_use]
    pub fn bench_reports(&self) -> Reports {
        let folder = self.paths.support().join("bench");
        Reports::new(folder, Arc::clone(&self.os), self.log.clone())
    }
}
