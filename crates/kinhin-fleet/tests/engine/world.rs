//! An engine with a fake Docker and fake accounts, and what the scenarios do with it.

use std::collections::BTreeMap;
use std::io;
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicU32, AtomicUsize, Ordering};
use std::time::{Duration, SystemTime};

use kinhin_config::{Facts, Machine, load};
use kinhin_core::clock::Clock;
use kinhin_core::host::HostResources;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{
    BuildKind, HostArch, HostFacts, HostOs, HostUsage, InstanceId, InstanceNaming, InstanceState, OsVersion, Runtime,
    RuntimeId, StepPairings, Timestamp, VmPhase, VmRecord,
};
use kinhin_fleet::healing::{Advisor, HealingParts};
use kinhin_fleet::{Engine, EngineError, FleetStatus, Parts, RunStamp, Settings, Timings};
use kinhin_runtimes::InstanceLedger;
use kinhin_testkit::os::FaultyOs;
use kinhin_testkit::runtime::FakeRuntime;
use tempfile::TempDir;
use tokio::time::timeout;

use crate::connector::{StoppedClock, TestClock, TestConnector};
use crate::forge::TestForge;
use crate::healer::{TestAdvisor, TestRepairs};
use crate::images::TestImages;
use crate::runtime::TestRuntime;

pub const NOW: f64 = 1_797_000_000.0;
/// The name of an instance an earlier engine made.
pub const OLD: &str = "kinhin-1796990000-a1b2c3d4";

/// How a scenario runs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mode {
    /// One thread, and a clock that jumps to the next event.
    Paused,
    /// Four threads.
    Threads,
}

/// What a scenario starts from.
pub struct Setup {
    pub mode: Mode,
    /// Each with its scope.
    pub accounts: Vec<(&'static str, &'static str)>,
    /// More of the config.
    pub more: &'static str,
    /// More of its section `docker`.
    pub docker: &'static str,
    pub timings: Timings,
    /// The section `healing`. Off, except where a scenario is about it: it would act in the middle of the others.
    pub healing: &'static str,
    /// Whether there is an advisor.
    pub has_advisor: bool,
    /// Every account is on a server in the local network.
    pub is_private: bool,
    /// `container:` of a Mac, which has Apple containers. "" for a Linux machine.
    pub container: &'static str,
    /// More of the config of a Mac that runs Tart VMs. "" for a machine without them.
    pub tart: &'static str,
    /// The account of this name is one of Bitbucket.
    pub bitbucket: &'static str,
    /// `strict` serves Bitbucket in Docker containers, as in a trial.
    pub has_trial: bool,
    /// The system of the machine, unless it is a Mac for `container` or `tart`.
    pub os: HostOs,
    /// The section for Hyper-V VMs, on a line of its own.
    pub hyperv: &'static str,
    /// The whole config, instead of all of the above. `os` says for which machine.
    pub whole: Option<String>,
}

/// From this many samples on, measuring the machine panics.
pub const PROBE_PANICS: usize = 1_000;

pub struct World {
    pub mode: Mode,
    pub folder: TempDir,
    pub os: Arc<FaultyOs>,
    pub runtime: Arc<TestRuntime>,
    /// What runs on the machine itself.
    pub host: Arc<TestRuntime>,
    pub connector: Arc<TestConnector>,
    pub repairs: Arc<TestRepairs>,
    pub advisor: Arc<TestAdvisor>,
    pub images: Arc<TestImages>,
    /// The Apple containers of a Mac.
    pub apple: Option<Arc<TestRuntime>>,
    /// The VMs of a Mac.
    pub tart: Option<Arc<TestRuntime>>,
    /// The Hyper-V VMs of a Windows PC.
    pub hyperv: Option<Arc<TestRuntime>>,
    pub disk_gb: Arc<AtomicU32>,
    /// How often the machine was measured.
    pub host_samples: Arc<AtomicUsize>,
    pub clock: Arc<TestClock>,
    pub log: Log,
    pub engine: Arc<Engine>,
    parts: Parts,
}

