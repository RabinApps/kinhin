//! What the tests of benchmarks share.

use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};

use async_trait::async_trait;
use kinhin_config::{Config, Facts, Machine, ToolchainPlatform, load};
use kinhin_core::clock::Clock;
use kinhin_core::host::HostResources;
use kinhin_domain::bench::{
    BenchmarkOptions, BenchmarkOutcome as Outcome, BenchmarkReport, BenchmarkReportHost, BenchmarkReportSetup,
    BenchmarkSuiteResult, ToolchainBenchRow,
};
use kinhin_domain::{
    HostArch, HostFacts, HostOs, HostSandboxMode, InstanceNaming, LinuxPlatform, OsVersion, Runtime, RuntimeId,
    ShellResult, Timestamp, VmPhases,
};
use kinhin_testkit::command::FakeRunner;
use kinhin_testkit::os::FaultyOs;
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};
use tempfile::TempDir;
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::{Bench, BenchError, FleetLoad, Guests, Progress, Reports, SharedFleet, default_options};
use crate::tasks::samples::{log, redactor};
use crate::video::VideoRunner;

/// When every run of these tests begins.
const START: &str = "2027-01-15T09:00:00Z";
pub(super) const RUN_ID: &str = "bench-20270115-090000-a3f1";

fn start() -> Timestamp {
    Timestamp::parse_iso8601(START).unwrap()
}

pub(super) fn report(suites: Vec<BenchmarkSuiteResult>) -> BenchmarkReport {
    BenchmarkReport {
        finished_at: Timestamp::parse_iso8601("2027-01-15T09:01:30Z").unwrap().into(),
        host: BenchmarkReportHost {
            arm64: true,
            chip: "Chip".to_owned(),
            cores: 8,
            free_disk_gb: 100,
            memory_gb: 16,
            os: "macOS 26.1".to_owned(),
        },
        intensity: "quick".to_owned(),
        kinhin_version: "1.2.3".to_owned(),
        run_id: RUN_ID.to_owned(),
        setup: BenchmarkReportSetup {
            container_image: None,
            docker_image: None,
            image: "tahoe-base".to_owned(),
            runtimes: vec!["docker".to_owned()],
            softnet: false,
            vm_cpu: 4,
            vm_memory_gb: 8,
        },
        started_at: start().into(),
        suites,
    }
}

pub(super) fn suite(name: &str, status: Outcome) -> BenchmarkSuiteResult {
    BenchmarkSuiteResult {
        status,
        ..super::context::suite(name, RuntimeId::Docker)
    }
}

pub(super) fn row(tool: &str, status: Outcome) -> ToolchainBenchRow {
    ToolchainBenchRow {
        install_ms: None,
        installer: format!("mise {tool}"),
        note: None,
        platform: "linux".to_owned(),
        runtime: "docker".to_owned(),
        skip_reason: None,
        status,
        tool: tool.to_owned(),
        verify_ms: None,
        workload: None,
        workload_ms: None,
    }
}

pub(super) fn answer(exit_code: i32, stdout: &str) -> ShellResult {
    ShellResult {
        exit_code,
        stdout: stdout.to_owned(),
        stderr: String::new(),
    }
}

/// Goes with the time of tokio, which a test stops, and 10 ms further each time that somebody looks: so every step that does
/// not wait takes just that long.
struct TickingClock {
    start: Instant,
    looks: AtomicU32,
}

const TICK: Duration = Duration::from_millis(10);

impl Clock for TickingClock {
    fn wall(&self) -> SystemTime {
        SystemTime::UNIX_EPOCH + Duration::from_secs_f64(start().unix_seconds()) + self.start.elapsed()
    }

    fn awake(&self) -> Duration {
        self.elapsed()
    }

    fn elapsed(&self) -> Duration {
        self.start.elapsed() + TICK * self.looks.fetch_add(1, Ordering::Relaxed)
    }
}

/// The runtimes of a machine that has all of them, or of one that is no Mac.
#[derive(Clone)]
pub(super) struct Fakes {
    pub(super) is_mac: bool,
    pub(super) docker: Arc<FakeRuntime>,
    pub(super) apple: Arc<FakeRuntime>,
    pub(super) tart: Arc<FakeRuntime>,
    pub(super) free_disk_gb: u32,
}

