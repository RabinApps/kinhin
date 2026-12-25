//! One host: a folder, a repository and the daemons that run there.

use std::fs;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::time::{Duration, Instant};

use kinhin_daemon::Client;
use kinhin_schema::rpc::{FleetStatus, VmPhase};
use rustix::process::{Pid, Signal, kill_process};
use tempfile::TempDir;
use tokio::process::{Child, Command};
use tokio::sync::{RwLock, RwLockReadGuard, RwLockWriteGuard};
use tokio::time::{sleep, timeout};

use crate::docker::{FlakyDocker, containers, docker, run};
use crate::server::{Job, Repository, variable};

const LIMIT: Duration = Duration::from_mins(2);

/// Whoever stops the server has it alone.
static SERVER: RwLock<()> = RwLock::const_new(());

enum Turn {
    Shared(#[allow(dead_code, reason = "held until the host is dropped")] RwLockReadGuard<'static, ()>),
    Alone(#[allow(dead_code, reason = "held until the host is dropped")] RwLockWriteGuard<'static, ()>),
}

pub struct TestHost {
    name: &'static str,
    began: Instant,
    pub repository: Repository,
    /// What the names of its containers start with.
    prefix: String,
    support: PathBuf,
    /// kinhin's command.
    program: PathBuf,
    pub docker: FlakyDocker,
    _folder: TempDir,
    _turn: Turn,
}

impl TestHost {
    /// A host for the scenario `name` (letters only) that runs at most `runners` jobs at once.
    pub async fn new(name: &'static str, runners: usize) -> Self {
        let turn = Turn::Shared(SERVER.read().await);
        Self::make(name, runners, turn)
    }

    /// The same, while no other scenario uses the server.
    pub async fn alone(name: &'static str, runners: usize) -> Self {
        let turn = Turn::Alone(SERVER.write().await);
        Self::make(name, runners, turn)
    }

    fn make(name: &'static str, runners: usize, turn: Turn) -> Self {
        let folder = TempDir::new_in(variable("KINHIN_LIVE_FOLDER")).unwrap();
        let host = Self {
            name,
            began: Instant::now(),
            repository: Repository::create(name),
            prefix: format!("{}{name}-", variable("KINHIN_LIVE_PREFIX")),
            support: folder.path().join("support"),
            program: env!("CARGO_BIN_EXE_kinhin").into(),
            docker: FlakyDocker::new(folder.path()),
            _folder: folder,
            _turn: turn,
        };
        fs::create_dir(&host.support).unwrap();
        fs::create_dir(host.support.with_file_name("home")).unwrap();
        host.configure(&variable("KINHIN_LIVE_URL"), "shared", runners);
        host
    }

    /// The same, with every job on this machine itself.
    pub async fn on_machine(name: &'static str) -> Self {
        let host = Self::new(name, 1).await;
        host.configure_machine("shared", ", isolation: none");
        let agent = host.agents().join("gitea-runner");
        fs::create_dir(host.agents()).unwrap();
        // `copy` keeps the mode.
        fs::copy(variable("KINHIN_LIVE_HOST_RUNNER"), agent).unwrap();
        host
    }

    /// Sends every job to this machine itself, for a fleet with `isolation` and a route with `settings`.
    pub fn configure_machine(&self, isolation: &str, settings: &str) {
        self.route_to_machine(isolation, ", isolation: shared", &self.repository.scope, settings);
    }

    /// Sends the jobs of `workflow` to this machine itself, in an account that is strict for all others.
    pub fn configure_strict_machine(&self, workflow: &str) {
        let pattern = format!("{}@{workflow}", self.repository.scope);
        self.route_to_machine("strict", "", &pattern, ", isolation: none");
    }

    fn route_to_machine(&self, isolation: &str, account: &str, pattern: &str, settings: &str) {
        let routes = format!(", routes: [{{pattern: '{pattern}', runtime: host, consent: true{settings}}}]");
        self.write_config(&variable("KINHIN_LIVE_URL"), isolation, 1, account, &routes);
    }

    pub fn configure(&self, url: &str, isolation: &str, runners: usize) {
        self.write_config(url, isolation, runners, "", "");
    }

    fn write_config(&self, url: &str, isolation: &str, runners: usize, account: &str, routes: &str) {
        let config = format!(
            "accounts: [{{name: live, forge: {forge}, scope: {scope}, instance: '{url}', allow_insecure_http: true{account}}}]
docker: {{image: {image}, cpus: 1, memory_gb: 1}}
image_updates: {{mode: off}}
runtimes: {{default: docker, tart: {{enabled: false}}{routes}}}
reserve: {{cpu: 0, memory_gb: 0, disk_gb: 0}}
disk_gb: 1
isolation: {isolation}
max_runners: {runners}
poll_interval: 10
",
            forge = self.repository.forge(),
            scope = self.repository.scope,
            image = variable("KINHIN_LIVE_IMAGE"),
        );
        fs::write(self.support.join("config.yaml"), config).unwrap();
    }

    /// Adds `lines` to the config.
    pub fn add_config(&self, lines: &str) {
        let path = self.support.join("config.yaml");
        let config = fs::read_to_string(&path).unwrap();
        fs::write(path, config + lines).unwrap();
    }

    /// Has kinhin run from the folder of its version, as the install script does. Returns the folder of all versions.
    pub fn install(&mut self) -> PathBuf {
        let versions = self.support.with_file_name("kinhin").join("versions");
        let program = versions.join("1/kinhin");
        fs::create_dir_all(versions.join("1")).unwrap();
        fs::copy(&self.program, &program).unwrap();
        self.program = program;
        versions
    }

    pub fn support(&self) -> &Path {
        &self.support
    }

    pub fn say(&self, text: &str) {
        println!("{:>8} {:>4.0?} {text}", self.name, self.began.elapsed());
    }

    pub fn containers(&self) -> Vec<String> {
        containers(&self.prefix)
    }

    fn agents(&self) -> PathBuf {
        self.support.join("host-runner")
    }

    /// The folders of the instances on this machine itself.
    pub fn folders(&self) -> Vec<String> {
        let folders = fs::read_dir(self.support.join("host-instances"));
        let names = folders.into_iter().flatten();
        let names = names.map(|folder| folder.unwrap().file_name().into_string().unwrap());
        names.collect()
    }

    /// What there is of all instances.
    fn places(&self) -> Vec<String> {
        [self.containers(), self.folders()].concat()
    }

    fn command(&self, arguments: &[&str]) -> Command {
        let mut command = Command::new(&self.program);
        for (name, _) in std::env::vars_os() {
            let name = name.to_string_lossy();
            if name.starts_with("KINHIN_") || name.to_lowercase().ends_with("_proxy") {
                command.env_remove(name.as_ref());
            }
        }
        command
            .args(arguments)
            // Jobs on this machine itself and their runner write there.
            .env("HOME", self.support.with_file_name("home"))
            .env("KINHIN_DOCKER_PATH", self.docker.program())
            .env("KINHIN_SUPPORT_DIR", &self.support)
            .env("KINHIN_INSTANCE_PREFIX", &self.prefix)
            .env("KINHIN_TOKEN_STORE", "env")
            .env("KINHIN_TOKEN_LIVE", &self.repository.token)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .kill_on_drop(true);
        command
    }

    /// Starts a daemon and waits until it answers.
    pub async fn daemon(&self) -> Daemon {
        let daemon = Daemon(self.command(&["daemon"]).spawn().unwrap());
        let client = self.client();
        self.until("the daemon answers", async || client.is_alive().await).await;
        daemon
    }

    /// Has the daemon that runs try again with the config as it is now.
    pub async fn start(&self) {
        let start = self.command(&["start"]).status().await.unwrap();
        assert!(start.success(), "{}", self.log());
    }

    pub fn client(&self) -> Client {
        Client::new(self.support.join("daemon.sock"))
    }

    /// The state of the fleet. The daemon has to answer at once, whatever is broken around it.
    pub async fn status(&self) -> FleetStatus {
        let status = timeout(Duration::from_secs(5), self.client().status(false)).await;
        status.expect("the daemon answers at once").unwrap()
    }

    /// The names of the instances in `phase`.
    pub async fn instances(&self, phase: VmPhase) -> Vec<String> {
        let records = self.status().await.records.into_iter();
        let records = records.filter(|record| record.phase == phase);
        records.map(|record| record.id).collect()
    }

    /// Every alert, in one text.
    pub async fn alerts(&self) -> String {
        let alerts = self.status().await.alerts.unwrap_or_default();
        let alerts = alerts
            .into_iter()
            .map(|alert| format!("{}: {}\n", alert.source, alert.message));
        alerts.collect()
    }

    /// Asks again and again: there is no event for what others do.
    pub async fn until(&self, what: &str, is_so: impl AsyncFn() -> bool) {
        let wait = async {
            while !is_so().await {
                sleep(Duration::from_millis(500)).await;
            }
        };
        if timeout(LIMIT, wait).await.is_err() {
            let status = self.client().status(false).await;
            panic!(
                "{}: never: {what}\n{status:#?}\ninstances: {:?}\n{}",
                self.name,
                self.places(),
                self.log()
            );
        }
        self.say(what);
    }

    /// Queues the workflow `name`, whose only job has the same name, and waits until it runs. Returns its instance.
    pub async fn run_job(&self, name: &str) -> String {
        self.repository.dispatch(name);
        let is_running = async || {
            let is_running = self.repository.job(name).status == "in_progress";
            is_running && self.instances(VmPhase::Busy).await.len() == 1
        };
        self.until(&format!("job '{name}' runs"), is_running).await;
        let instance = self.instances(VmPhase::Busy).await.remove(0);
        assert_eq!(self.places(), std::slice::from_ref(&instance));
        instance
    }

    /// Waits until the job `name` has ended with `conclusion`.
    pub async fn until_ended(&self, name: &str, conclusion: &str) -> Job {
        let has_ended = async || self.repository.job(name).status == "completed";
        self.until(&format!("job '{name}' ended"), has_ended).await;
        let job = self.repository.job(name);
        self.say(&format!("  {} on {}", job.conclusion, job.runner));
        assert!(job.ended(conclusion), "{job:?}\n{}", self.log());
        job
    }

    /// Waits until no instance, container or runner is left.
    pub async fn until_empty(&self) {
        let is_empty = async || {
            // A server without a list keeps its runners, see `finish`.
            let has_none = !self.repository.lists_runners() || self.repository.runners() == Ok(Vec::new());
            self.places().is_empty() && has_none && self.status().await.records.is_empty()
        };
        let what = if self.repository.lists_runners() {
            "no instance, container or runner is left"
        } else {
            "no instance or container is left"
        };
        self.until(what, is_empty).await;
    }

    pub fn log(&self) -> String {
        fs::read_to_string(self.support.join("logs/kinhin.log")).unwrap_or_default()
    }

    /// Stops the fleet and the daemon, and checks that nothing is left and that no log shows the token.
    pub async fn finish(&self, daemon: Daemon) {
        self.stop(daemon).await;
        if !self.repository.lists_runners() {
            // Nobody can remove them: a server that learns to has to be treated as one that lists them.
            let refusal = self.repository.runners().unwrap_err();
            assert!(refusal.contains("404"), "{refusal}");
            let kept = self.repository.kept_runners();
            assert!(!kept.is_empty());
            self.say(&format!("the server cannot remove runners and keeps {}", kept.len()));
        }
    }

    /// The same for a fleet that must not have registered a single runner.
    pub async fn finish_without_runners(&self, daemon: Daemon) {
        self.stop(daemon).await;
        if !self.repository.lists_runners() {
            assert_eq!(self.repository.kept_runners(), Vec::<String>::new());
        }
    }

    async fn stop(&self, daemon: Daemon) {
        let stop = self.command(&["stop"]).status().await.unwrap();
        assert!(stop.success(), "{}", self.log());
        self.until_empty().await;
        assert_eq!(daemon.end(Signal::TERM).await, Some(0));
        assert!(!self.log().contains(&self.repository.token), "the log shows the token");
    }
}

impl Drop for TestHost {
    fn drop(&mut self) {
        for container in self.containers() {
            docker(&["rm", "--force", &container]);
        }
        // A runner on this machine itself outlives its daemon. What looks after it ends the rest.
        let _ = run("pkill", &["-KILL", "-f", self.agents().to_str().unwrap()]);
    }
}

/// A daemon that runs until it is told to end, or dropped.
pub struct Daemon(Child);

impl Daemon {
    pub fn signal(&self, signal: Signal) {
        let id = i32::try_from(self.0.id().unwrap()).unwrap();
        kill_process(Pid::from_raw(id).unwrap(), signal).unwrap();
    }

    /// The memory it has, in KB, and how many files it has open.
    pub fn size(&self) -> (u64, usize) {
        let id = self.0.id().unwrap().to_string();
        let memory = run("ps", &["-o", "rss=", "-p", &id]).unwrap();
        // Only Linux has the folder.
        let files = fs::read_dir(format!("/proc/{id}/fd")).map(Iterator::count);
        let files = files.unwrap_or_else(|_| run("lsof", &["-n", "-P", "-p", &id]).unwrap().lines().count());
        (memory.trim().parse().unwrap(), files)
    }

    /// Sends `signal` and returns the exit code, if there is one.
    pub async fn end(mut self, signal: Signal) -> Option<i32> {
        self.signal(signal);
        timeout(LIMIT, self.0.wait()).await.unwrap().unwrap().code()
    }
}