impl Setup {
    pub fn new(mode: Mode) -> Self {
        // Most scenarios are not about idle runners, which would be replaced in the middle of them.
        let idle = Duration::from_hours(50);
        let timings = match mode {
            Mode::Paused => Timings {
                idle,
                ..Timings::default()
            },
            Mode::Threads => {
                let millis = Duration::from_millis;
                Timings {
                    spawn: Duration::ZERO,
                    watch: millis(2),
                    runner_list: millis(1),
                    liveness: millis(5),
                    retry: millis(5),
                    max_retry: millis(20),
                    idle,
                    ..Timings::default()
                }
            }
        };
        Self {
            mode,
            accounts: vec![("main", "acme/api")],
            more: "",
            docker: "",
            timings,
            healing: "enabled: false",
            has_advisor: false,
            is_private: false,
            container: "",
            tart: "",
            bitbucket: "",
            has_trial: false,
            os: HostOs::Linux,
            hyperv: "",
            whole: None,
        }
    }

    /// This config and nothing else, on a Mac with every runtime or on Linux.
    pub fn whole(mut self, config: String, os: HostOs, accounts: Vec<(&'static str, &'static str)>) -> Self {
        if os == HostOs::MacOs {
            (self.container, self.tart) = ("see the config", "see the config");
        }
        self.whole = Some(config);
        Self { accounts, os, ..self }
    }

    /// Idle runners count as done, after the usual time or a short one.
    pub fn with_idle_runners_done(mut self) -> Self {
        self.timings.idle = match self.mode {
            Mode::Paused => Timings::default().idle,
            Mode::Threads => Duration::from_millis(100),
        };
        self
    }

    /// The first account is one of Bitbucket.
    pub fn bitbucket(mut self, has_trial: bool) -> Self {
        self.bitbucket = self.accounts[0].0;
        self.has_trial = has_trial;
        self
    }

    /// It runs on a Mac with this in `container:`.
    pub fn container(mut self, container: &'static str) -> Self {
        self.container = container;
        self
    }

    /// It runs on a Mac with VMs, and with this in its config.
    pub fn tart(mut self, more: &'static str) -> Self {
        self.tart = more;
        self
    }

    pub fn private(mut self) -> Self {
        self.is_private = true;
        self
    }

    /// It runs on Windows, with Windows containers and with accounts of GitHub, the one forge for them.
    pub fn windows(mut self) -> Self {
        self.os = HostOs::Windows;
        self.docker = ", platform: windows/amd64";
        self
    }

    /// It runs on Windows, with Hyper-V VMs and no Docker.
    pub fn hyperv(mut self) -> Self {
        self.hyperv = "\nhyperv: {image: 'C:\\base.vhdx', max_slots: 20}";
        self.docker = ", enabled: false";
        Self {
            os: HostOs::Windows,
            ..self
        }
    }

    /// These accounts, each with its scope.
    pub fn accounts(mut self, accounts: &[(&'static str, &'static str)]) -> Self {
        self.accounts = accounts.to_vec();
        self
    }

    /// More lines of the config.
    pub fn config(mut self, more: &'static str) -> Self {
        self.more = more;
        self
    }

    /// Shorter waits when real time passes.
    pub fn quick(mut self, change: impl FnOnce(&mut Timings)) -> Self {
        if self.mode == Mode::Threads {
            change(&mut self.timings);
        }
        self
    }

    fn settings(&self) -> Settings {
        let accounts = self.accounts.iter().map(|(name, scope)| {
            if *name == self.bitbucket {
                return format!("{{name: {name}, forge: bitbucket, scope: {scope}}}");
            }
            if self.os == HostOs::Windows {
                return format!("{{name: {name}, forge: github, scope: {scope}}}");
            }
            let host = if self.is_private {
                "10.0.0.1".to_owned()
            } else {
                format!("{name}.example.com")
            };
            format!("{{name: {name}, forge: gitea, scope: {scope}, instance: 'https://{host}'}}")
        });
        let accounts = accounts.collect::<Vec<_>>().join(", ");
        let text = format!(
            "accounts: [{accounts}]\ndocker: {{image: runner, max_slots: 20{}}}\nhealing: {{{}}}\n{}",
            self.docker, self.healing, self.more
        );
        let text = text + self.hyperv;
        // Following an image writes a file, in the middle of the scenarios about a disk that fails.
        let follows = self.more.contains("image_updates");
        let text = text + if follows { "" } else { "\nimage_updates: {mode: off}" };
        let (text, os) = if !self.container.is_empty() {
            (format!("{text}\ncontainer: {{{}}}", self.container), HostOs::MacOs)
        } else if self.tart.is_empty() {
            (text, self.os)
        } else {
            (format!("{text}\n{}", self.tart), HostOs::MacOs)
        };
        let text = self.whole.clone().unwrap_or(text);
        // Only a Mac with Apple silicon runs VMs.
        let arch = if self.tart.is_empty() {
            HostArch::X86_64
        } else {
            HostArch::Arm64
        };
        let naming = InstanceNaming::default();
        let facts = Facts {
            host: HostFacts {
                os,
                arch,
                memory_gb: 128,
                os_version: OsVersion {
                    major: 6,
                    minor: 0,
                    patch: 0,
                },
            },
            naming: &naming,
            home: "/home/me",
            support_directory: "/home/me/kinhin",
            time_zone: "UTC",
            probe: &Machine,
        };
        let host = HostResources {
            logical_cores: 64,
            memory_gb: 128,
            free_disk_gb: 1_000,
            arch,
        };
        let settings = Settings::on(os, &load(&text, &facts).unwrap().config, &host).unwrap();
        let build = if self.has_trial {
            BuildKind::Debug
        } else {
            BuildKind::Release
        };
        settings.serving(StepPairings::served(build, |_| Some("1".to_owned())))
    }

