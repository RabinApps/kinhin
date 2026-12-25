//! A user without a service, in a folder of their own.

use std::collections::BTreeMap;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::clock::{Clock, SystemClock};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::paths::{Paths, Platform, Surroundings};
use kinhin_core::redact::LogRedactor;
use kinhin_daemon::{Client, InstalledDaemon, ServiceError, ServiceHost, TartHome};
use kinhin_testkit::command::FakeRunner;
use kinhin_testkit::os::FaultyOs;
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use crate::daemon::Nobody;

pub const BINARY: &str = "/usr/local/bin/kinhin";

pub struct World {
    pub folder: TempDir,
    pub platform: Platform,
    pub os: Arc<FaultyOs>,
    pub runner: Arc<FakeRunner>,
    pub clock: Arc<dyn Clock>,
    pub log: Log,
    /// What a service on Windows reaches. Nobody listens at first.
    pub daemon: Client,
    pub environment: BTreeMap<String, String>,
    redactor: Arc<LogRedactor>,
}

impl World {
    pub fn new(platform: Platform) -> Self {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock: Arc<dyn Clock> = Arc::new(SystemClock::new());
        let (log, _) = Log::new(
            LogOptions::default(),
            redactor.clone(),
            clock.clone(),
            Box::new(io::sink()),
        );
        let os = Arc::new(FaultyOs::new());
        os.act_as(501);
        os.report_owner(501);
        Self {
            folder: tempfile::tempdir().unwrap(),
            platform,
            os,
            runner: Arc::new(FakeRunner::new()),
            clock,
            log,
            daemon: Client::over(Arc::new(Nobody)),
            environment: BTreeMap::new(),
            redactor,
        }
    }

    pub fn home(&self) -> PathBuf {
        self.folder.path().join("home")
    }

    pub fn paths(&self) -> Paths {
        let surroundings = Surroundings {
            home: self.home(),
            support_directory: Some(self.folder.path().join("support").into()),
            ..Surroundings::default()
        };
        Paths::new(self.platform, &surroundings)
    }

    pub fn host(&self) -> ServiceHost {
        ServiceHost {
            platform: self.platform,
            paths: self.paths(),
            home: self.home(),
            xdg_config_home: None,
            launch_agents: None,
            path: None,
            system_root: Some("windows".into()),
            environment: self.environment.clone(),
            task: None,
            daemon: self.daemon.clone(),
            os: self.os.clone(),
            clock: self.clock.clone(),
            runner: self.runner.clone(),
            log: self.log.clone(),
            redactor: self.redactor.clone(),
        }
    }

    pub fn service(&self) -> InstalledDaemon {
        InstalledDaemon::new(self.host())
    }

    /// The file of the service.
    pub fn file(&self) -> PathBuf {
        // In the same steps as the service, so that messages on Windows have the same separators.
        match self.platform {
            Platform::Windows => self.paths().support().join("daemon-service.json"),
            Platform::MacOs => self.home().join("Library/LaunchAgents").join("com.kinhin.daemon.plist"),
            Platform::Linux => self.home().join(".config").join("systemd/user").join("kinhin.service"),
        }
    }

    pub async fn install(&self, binary: &str, tart_home: TartHome) -> Result<(), ServiceError> {
        let cancel = CancellationToken::new();
        self.service().install(binary, tart_home, &cancel).await
    }

    pub async fn uninstall(&self) -> Result<(), ServiceError> {
        self.service().uninstall(&CancellationToken::new()).await
    }

    /// The arguments of the commands so far, one line each, without the program.
    pub fn commands(&self) -> Vec<String> {
        self.runner.calls().iter().map(|call| call[1..].join(" ")).collect()
    }

    pub fn logged(&self, text: &str) -> bool {
        self.log.recent(100).iter().any(|entry| entry.message.contains(text))
    }
}

pub fn write(file: &Path, text: &str) {
    std::fs::create_dir_all(file.parent().unwrap()).unwrap();
    std::fs::write(file, text).unwrap();
}
