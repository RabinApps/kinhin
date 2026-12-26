//! This machine as the daemon has it, in a folder of the test, and what an instance leaves on it.

use std::collections::BTreeMap;
use std::env;
use std::fs;
use std::io;
use std::os::unix::fs::PermissionsExt as _;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::Arc;
use std::time::{Duration, Instant};

use kinhin_config::Docker;
use kinhin_core::clock::SystemClock;
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::host;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_daemon::{HostAgentSource, Outside as _, RunnerFeeds, SwapGate, SystemLauncher, ThisMachine};
use kinhin_domain::{
    BuildKind, InstanceId, InstanceNaming, IsolationMode, IsolationPolicy, JobOrigin, LinuxPlatform, RepoRoute,
    Runtime, Secret, StepPairings,
};
use rustix::process::{Pid, Signal, kill_process, test_kill_process};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::server::Server;

/// `docker.disk_gb` here.
pub const DISK_GB: u32 = 2;
const BOOT_TIME: Duration = Duration::from_mins(1);
/// The runner's id at Bitbucket, and what proves that it is that one. Nothing real.
const BUNDLE: &str = "{0a1b2c3d-0000-4000-8000-000000000001}|{0a1b2c3d-0000-4000-8000-000000000002}|\
                      {0a1b2c3d-0000-4000-8000-000000000003}|a-client|not-a-real-secret";

/// The part of it that nobody but the runner may know.
pub const SECRET: &str = "not-a-real-secret";

pub fn variable(name: &str) -> String {
    env::var(name).unwrap_or_else(|_| panic!("scripts/rust/outside-test.sh sets {name}"))
}

/// Runs `docker`, which has to succeed.
pub fn docker(arguments: &[&str]) -> String {
    let done = Command::new("docker").args(arguments).output().unwrap();
    let errors = String::from_utf8_lossy(&done.stderr);
    assert!(done.status.success(), "docker {arguments:?}: {errors}");
    String::from_utf8(done.stdout).unwrap()
}

/// Waits for what another process does.
pub async fn eventually(what: &str, is_so: impl Fn() -> bool) {
    let start = Instant::now();
    while !is_so() {
        assert!(start.elapsed() < Duration::from_mins(1), "{what} does not come");
        sleep(Duration::from_millis(50)).await;
    }
}

pub struct Machine {
    support: PathBuf,
    prefix: String,
    naming: InstanceNaming,
    pub server: Server,
}

impl Machine {
    pub async fn new(name: &str) -> Self {
        let support = PathBuf::from(variable("KINHIN_OUTSIDE_FOLDER")).join(name);
        let java = support.join("host-runner/bitbucket-runner/jdk/bin/java");
        fs::create_dir_all(java.parent().unwrap()).unwrap();
        fs::write(&java, include_str!("java")).unwrap();
        fs::set_permissions(&java, fs::Permissions::from_mode(0o755)).unwrap();
        let prefix = format!("{}{name}-", variable("KINHIN_OUTSIDE_PREFIX"));
        Self {
            support,
            naming: InstanceNaming::resolve(Some(&prefix), BuildKind::Debug).unwrap(),
            prefix,
            server: Server::start(variable("KINHIN_OUTSIDE_PORT").parse().unwrap()).await,
        }
    }

    /// The folder of kinhin.
    pub fn support(&self) -> &Path {
        &self.support
    }

    /// The program of the runner.
    pub fn java(&self) -> PathBuf {
        self.support.join("host-runner/bitbucket-runner/jdk/bin/java")
    }

    /// The folder of an instance.
    pub fn folder(&self, id: &InstanceId) -> PathBuf {
        self.support.join("outside-runners").join(id.as_str())
    }