    pub fn build(self) -> World {
        let folder = tempfile::tempdir().unwrap();
        let forges: BTreeMap<_, _> = self
            .accounts
            .iter()
            .map(|(name, scope)| ((*name).to_owned(), Arc::new(TestForge::new(name, scope))))
            .collect();
        let runtime = |id| Arc::new(TestRuntime::new(id, forges.clone()));
        let apple = (!self.container.is_empty()).then(|| runtime(RuntimeId::AppleContainer));
        let tart = (!self.tart.is_empty()).then(|| runtime(RuntimeId::Tart));
        let hyperv = (!self.hyperv.is_empty()).then(|| runtime(RuntimeId::HyperV));
        let (runtime, host) = (runtime(RuntimeId::Docker), runtime(RuntimeId::Host));
        let connector = Arc::new(TestConnector {
            forges,
            ..TestConnector::default()
        });
        let repairs = Arc::new(TestRepairs::default());
        let advisor = Arc::new(TestAdvisor::default());
        let images = Arc::new(TestImages::default());
        let asked: Option<Arc<dyn Advisor>> = if self.has_advisor { Some(advisor.clone()) } else { None };
        let dated = Arc::new(TestClock::new());
        let clock: Arc<dyn Clock> = dated.clone();
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let (log, _writer) = Log::new(
            LogOptions::default(),
            Arc::clone(&redactor),
            Arc::clone(&clock),
            Box::new(io::sink()),
        );
        let (disk_gb, os) = (Arc::new(AtomicU32::new(1_000)), Arc::new(FaultyOs::new()));
        let probe = Arc::clone(&disk_gb);
        let host_samples = Arc::new(AtomicUsize::new(0));
        let measured = Arc::clone(&host_samples);
        // With files of its own: the scenarios about a disk that fails are about `fleet.json`.
        let ledger = InstanceLedger::new(folder.path().join("instances"), Arc::new(FaultyOs::new()), log.clone());
        let parts = Parts {
            ledger: Arc::new(ledger),
            settings: self.settings(),
            runtime: runtime.clone(),
            apple: apple.clone().map(|apple| -> Arc<dyn Runtime> { apple }),
            tart: tart.clone().map(|tart| -> Arc<dyn Runtime> { tart }),
            hyperv: hyperv.clone().map(|hyperv| -> Arc<dyn Runtime> { hyperv }),
            host: host.clone(),
            connector: connector.clone(),
            os: os.clone(),
            clock,
            log: log.clone(),
            redactor,
            naming: InstanceNaming::default(),
            state_directory: folder.path().to_owned(),
            eta_file: folder.path().join("eta.sqlite"),
            run_stamp: RunStamp::new(folder.path(), Some("this boot".to_owned()), os.clone(), log.clone()),
            free_disk_gb: Arc::new(move || {
                let free = probe.load(Ordering::SeqCst);
                assert!(free != u32::MAX, "the probe panics");
                free
            }),
            host_usage: Arc::new(move || {
                let count = measured.fetch_add(1, Ordering::SeqCst);
                assert!(count < PROBE_PANICS, "the probe panics");
                Some(HostUsage {
                    cpu_percent: (count > 0).then_some(50.0),
                    memory_used_gb: 8.0,
                    memory_total_gb: 16.0,
                })
            }),
            healing: HealingParts {
                repairs: repairs.clone(),
                advisor: asked,
            },
            images: images.clone(),
            timings: self.timings,
        };
        World {
            mode: self.mode,
            engine: Arc::new(Engine::new(parts.clone()).unwrap()),
            folder,
            os,
            runtime,
            apple,
            tart,
            hyperv,
            host,
            connector,
            repairs,
            advisor,
            images,
            disk_gb,
            host_samples,
            clock: dated,
            log,
            parts,
        }
    }

