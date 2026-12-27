//! The runners that stay outside their containers. Only a Linux host can hold one in with Docker.

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_config::Docker;
use kinhin_core::executable::find;
use kinhin_core::host;
use kinhin_domain::{ForgeId, RuntimeId, StepPairings};
use kinhin_outside::linux::control::{OutsideRunners, Patience};
use kinhin_outside::linux::links::{or_nowhere, own_link_directory};
use kinhin_outside::linux::running::InstalledRunners;
use kinhin_outside::linux::volume::{SystemMounts, VolumeTools};
use kinhin_outside::systemd::helper_environment;
use kinhin_runtimes::DockerRuntime;
use kinhin_runtimes::{HostAgent, OutsideRunning as _, OutsideSteps, agent_folder};

use super::ThisMachine;
use super::machine::size;

impl ThisMachine {
    /// `runtime` with them. Also where none is served: one that is there has to be found and removed.
    pub(super) fn with_outside(&self, runtime: DockerRuntime, docker: &Docker, reserve_disk_gb: u32) -> DockerRuntime {
        let pairings = &self.pairings;
        runtime.with_outside(OutsideSteps {
            runners: Arc::new(self.outside_runners()),
            is_served: pairings.serves_on(ForgeId::Bitbucket, RuntimeId::Docker, host::OS),
            disk_gb: docker.disk_gb.map(size),
            reserve_disk_gb,
        })
    }

    /// What this machine misses to start one, with the command that helps.
    pub(super) async fn outside_prerequisite(&self, _: RuntimeId) -> Option<String> {
        self.outside_runners().missing_prerequisite().await
    }

    fn outside_runners(&self) -> InstalledRunners {
        // What a helper has to know as this process does: how instances are named, and the pairings of a trial.
        let trials = StepPairings::TRIALS.map(|(_, name)| name);
        let switches: Vec<_> = trials.into_iter().chain(["KINHIN_INSTANCE_PREFIX"]).collect();
        let (os, path) = (Arc::clone(&self.os), self.path.clone());
        let docker = self.docker.clone();
        let find = move |name: &str| {
            let configured = docker.as_deref().filter(|_| name == "docker");
            find(&*os, name, configured, path.as_deref(), &[])
        };
        let runtime_directory = self.environment.get("XDG_RUNTIME_DIR").map(String::as_str);
        let systemctl = PathBuf::from("systemctl");
        let runners = OutsideRunners {
            base: self.support.join("outside-runners"),
            link_directory: or_nowhere(own_link_directory(runtime_directory), &self.log),
            naming: self.naming.clone(),
            cli: self.supervisor.to_string_lossy().into_owned(),
            systemd_run: find("systemd-run"),
            systemctl: find("systemctl").unwrap_or(systemctl),
            environment: helper_environment(self.environment.clone(), &switches),
            volume: VolumeTools::of_machine(&find),
            mounts: Arc::new(SystemMounts),
            commands: Arc::clone(&self.runner),
            os: Arc::clone(&self.os),
            log: self.log.clone(),
            redactor: Arc::clone(&self.redactor),
            patience: Patience::default(),
        };
        InstalledRunners {
            runners,
            find: Arc::new(find),
            program: agent_folder(&self.support, HostAgent::Bitbucket),
        }
    }
}
