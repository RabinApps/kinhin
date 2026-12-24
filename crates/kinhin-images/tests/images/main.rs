//! Making, following and removing images over a scripted `docker` command. `live.rs` runs it against a real daemon when
//! asked to.
#![cfg(test)]

mod fake;
mod inventory;
mod live;
mod prepare;
mod store;
mod updates;

use std::collections::BTreeSet;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_config::Docker;
use kinhin_core::clock::SystemClock;
use kinhin_core::command::CommandRunner;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{ForgeId, HostOs, InstanceNaming, LinuxPlatform};
use kinhin_images::{BakedImages, BaseImage, DockerBake, DockerImages, RunnerFeeds};
use kinhin_runtimes::{DockerRuntime, DockerSettings, Host, Services};
use kinhin_testkit::os::FaultyOs;
use tempfile::TempDir;

use fake::FakeDocker;

/// Images over a [`FakeDocker`], on a machine of its own.
struct Bench {
    docker: Arc<FakeDocker>,
    disk: TempDir,
    files: Arc<FaultyOs>,
    log: Log,
    services: Services,
    feeds: RunnerFeeds,
    baked: BakedImages,
    images: DockerImages,
}

impl Bench {
    /// Nobody answers for the release feeds.
    fn new() -> Self {
        Self::with_feeds("http://127.0.0.1:1")
    }

    fn with_feeds(server: &str) -> Self {
        let docker = Arc::new(FakeDocker::default());
        let disk = tempfile::tempdir().unwrap();
        let binary = disk.path().join("docker-cli");
        std::fs::write(&binary, "").unwrap();
        SystemOs.set_mode(&binary, 0o755).unwrap();
        let files = Arc::new(FaultyOs::new());
        let services = services(docker.clone());
        let clock = Arc::new(SystemClock::new());
        let state = disk.path().join("state");
        let baked = BakedImages::new(&state, files.clone(), clock, services.log.clone());
        let feeds = RunnerFeeds {
            github: server.to_owned(),
            gitea: server.to_owned(),
            gitlab: server.to_owned(),
        };
        let images = images(&services, disk.path(), files.clone(), feeds.clone(), baked.clone());
        Self {
            log: services.log.clone(),
            services,
            docker,
            disk,
            files,
            feeds,
            baked,
            images,
        }
    }

    /// The same with other records.
    fn record_in(&mut self, baked: BakedImages) {
        let (home, files) = (self.disk.path(), self.files.clone());
        self.images = images(&self.services, home, files, self.feeds.clone(), baked.clone());
        self.baked = baked;
    }

    fn logged(&self) -> Vec<String> {
        let entries = self.log.recent(100);
        entries.iter().map(|entry| entry.message.clone()).collect()
    }
}

fn images(
    services: &Services,
    home: &Path,
    files: Arc<FaultyOs>,
    feeds: RunnerFeeds,
    baked: BakedImages,
) -> DockerImages {
    let docker = runtime(services.clone(), home.to_path_buf(), Some(home.join("docker-cli")));
    let clock = Arc::new(SystemClock::new());
    DockerImages::new(Arc::new(docker), files, home.to_path_buf(), clock, feeds, baked)
}

fn services(runner: Arc<dyn CommandRunner>) -> Services {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    let (log, _writer) = Log::new(
        LogOptions::default(),
        redactor.clone(),
        Arc::new(SystemClock::new()),
        Box::new(io::sink()),
    );
    Services { runner, redactor, log }
}

fn runtime(services: Services, home: PathBuf, binary: Option<PathBuf>) -> DockerRuntime {
    let settings = DockerSettings {
        binary,
        ..DockerSettings::new("ci", LinuxPlatform::Amd64)
    };
    let host = Host {
        os: HostOs::Linux,
        temporary_directory: home.clone(),
        path: std::env::var_os("PATH"),
        home,
        files: Arc::new(SystemOs),
        interfaces: || Ok(Vec::new()),
    };
    DockerRuntime::new(settings, InstanceNaming::default(), host, services)
}

fn bake() -> DockerBake {
    DockerBake {
        base: BaseImage::choose(&[]),
        target: "ci".to_owned(),
        platform: LinuxPlatform::Amd64,
        toolchains: None,
        provision_script: None,
        step_timeout: Duration::from_mins(30),
    }
}

fn gitea() -> BTreeSet<ForgeId> {
    BTreeSet::from([ForgeId::Gitea])
}

/// What `docker:` says about the image `ci`.
fn docker(base_image: Option<&str>) -> Docker {
    Docker {
        image: "ci".to_owned(),
        base_image: base_image.map(str::to_owned),
        cpus: 2,
        memory_gb: 4,
        disk_gb: None,
        max_slots: 1,
        min_idle: 0,
        platform: LinuxPlatform::Arm64,
        fleet_labels: false,
        enabled: true,
        provision_script: Some("~/provision.sh".to_owned()),
        toolchains: None,
        runtime_sandbox: None,
    }
}
