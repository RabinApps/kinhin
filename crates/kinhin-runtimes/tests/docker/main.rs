//! The Docker runtime over a scripted `docker` command: `DockerRuntimeTests`, `DockerLifecycleTests` and their siblings in
//! Swift. `live.rs` runs it against a real daemon when asked to.
#![cfg(test)]

mod apple;
mod fake;
mod health;
mod hyperv;
mod lifecycle;
mod live;
mod networks;
mod outside;
mod registration;
mod step;
mod strict;
mod tart;
mod usage;
mod windows;
mod windows_live;

use std::io;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{
    ErrorCategory, HostOs, InstanceId, InstanceNaming, InstanceSize, IsolationMode, IsolationPolicy, JobOrigin,
    LinuxPlatform, RepoRoute, RuntimeError,
};
use kinhin_runtimes::{DockerRuntime, DockerSettings, Error, Host, Services};
use kinhin_testkit::os::FaultyOs;
use tempfile::TempDir;

use fake::FakeDocker;

/// A runtime over a [`FakeDocker`], on a machine of its own.
struct Bench {
    docker: Arc<FakeDocker>,
    /// The machine's files. The `docker` command is one of them, and so is what a test leaves behind.
    disk: TempDir,
    files: Arc<FaultyOs>,
    log: Log,
    services: Services,
    settings: DockerSettings,
    host: Host,
}

impl Bench {
    fn new(os: HostOs) -> Self {
        let disk = tempfile::tempdir().unwrap();
        let docker = Arc::new(FakeDocker::default());
        let files = Arc::new(FaultyOs::new());
        let services = services(docker.clone());
        let binary = disk.path().join("docker-cli");
        make_executable(&binary);
        Self {
            log: services.log.clone(),
            services,
            settings: DockerSettings {
                binary: Some(binary),
                ..DockerSettings::new("img", LinuxPlatform::Arm64)
            },
            host: Host {
                os,
                home: disk.path().join("home"),
                path: None,
                temporary_directory: disk.path().to_path_buf(),
                files: files.clone(),
                interfaces: || Ok(Vec::new()),
            },
            docker,
            disk,
            files,
        }
    }

    fn runtime(&self) -> DockerRuntime {
        DockerRuntime::new(
            self.settings.clone(),
            InstanceNaming::default(),
            self.host.clone(),
            self.services.clone(),
        )
    }

    /// What was logged, as `component: message`.
    fn logged(&self) -> Vec<String> {
        let entries = self.log.recent(100);
        entries
            .iter()
            .map(|entry| format!("{}: {}", entry.component, entry.message))
            .collect()
    }

    /// What is on the disk besides the `docker` command.
    fn leftovers(&self) -> Vec<PathBuf> {
        let entries = std::fs::read_dir(self.disk.path()).unwrap();
        let paths = entries.map(|entry| entry.unwrap().path());
        paths
            .filter(|path| Some(path) != self.settings.binary.as_ref())
            .collect()
    }
}

fn services(runner: Arc<dyn kinhin_core::command::CommandRunner>) -> Services {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    // The lines stay in memory, where the tests read them; nothing writes them out.
    let (log, _writer) = Log::new(
        LogOptions::default(),
        redactor.clone(),
        Arc::new(SystemClock::new()),
        Box::new(io::sink()),
    );
    Services { runner, redactor, log }
}

fn make_executable(path: &std::path::Path) {
    std::fs::write(path, "").unwrap();
    SystemOs.set_mode(path, 0o755).unwrap();
}

fn id(name: &str) -> InstanceId {
    InstanceNaming::default().instance_id(name).unwrap()
}

/// For a job that asked for 6 CPUs and 12 GB of memory.
fn sized(route: RepoRoute) -> RepoRoute {
    let size = InstanceSize { cpus: 6, memory_gb: 12 };
    RepoRoute {
        size: Some(size),
        ..route
    }
}

fn route(mode: IsolationMode) -> RepoRoute {
    RepoRoute {
        isolation: IsolationPolicy::new(mode, true, JobOrigin::Fork),
        ..RepoRoute::new("acme/web", "tahoe-base", true, Duration::from_secs(30))
    }
}

/// The error of this crate inside `error`.
fn provider(error: &RuntimeError) -> &Error {
    assert_eq!(error.category(), ErrorCategory::Runtime);
    let RuntimeError::Provider(provider) = error else {
        panic!("not a provider's error: {error}");
    };
    provider.downcast_ref().unwrap()
}
