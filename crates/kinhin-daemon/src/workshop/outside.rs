//! The runners that stay outside their guests. A Linux host can hold one in with Docker, and a Mac with Tart and Apple
//! containers.

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_config::{Config, Docker, Reserve};
use kinhin_core::executable::find;
use kinhin_core::host;
use kinhin_domain::{ForgeId, RuntimeId, StepEnvironmentKind, StepPairings};
use kinhin_outside::systemd::helper_environment;
use kinhin_outside::unix::control::{OutsideRunners, Patience};
use kinhin_outside::unix::here::Programs;
use kinhin_outside::unix::links::{or_nowhere, own_link_directory};
use kinhin_outside::unix::running::InstalledRunners;
use kinhin_runtimes::{
    AppleContainerRuntime, DockerRuntime, HostAgent, OutsideRunning as _, OutsideSteps, TartRuntime, agent_folder,
};

use super::ThisMachine;
use super::apple::of;
use super::machine::size;

impl ThisMachine {
    /// `runtime` with them. Also where none is served: one that is there has to be found and removed.
    pub(super) fn docker_with_outside(&self, runtime: DockerRuntime, docker: &Docker, reserve: u32) -> DockerRuntime {
        runtime.with_outside(self.outside_steps(StepEnvironmentKind::Docker, None, docker.disk_gb, reserve))
    }

    /// As [`docker_with_outside`](Self::docker_with_outside), for the VMs of `config`, whose `tart` is `program`.
    pub(super) fn tart_with_outside(
        &self,
        runtime: TartRuntime,
        config: &Config,
        program: Option<PathBuf>,
    ) -> TartRuntime {
        let reserve = size(config.reserve.disk_gb);
        runtime.with_outside(self.outside_steps(StepEnvironmentKind::TartVm, program, config.vm.disk_gb, reserve))
    }

    /// As [`docker_with_outside`](Self::docker_with_outside), for the containers of `config`.
    pub(super) fn apple_with_outside(
        &self,
        runtime: AppleContainerRuntime,
        config: Option<&Config>,
    ) -> AppleContainerRuntime {
        let reserve = size(
            config
                .map_or_else(Reserve::default, |config| config.reserve.clone())
                .disk_gb,
        );
        let disk = of(config).default_pool().disk_gb;
        runtime.with_outside(self.outside_steps(StepEnvironmentKind::AppleContainer, None, disk, reserve))
    }

    /// What this machine misses to start those whose steps run in `runtimes`, each with the command that helps. `tart` is
    /// where the config says that is.
    pub(super) async fn outside_prerequisites(
        &self,
        runtimes: &BTreeSet<RuntimeId>,
        tart: Option<&Path>,
    ) -> BTreeSet<String> {
        // Two runtimes of a Mac can miss the same.
        let mut missing = BTreeSet::new();
        let kinds = StepEnvironmentKind::ALL.iter();
        for kind in kinds.filter(|kind| runtimes.contains(&kind.runtime())) {
            let runners = self.outside_runners(*kind, tart.map(Path::to_owned));
            missing.extend(runners.missing_prerequisite().await);
        }
        missing
    }

    fn outside_steps(
        &self,
        kind: StepEnvironmentKind,
        tart: Option<PathBuf>,
        disk_gb: Option<i64>,
        reserve_disk_gb: u32,
    ) -> OutsideSteps {
        OutsideSteps {
            runners: Arc::new(self.outside_runners(kind, tart)),
            is_served: self.pairings.serves_on(ForgeId::Bitbucket, kind.runtime(), host::OS),
            disk_gb: disk_gb.map(size),
            reserve_disk_gb,
        }
    }

    fn outside_runners(&self, kind: StepEnvironmentKind, tart: Option<PathBuf>) -> InstalledRunners {
        // What a helper has to know as this process does: how instances are named, and the pairings of a trial.
        let trials = StepPairings::TRIALS.map(|(_, name)| name);
        let switches: Vec<_> = trials.into_iter().chain(["KINHIN_INSTANCE_PREFIX"]).collect();
        let (os, path) = (Arc::clone(&self.os), self.path.clone());
        let configured = [("docker", self.docker.clone()), ("tart", tart)];
        let find = move |name: &str| {
            let configured = configured.iter().find(|(program, _)| *program == name);
            let configured = configured.and_then(|(_, path)| path.as_deref());
            find(&*os, name, configured, path.as_deref(), &[])
        };
        let programs = Programs {
            find: Arc::new(find),
            commands: Arc::clone(&self.runner),
            kinhin: self.supervisor.clone(),
            // Only a helper runs a runner.
            user: String::new(),
            os: Arc::clone(&self.os),
            log: self.log.clone(),
        };
        let runtime_directory = self.environment.get("XDG_RUNTIME_DIR").map(String::as_str);
        let systemctl = PathBuf::from("systemctl");
        let runners = OutsideRunners {
            base: self.support.join("outside-runners"),
            link_directory: or_nowhere(own_link_directory(runtime_directory), &self.log),
            naming: self.naming.clone(),
            cli: self.supervisor.to_string_lossy().into_owned(),
            systemd_run: (programs.find)("systemd-run"),
            systemctl: (programs.find)("systemctl").unwrap_or(systemctl),
            environment: helper_environment(self.environment.clone(), &switches),
            disks: programs.disks(),
            reaper: programs.reaper(),
            commands: Arc::clone(&self.runner),
            os: Arc::clone(&self.os),
            log: self.log.clone(),
            redactor: Arc::clone(&self.redactor),
            patience: Patience::default(),
        };
        let program = agent_folder(&self.support, HostAgent::Bitbucket);
        let folder = program.clone();
        InstalledRunners {
            runners,
            kind,
            lacks: Arc::new(move || programs.lacks(kind, &folder)),
            program,
        }
    }
}