    /// Builds it and starts the engine.
    pub async fn start(self) -> World {
        let world = self.build();
        world.engine.start().await.unwrap();
        world
    }
}

impl World {
    /// What the engine was built with.
    pub fn settings(&self) -> &Settings {
        &self.parts.settings
    }

    /// The ledger as another process has it: `flock` conflicts between open files, not only between processes.
    pub fn other_ledger(&self) -> InstanceLedger {
        let folder = self.folder.path().join("instances");
        InstanceLedger::new(folder, Arc::new(FaultyOs::new()), self.log.clone())
    }

    /// The first account's forge.
    pub fn forge(&self) -> &TestForge {
        self.runtime.forges.values().next().unwrap()
    }

    pub fn account(&self, name: &str) -> &TestForge {
        &self.runtime.forges[name]
    }

    /// What keeps secrets out of the log and of errors.
    pub fn redactor(&self) -> &LogRedactor {
        &self.parts.redactor
    }

    /// The Apple containers of a Mac.
    pub fn apple(&self) -> &TestRuntime {
        self.apple.as_deref().unwrap()
    }

    /// The VMs of a Mac.
    pub fn tart(&self) -> &TestRuntime {
        self.tart.as_deref().unwrap()
    }

    /// The Hyper-V VMs of a Windows PC.
    pub fn hyperv(&self) -> &TestRuntime {
        self.hyperv.as_deref().unwrap()
    }

    pub fn docker(&self) -> &FakeRuntime {
        &self.runtime.fake
    }

    /// Waits until `is_so`, whatever happens meanwhile. The time limit only ends a scenario that hangs.
    pub async fn until_so(&self, what: &str, is_so: impl Fn(&FleetStatus) -> bool) {
        let mut changes = self.engine.changes();
        let limit = match self.mode {
            Mode::Paused => Duration::from_hours(10),
            Mode::Threads => Duration::from_secs(40),
        };
        let wait = async {
            while !is_so(&self.engine.status()) {
                match self.mode {
                    Mode::Paused => drop(timeout(Duration::from_secs(1), changes.changed()).await),
                    // The poll interval is seconds, which nobody waits for here.
                    Mode::Threads => {
                        self.engine.poll_now();
                        drop(timeout(Duration::from_millis(5), changes.changed()).await);
                    }
                }
            }
        };
        if timeout(limit, wait).await.is_err() {
            let log: Vec<_> = self.log.recent(30).iter().map(|entry| entry.message.clone()).collect();
            panic!("never: {what}\n{:#?}\n{log:#?}", self.engine.status());
        }
    }

    /// Waits until exactly this many instances exist and each is in `phase`. Returns their names.
    pub async fn until_phase(&self, phase: VmPhase, count: usize) -> Vec<String> {
        let is_so = |status: &FleetStatus| {
            status.records.len() == count && status.records.iter().all(|record| record.phase == phase)
        };
        self.until_so(&format!("{count} x {phase:?}"), is_so).await;
        self.names()
    }

    /// Waits for the one instance to be in `phase`. Returns its name.
    pub async fn until_one(&self, phase: VmPhase) -> String {
        self.until_phase(phase, 1).await.remove(0)
    }

    /// Waits until the engine has looked at everything `count` more times, from the start of a look on.
    pub async fn passes(&self, count: usize) {
        let polls = || {
            self.forge()
                .control()
                .count(kinhin_testkit::forge::ForgeOperation::QueuedJobs)
        };
        let before = polls();
        self.until_so("more passes", |_| polls() > before + count).await;
    }

    pub fn names(&self) -> Vec<String> {
        let records = self.engine.status().records;
        records.into_iter().map(|record| record.id).collect()
    }

    pub fn alert(&self, source: &str) -> Option<String> {
        let alerts = self.engine.status().alerts;
        let alert = alerts.into_iter().find(|alert| alert.source == source);
        alert.map(|alert| alert.message.to_string())
    }

    pub async fn until_alert(&self, source: &str) -> String {
        self.until_so(source, |_| self.alert(source).is_some()).await;
        self.alert(source).unwrap_or_default()
    }