impl Guests for Fakes {
    fn docker(&self, _: Option<LinuxPlatform>) -> Arc<dyn Runtime> {
        self.docker.clone()
    }

    fn apple(&self) -> Option<Arc<dyn Runtime>> {
        let apple: Arc<dyn Runtime> = self.apple.clone();
        self.is_mac.then_some(apple)
    }

    fn tart(&self) -> Option<Arc<dyn VmPhases>> {
        let tart: Arc<dyn VmPhases> = self.tart.clone();
        self.is_mac.then_some(tart)
    }

    fn resources(&self) -> HostResources {
        HostResources {
            logical_cores: 8,
            memory_gb: 16,
            free_disk_gb: self.free_disk_gb,
            arch: HostArch::Arm64,
        }
    }
}

/// A fleet that does what it is told, or cannot be reached.
#[derive(Default)]
pub(super) struct FakeFleet {
    pub(super) load: Mutex<FleetLoad>,
    /// How many more times it says that it is busy.
    pub(super) busy: AtomicU32,
    pub(super) asked: Mutex<Vec<bool>>,
    pub(super) refuses_load: AtomicBool,
    /// Refuses to pause (`Some(true)`) or to go on.
    pub(super) refuses: Mutex<Option<bool>>,
}

#[async_trait]
impl SharedFleet for FakeFleet {
    async fn load(&self) -> Result<FleetLoad, String> {
        if self.refuses_load.load(Ordering::Relaxed) {
            return Err("no answer".to_owned());
        }
        let mut load = *self.load.lock().unwrap();
        let busy = self.busy.load(Ordering::Relaxed);
        self.busy.store(busy.saturating_sub(1), Ordering::Relaxed);
        load.busy = usize::from(busy > 0);
        Ok(load)
    }

    async fn set_paused(&self, paused: bool) -> Result<(), String> {
        self.asked.lock().unwrap().push(paused);
        if *self.refuses.lock().unwrap() == Some(paused) {
            return Err("not now".to_owned());
        }
        self.load.lock().unwrap().paused = paused;
        Ok(())
    }
}

/// A machine to measure.
pub(super) struct Rig {
    pub(super) disk: TempDir,
    pub(super) os: Arc<FaultyOs>,
    pub(super) commands: Arc<FakeRunner>,
    pub(super) guests: Fakes,
    pub(super) bench: Bench,
    pub(super) options: BenchmarkOptions,
    pub(super) lines: Arc<Mutex<Vec<String>>>,
    pub(super) cancel: CancellationToken,
}

impl Rig {
    /// A Mac with every runtime, whose VMs run macOS, or a machine with Linux.
    pub(super) fn new(is_mac: bool) -> Self {
        let disk = tempfile::tempdir().unwrap();
        let (os, commands) = (Arc::new(FaultyOs::new()), Arc::new(FakeRunner::new()));
        let guests = Fakes {
            is_mac,
            docker: Arc::new(FakeRuntime::new(RuntimeId::Docker)),
            apple: Arc::new(FakeRuntime::new(RuntimeId::AppleContainer)),
            tart: Arc::new(FakeRuntime::new(RuntimeId::Tart)),
            free_disk_gb: 500,
        };
        guests
            .tart
            .respond_to(super::scripts::apart_from_input("uname -s"), answer(0, "Darwin\n"));
        let folder = disk.path().join("bench");
        let redactor = redactor();
        let log = log(&redactor);
        let facts = HostFacts {
            os: if is_mac { HostOs::MacOs } else { HostOs::Linux },
            arch: HostArch::Arm64,
            memory_gb: 16,
            os_version: OsVersion {
                major: 26,
                minor: 1,
                patch: 0,
            },
        };
        let bench = Bench {
            config: config("docker: {image: kinhin-ci-linux}", facts),
            guests: Arc::new(guests.clone()),
            fleet: None,
            host_sandbox: HostSandboxMode::Unisolated,
            video: VideoRunner {
                commands: commands.clone(),
                find: Arc::new(|name| Some(PathBuf::from("/bin").join(name))),
                cpus: 4,
            },
            video_image: "video:1".to_owned(),
            reports: Reports::new(folder.clone(), os.clone(), log.clone()),
            folder,
            lock: disk.path().join("state").join("bench.lock"),
            os: os.clone(),
            facts,
            chip: || "Chip".to_owned(),
            home: disk.path().to_path_buf(),
            path: None,
            clock: Arc::new(TickingClock {
                start: Instant::now(),
                looks: AtomicU32::new(0),
            }),
            log,
            redactor,
            naming: InstanceNaming::default(),
            version: "1.2.3".to_owned(),
        };
        Self {
            disk,
            os,
            commands,
            guests,
            bench,
            options: BenchmarkOptions {
                confirmed: true,
                ..default_options()
            },
            lines: Arc::default(),
            cancel: CancellationToken::new(),
        }
    }