    /// What a new daemon with this folder makes of this machine.
    pub fn outside(&self) -> ThisMachine {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, writer) = Log::new(
            LogOptions::default(),
            redactor.clone(),
            clock.clone(),
            Box::new(io::stderr()),
        );
        std::thread::spawn(|| writer.run());
        let mut environment: BTreeMap<_, _> = env::vars().collect();
        environment.insert("KINHIN_INSTANCE_PREFIX".to_owned(), self.prefix.clone());
        environment.insert("KINHIN_TRIAL_BITBUCKET_DOCKER".to_owned(), "1".to_owned());
        ThisMachine {
            facts: host::facts(),
            support: self.support.clone(),
            home: self.support.clone(),
            path: env::var_os("PATH"),
            docker: None,
            pairings: StepPairings::served(BuildKind::Debug, |name| environment.get(name).cloned()),
            environment,
            runner: Arc::new(SystemRunner::new(Reach::Process)),
            launcher: Arc::new(SystemLauncher),
            supervisor: env!("CARGO_BIN_EXE_kinhin").into(),
            temporary_directory: env::temp_dir(),
            os: Arc::new(SystemOs),
            clock,
            log,
            redactor,
            naming: self.naming.clone(),
            agent_source: HostAgentSource::default(),
            runner_feeds: RunnerFeeds::default(),
            swaps: SwapGate::default(),
        }
    }

    pub fn runtime(&self) -> Arc<dyn Runtime> {
        let docker = Docker {
            image: variable("KINHIN_OUTSIDE_IMAGE"),
            base_image: None,
            cpus: 2,
            memory_gb: 2,
            disk_gb: Some(DISK_GB.into()),
            max_slots: 1,
            min_idle: 0,
            platform: if cfg!(target_arch = "aarch64") {
                LinuxPlatform::Arm64.into()
            } else {
                LinuxPlatform::Amd64.into()
            },
            fleet_labels: false,
            enabled: true,
            provision_script: None,
            toolchains: None,
            runtime_sandbox: None,
        };
        self.outside().runtime(&docker, 1)
    }

    /// Does what the fleet does for a strict Bitbucket job.
    pub async fn start(&self, runtime: &Arc<dyn Runtime>) -> InstanceId {
        let id = self.naming.instance_id(&format!("{}0a1b2c", self.prefix)).unwrap();
        let mut route = RepoRoute::new("team/project", "", true, BOOT_TIME);
        route.outside_runner = true;
        route.isolation = IsolationPolicy::new(IsolationMode::Strict, true, JobOrigin::Trusted);
        let cancel = CancellationToken::new();
        runtime.provision(&id, &route, &cancel).await.unwrap();
        self.exec(runtime, &id, &format!("{id}\n{BUNDLE}\n")).await;
        id
    }

    pub async fn exec(&self, runtime: &Arc<dyn Runtime>, id: &InstanceId, script: &str) -> String {
        let (script, cancel) = (Secret::new(script.to_owned()), CancellationToken::new());
        let result = runtime.exec_registration(id, None, script, BOOT_TIME, &cancel).await;
        result.unwrap().stdout
    }

    /// The containers of the instances here.
    pub fn containers(&self) -> Vec<String> {
        let filter = format!("name=^{}", self.prefix);
        let listed = Command::new("docker")
            .args(["ps", "--all", "--format", "{{.Names}}", "--filter", &filter])
            .output()
            .unwrap();
        String::from_utf8(listed.stdout)
            .unwrap()
            .lines()
            .map(str::to_owned)
            .collect()
    }

    /// What is mounted in the folder of the test.
    pub fn mounts(&self) -> Vec<String> {
        let table = fs::read_to_string("/proc/self/mountinfo").unwrap();
        let places = table.lines().map(|line| line.split(' ').nth(4).unwrap().to_owned());
        places
            .filter(|place| place.starts_with(self.support.to_str().unwrap()))
            .collect()
    }

    /// The command lines of the processes that work in the folder of the test.
    fn processes(&self) -> Vec<String> {
        let commands = fs::read_dir("/proc").unwrap().filter_map(|entry| {
            // One can end in between.
            let command = fs::read(entry.ok()?.path().join("cmdline")).ok()?;
            Some(String::from_utf8_lossy(&command).replace('\0', " "))
        });
        commands
            .filter(|command| command.contains(self.support.to_str().unwrap()))
            .collect()
    }

    /// The most memory that the helper ever had, in KB.
    pub fn peak_memory(&self, id: &InstanceId) -> u64 {
        let status = fs::read_to_string(format!("/proc/{}/status", self.helper(id))).unwrap();
        let line = status.lines().find_map(|line| line.strip_prefix("VmHWM:"));
        line.unwrap().trim().trim_end_matches(" kB").parse().unwrap()
    }

    /// The bytes of all logs of the instance, those before included.
    pub fn size_of_logs(&self, id: &InstanceId) -> u64 {
        let folder = self.folder(id);
        let folders = [folder.join(id.as_str()), folder];
        let entries = folders.iter().flat_map(|folder| fs::read_dir(folder).unwrap());
        let logs = entries.map(|entry| entry.unwrap()).filter(|entry| {
            let name = entry.file_name();
            name.to_string_lossy().contains(".log")
        });
        logs.map(|log| log.metadata().unwrap().len()).sum()
    }

    /// Best-effort removal, for a test that ended early: kills the helper's process group and removes the containers, so
    /// nothing is left to answer the shared port when the next test runs.
    pub fn force_teardown(&self, id: &InstanceId) {
        let stopped = self.folder(id).join("stopped");
        let _ = fs::write(&stopped, "");
        if let Ok(state) = fs::read(self.folder(id).join("state.json"))
            && let Ok(state) = serde_json::from_slice::<serde_json::Value>(&state)
            && let Some(pid) = state["helper"]["pid"].as_i64()
            && let Ok(pid) = i32::try_from(pid)
            && let Some(pid) = rustix::process::Pid::from_raw(pid)
        {
            // The helper leads its own session; its whole group goes.
            let _ = rustix::process::kill_process_group(pid, rustix::process::Signal::KILL);
        }
        let filter = format!("name=^{}", self.prefix);
        let listed = Command::new("docker")
            .args(["ps", "--all", "--quiet", "--filter", &filter])
            .output();
        if let Ok(listed) = listed {
            for container in String::from_utf8_lossy(&listed.stdout).split_whitespace() {
                let _ = Command::new("docker").args(["rm", "--force", container]).output();
            }
        }
    }

    pub fn helper(&self, id: &InstanceId) -> Pid {
        let state = self
            .support
            .join("outside-runners")
            .join(id.as_str())
            .join("state.json");
        let state: serde_json::Value = serde_json::from_slice(&fs::read(state).unwrap()).unwrap();
        Pid::from_raw(state["helper"]["pid"].as_i64().unwrap().try_into().unwrap()).unwrap()
    }

    /// The control group of the helper: that of a unit where a systemd of the user's started it.
    pub fn group_of_helper(&self, id: &InstanceId) -> String {
        let groups = fs::read_to_string(format!("/proc/{}/cgroup", self.helper(id))).unwrap();
        let own = groups.lines().find_map(|line| line.strip_prefix("0::"));
        own.unwrap_or_default().to_owned()
    }

    /// Whether the script started a systemd of this user's.
    pub fn has_systemd() -> bool {
        env::var_os("KINHIN_OUTSIDE_SYSTEMD").is_some()
    }

    pub fn is_helper_alive(&self, id: &InstanceId) -> bool {
        test_kill_process(self.helper(id)).is_ok()
    }

    pub fn kill_helper(&self, id: &InstanceId) {
        kill_process(self.helper(id), Signal::KILL).unwrap();
    }

    /// Where this machine has the file `name` of the folders of the step that runs.
    pub fn file_of_step(&self, id: &InstanceId, name: &str) -> PathBuf {
        let runner = "0a1b2c3d-0000-4000-8000-000000000003";
        let folder = self.support.join("outside-runners").join(id.as_str());
        folder.join("disk/work").join(runner).join(name)
    }

    /// The logs of the helper and the runner, for a test that fails.
    pub fn logs(&self, id: &InstanceId) -> String {
        let folder = self.support.join("outside-runners").join(id.as_str());
        let logs = [folder.join("helper.log"), folder.join(id.as_str()).join("runner.log")];
        logs.map(|log| fs::read_to_string(log).unwrap_or_default()).join("\n")
    }

    pub fn assert_nothing_is_left(&self) {
        assert_eq!(self.containers(), [""; 0]);
        assert_eq!(self.mounts(), [""; 0]);
        assert_eq!(self.processes(), [""; 0]);
        let folders = fs::read_dir(self.support.join("outside-runners")).unwrap();
        assert_eq!(folders.count(), 0);
    }
}