    pub fn logged(&self, text: &str) -> bool {
        self.log.recent(5_000).iter().any(|entry| entry.message.contains(text))
    }

    /// The instances Docker has.
    pub async fn containers(&self) -> Vec<String> {
        let ids = self.docker().existing_instance_ids().await.unwrap();
        ids.iter().map(InstanceId::to_string).collect()
    }

    /// The VMs that Hyper-V has.
    pub async fn vms_of_windows(&self) -> Vec<String> {
        let Some(hyperv) = &self.hyperv else {
            return Vec::new();
        };
        let ids = hyperv.fake.existing_instance_ids().await.unwrap();
        ids.iter().map(InstanceId::to_string).collect()
    }

    /// The instances on the machine itself.
    pub async fn on_host(&self) -> Vec<String> {
        let ids = self.host.fake.existing_instance_ids().await.unwrap();
        ids.iter().map(InstanceId::to_string).collect()
    }

    /// Stops the engine, and checks that nothing is left anywhere.
    pub async fn stop_clean(&self) {
        self.engine.stop().await;
        assert!(!self.engine.status().running);
        self.assert_nothing_left().await;
    }

    pub async fn assert_nothing_left(&self) {
        assert_eq!(self.names(), [""; 0], "records");
        // The status can be ahead of the file by a moment.
        self.until_so("an empty fleet.json", |_| self.stored().is_empty()).await;
        assert_eq!(self.containers().await, [""; 0], "containers");
        assert_eq!(self.vms_of_windows().await, [""; 0], "Hyper-V VMs");
        assert_eq!(self.on_host().await, [""; 0], "on the machine itself");
        for (name, forge) in &self.runtime.forges {
            assert_eq!(forge.runner_names(), [""; 0], "runners of {name}");
        }
    }

    pub fn file(&self) -> PathBuf {
        self.folder.path().join("fleet.json")
    }

    /// What `fleet.json` has.
    pub fn stored(&self) -> Vec<VmRecord> {
        serde_json::from_slice(&std::fs::read(self.file()).unwrap()).unwrap()
    }

    /// Another engine over the same files, forges and containers, as after a restart.
    pub fn restarted(mut self) -> Self {
        self.engine = Arc::new(Engine::new(self.parts.clone()).unwrap());
        self
    }

    /// The same, but another runtime carries its VMs.
    #[cfg(unix)]
    pub fn with_tart(mut self, tart: Arc<dyn Runtime>) -> Self {
        self.parts.tart = Some(tart);
        self.restarted()
    }

    /// For another part that writes what a command said.
    #[cfg(unix)]
    pub fn shared_redactor(&self) -> Arc<LogRedactor> {
        Arc::clone(&self.parts.redactor)
    }

    /// Another part of the program, which only has the files.
    pub const fn run_stamp(&self) -> &RunStamp {
        &self.parts.run_stamp
    }

    /// The first instance is busy with the first job, which the record has.
    pub async fn until_busy(&self) -> String {
        self.forge().queue(1);
        let name = self.until_one(VmPhase::Ready).await;
        self.forge().take_job(&name);
        self.until_so("a busy instance", |status| {
            status
                .records
                .iter()
                .any(|record| record.phase == VmPhase::Busy && record.job.is_some())
        })
        .await;
        name
    }

    /// Another engine, made while the machine's clock shows `date`.
    pub fn engine_at(&self, date: SystemTime) -> Result<Engine, EngineError> {
        Engine::new(Parts {
            clock: Arc::new(StoppedClock(date)),
            ..self.parts.clone()
        })
    }

    /// Leaves an instance behind that an earlier engine had brought to `phase`.
    pub fn leave(&self, phase: VmPhase, change: impl FnOnce(&mut VmRecord)) {
        let mut record = VmRecord::new(OLD, phase, Timestamp::from_unix_seconds(NOW - 10_000.0).unwrap());
        record.platform = Some("main".to_owned());
        record.set_runtime_id(Some(RuntimeId::Docker));
        record.isolation = Some("shared".to_owned());
        record.runners = Some(1);
        change(&mut record);
        std::fs::write(self.file(), serde_json::to_vec(&[record]).unwrap()).unwrap();
        self.docker().set_state(&old(), InstanceState::Running);
    }
}

/// [`OLD`] as an id.
pub fn old() -> InstanceId {
    InstanceNaming::default().existing_instance_id(OLD).unwrap()
}