    /// Measures only `suites` on `runtimes`.
    pub(super) fn only(mut self, suites: &[&str], runtimes: &[RuntimeId]) -> Self {
        self.options.suites = suites.iter().map(|suite| (*suite).to_owned().into()).collect();
        let named = runtimes.iter().map(|runtime| runtime.as_str().to_owned().into());
        self.options.runtimes = Some(named.collect());
        self
    }

    pub(super) fn thorough(mut self) -> Self {
        self.options.intensity = "thorough".to_owned().into();
        self
    }

    pub(super) fn with_fleet(&mut self, load: FleetLoad) -> Arc<FakeFleet> {
        let fleet = Arc::new(FakeFleet {
            load: Mutex::new(load),
            busy: AtomicU32::new(u32::try_from(load.busy).unwrap()),
            ..FakeFleet::default()
        });
        self.bench.fleet = Some(fleet.clone());
        fleet
    }

    pub(super) async fn run(&self) -> Result<BenchmarkReport, BenchError> {
        let lines = Arc::clone(&self.lines);
        let progress = Progress::told(move |line| lines.lock().unwrap().push(line.to_owned()));
        self.bench.run(RUN_ID, &self.options, &progress, &self.cancel).await
    }

    /// The first suite of a run.
    pub(super) async fn first(&self) -> BenchmarkSuiteResult {
        self.run().await.unwrap().suites.remove(0)
    }

    /// Whether nothing of a run is left but its report.
    pub(super) fn is_clean(&self) -> bool {
        let left = std::fs::read_dir(self.disk.path().join("bench")).into_iter().flatten();
        let mut names = left.map(|entry| entry.unwrap().file_name().into_string().unwrap());
        let made = [&self.guests.docker, &self.guests.apple, &self.guests.tart].map(|runtime| {
            let provisioned = runtime.control().subjects(RuntimeOperation::Provision);
            let removed = runtime.control().subjects(RuntimeOperation::Teardown);
            provisioned.iter().all(|id| removed.contains(id))
        });
        names.all(|name| name.starts_with("results-")) && made == [true; 3]
    }
}

/// The config with the sections `text`, for a machine with these `facts`.
pub(super) fn config(text: &str, facts: HostFacts) -> Config {
    let facts = Facts {
        host: facts,
        naming: &InstanceNaming::default(),
        home: "/Users/me",
        support_directory: "/Users/me/kinhin",
        time_zone: "UTC",
        probe: &Machine,
    };
    let account = "{name: a, forge: gitea, scope: e2e/demo, instance: \"https://git.example.com\"}";
    let text = format!("version: 1\naccounts:\n  - {account}\n{text}\n");
    load(&text, &facts).unwrap().config
}

/// What a guest gets for `script`.
pub(super) fn sent(platform: ToolchainPlatform, script: &str) -> String {
    super::scripts::apart_from_input(&format!("{}\n{script}", super::scripts::prelude(platform)))
}

/// The steps of a suite with how long each took, in ms.
pub(super) fn times(result: &BenchmarkSuiteResult) -> Vec<(&str, f64)> {
    let steps = result.steps.iter();
    steps.map(|step| (step.name.as_str(), step.duration_ms)).collect()
}
