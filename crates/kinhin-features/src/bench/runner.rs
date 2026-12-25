//! A run from its first question to its report. It takes away what it made however it ends. `BenchmarkRunner.swift`.

use std::io::ErrorKind;
use std::path::PathBuf;
use std::sync::Arc;

use jiff::tz::TimeZone;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::private_file::create_private_directory;
use kinhin_domain::bench::{
    BenchmarkOptions, BenchmarkOptionsSuite as Suite, BenchmarkReport, BenchmarkReportHost, BenchmarkReportSetup,
    BenchmarkSuiteResult,
};
use kinhin_domain::{HostArch, HostOs, Runtime, RuntimeId, Timestamp};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::context::{Run, skipped, suite};
use super::hold::Hold;
use super::options::{Profile, validate};
use super::place::{Guest, Instances, Place};
use super::plan::{Planned, Status, Statuses};
use super::progress::{Progress, RUNNING};
use super::store::{short, stamp};
use super::{Bench, BenchError, COMPONENT, FleetLoad, on_disk};
use crate::tasks::random_id;

/// What the names of runs begin with.
const RUN: &str = "bench-";

impl Bench {
    /// A name for the next run: `bench-20261008-142530-a3f1`. Its end is in the names of its instances.
    ///
    /// # Errors
    /// [`BenchError::Disk`] when the system has no random numbers.
    pub fn new_run_id(&self) -> Result<String, BenchError> {
        let end = random_id(&*self.os, 2).map_err(|error| BenchError::Disk {
            what: "the name of the run",
            why: error.to_string(),
        })?;
        Ok(format!("{RUN}{}-{end}", stamp(self.now(), &TimeZone::system())))
    }

    fn now(&self) -> Timestamp {
        Timestamp::from(self.clock.wall())
    }

    /// What the fleet does, so that whoever starts a benchmark can ask before it is paused. `None` without one, or when it
    /// does not say.
    pub async fn fleet_load(&self) -> Option<FleetLoad> {
        let load = self.fleet.as_ref()?.load().await;
        let warn = |why: &String| {
            let text = format!("could not read the fleet's load: {why}");
            self.log.warn(COMPONENT, &text);
        };
        load.inspect_err(warn).ok()
    }

    /// The same as [`run`](Self::run), under a new name.
    ///
    /// # Errors
    /// Every [`BenchError`].
    pub async fn run_once(
        &self,
        options: &BenchmarkOptions,
        progress: &Progress,
        cancel: &CancellationToken,
    ) -> Result<BenchmarkReport, BenchError> {
        let run_id = self.new_run_id()?;
        self.run(&run_id, options, progress, cancel).await
    }

    /// Runs what `options` asks for, and writes the report. Whatever becomes of it, nothing that it made is left behind and
    /// the fleet goes on.
    ///
    /// # Errors
    /// Every [`BenchError`]. A suite that fails is no error: the report has that.
    pub async fn run(
        &self,
        run_id: &str,
        options: &BenchmarkOptions,
        progress: &Progress,
        cancel: &CancellationToken,
    ) -> Result<BenchmarkReport, BenchError> {
        validate(options, &*self.os, &self.home)?;
        let started = self.now();
        progress.phase("preflight");
        let _only_one = self.lock()?;
        // Videos are built in a container that is none of the fleet's.
        let needs_quiet = options.suites.iter().any(|suite| *suite != Suite::Video);
        if needs_quiet && !options.confirmed {
            let load = self.fleet_load().await.unwrap_or_default();
            if load.active > 0 {
                let FleetLoad { active, busy, .. } = load;
                return Err(BenchError::FleetBusy { active, busy });
            }
        }
        let scratch = self.folder.join(run_id);
        let statuses = self.statuses(options, &scratch, cancel).await?;
        let plan = self.plan(options, &statuses)?;
        self.check_disk(options, &plan)?;
        self.sweep(&statuses).await;
        let run = Run {
            bench: self,
            options,
            profile: Profile::of(options),
            scratch,
            short: short(run_id),
            progress,
            instances: Instances::default(),
            cancel,
        };
        let mut hold = Hold::none();
        let suites = async {
            if needs_quiet {
                progress.phase("pausing the fleet");
                hold.pause(self).await?;
                if !options.force {
                    self.drained(cancel).await?;
                }
            }
            run.suites(&plan).await
        };
        let suites = suites.await;
        progress.phase("cleaning up");
        run.instances.release_all(&self.log).await;
        if !options.keep {
            self.remove_files(run.scratch.clone()).await;
        }
        hold.resume(self).await;
        let suites = suites?;
        progress.phase("writing the report");
        let report = self.report(run_id, started, options, suites, &statuses).await;
        let path = self.reports.write(&report)?;
        self.log
            .info(COMPONENT, &format!("report written to {}", path.display()));
        progress.phase("finished");
        Ok(report)
    }

    /// Lets no other process measure, or remove what is made here as something that a crash left behind.
    fn lock(&self) -> Result<FileLock, BenchError> {
        let parent = self.lock.parent().unwrap_or(&self.lock);
        let refused = |why: String| BenchError::Disk { what: "its lock", why };
        create_private_directory(&*self.os, parent).map_err(|error| refused(error.to_string()))?;
        FileLock::acquire(&*self.os, &self.lock, IfHeld::Fail).map_err(|error| match error.kind() {
            ErrorKind::WouldBlock => BenchError::AlreadyRunning("started by another kinhin on this machine".to_owned()),
            _ => refused(error.to_string()),
        })
    }

    /// Removes what is left of the benchmarks of this kinhin that were killed: a VM would keep one of the two places of a Mac
    /// until the next benchmark. Another kinhin on this machine can measure right now, with instances that are named alike.
    /// So only those count that belong to a run whose files are here.
    pub async fn clear_up(&self) {
        let runs = self.unfinished_runs();
        if runs.is_empty() {
            return;
        }
        // One that goes on removes its own, and has files here too.
        let Ok(_only_one) = self.lock() else { return };
        let runtimes = [RuntimeId::Docker, RuntimeId::AppleContainer, RuntimeId::Tart];
        let places: Vec<_> = runtimes
            .into_iter()
            .filter_map(|runtime| self.place(runtime, &self.folder).ok())
            .collect();
        for run_id in runs {
            let prefix = format!("{}{}-", self.prefix(), short(&run_id));
            let mut found = 0;
            for guests in places.iter().filter_map(Place::runtime) {
                found += self.remove_leftovers(guests, &prefix).await;
            }
            // The files of a run without instances were kept for the user.
            if found > 0 {
                self.remove_files(self.folder.join(run_id)).await;
            }
        }
    }

    /// The names of the runs whose files are still here.
    fn unfinished_runs(&self) -> Vec<String> {
        // Before the first run there is no folder.
        let names = self.os.read_dir(&self.folder).unwrap_or_default();
        let names = names.into_iter().filter_map(|name| name.into_string().ok());
        names.filter(|name| name.starts_with(RUN)).collect()
    }

    /// Removes the instances of a benchmark that did not get to do that itself.
    async fn sweep(&self, statuses: &Statuses) {
        for guests in statuses.values().filter_map(|status| status.place()?.runtime()) {
            self.remove_leftovers(guests, &self.prefix()).await;
        }
    }

    /// Removes the instances whose names begin with `prefix`, and says how many there were.
    async fn remove_leftovers(&self, guests: &dyn Runtime, prefix: &str) -> usize {
        let ids = guests.existing_instance_ids().await.unwrap_or_default();
        let ids: Vec<_> = ids.into_iter().filter(|id| id.as_str().starts_with(prefix)).collect();
        for id in &ids {
            self.log
                .warn(COMPONENT, &format!("removing leftover benchmark instance {id}"));
            if let Err(error) = guests.teardown(id).await {
                let text = format!("removing leftover benchmark instance failed: {error}");
                self.log.warn(id.as_str(), &text);
            }
        }
        ids.len()
    }

    async fn remove_files(&self, folder: PathBuf) {
        let os = Arc::clone(&self.os);
        // It fails only when the process ends.
        let removed = on_disk(move || super::host::remove_folder(&*os, &folder)).await;
        if let Some(Err(error)) = removed {
            let text = format!("removing the benchmark files failed: {error}");
            self.log.warn(COMPONENT, &text);
        }
    }

    async fn report(
        &self,
        run_id: &str,
        started: Timestamp,
        options: &BenchmarkOptions,
        suites: Vec<BenchmarkSuiteResult>,
        statuses: &Statuses,
    ) -> BenchmarkReport {
        let (config, resources) = (&self.config, self.guests.resources());
        let chip = spawn_blocking(self.chip).await.unwrap_or_default();
        let system = match self.facts.os {
            HostOs::MacOs => "macOS",
            HostOs::Linux => "Linux",
            HostOs::Windows => "Windows",
        };
        let ready = statuses.iter().filter(|(_, status)| status.is_ready());
        BenchmarkReport {
            finished_at: self.now().into(),
            host: BenchmarkReportHost {
                arm64: resources.arch == HostArch::Arm64,
                chip,
                cores: resources.logical_cores.into(),
                free_disk_gb: resources.free_disk_gb.into(),
                memory_gb: resources.memory_gb.into(),
                os: format!("{system} {}", self.facts.os_version),
            },
            intensity: options.intensity.as_str().to_owned(),
            kinhin_version: self.version.clone(),
            run_id: run_id.to_owned(),
            setup: BenchmarkReportSetup {
                container_image: config
                    .container
                    .as_ref()
                    .map(|container| container.section.image.clone()),
                docker_image: config.docker.as_ref().map(|docker| docker.image.clone()),
                image: config.image.name.clone(),
                runtimes: ready.map(|(runtime, _)| runtime.as_str().to_owned()).collect(),
                softnet: config.guest.softnet,
                vm_cpu: config.vm.cpu,
                vm_memory_gb: config.vm.memory_gb,
            },
            started_at: started.into(),
            suites,
        }
    }
}

impl Run<'_> {
    async fn suites(&self, plan: &[Planned]) -> Result<Vec<BenchmarkSuiteResult>, BenchError> {
        let made = create_private_directory(&*self.bench.os, &self.scratch);
        made.map_err(|error| BenchError::Disk {
            what: "a folder for its files",
            why: error.to_string(),
        })?;
        self.progress.phase(RUNNING);
        let mut results = Vec::new();
        let mut shared = Vec::new();
        for planned in plan {
            self.progress.suite(planned.suite.as_str(), planned.runtime);
            for result in self.suite(planned, &mut shared).await? {
                self.progress.complete(result.clone());
                results.push(result);
            }
        }
        Ok(results)
    }

    async fn suite(&self, planned: &Planned, shared: &mut Vec<Guest>) -> Result<Vec<BenchmarkSuiteResult>, BenchError> {
        let (name, runtime) = (&planned.suite, planned.runtime);
        let place = match &planned.status {
            Status::Ready(place) => place,
            // Videos have an image of their own.
            Status::NoImage(place, _) if *name == Suite::Video => place,
            Status::NoImage(_, why) | Status::Unusable(why) => {
                return Ok(vec![skipped(name.as_str(), runtime, why)]);
            }
        };
        let ids = &self.options.toolchains;
        let is_all = self.options.all_toolchains || ids.is_empty();
        let ids = (!is_all).then_some(ids.as_slice());
        let results = match name {
            Suite::Boot => self.boot(runtime, place).await,
            Suite::Video => self.video(runtime).await.map(|result| vec![result]),
            Suite::Toolchains => self.toolchains(runtime, place, ids).await.map(|result| vec![result]),
            _ => self
                .in_shared_guest(name, runtime, place, shared)
                .await
                .map(|result| vec![result]),
        };
        // What went wrong before there was something to measure is a failure of this suite only.
        results.or_else(|error| Ok(vec![self.conclude(suite(name.as_str(), runtime), Err(error))?]))
    }

    /// The suites with the work of jobs.
    async fn in_shared_guest(
        &self,
        name: &Suite,
        runtime: RuntimeId,
        place: &Place,
        shared: &mut Vec<Guest>,
    ) -> Result<BenchmarkSuiteResult, BenchError> {
        let guest = self.shared(runtime, place, shared).await?;
        match name {
            Suite::Casual => self.casual(&guest).await,
            Suite::Large => self.large(&guest).await,
            _ => self.xcode(&guest).await,
        }
    }

    /// The one instance of `runtime` that the suites with the work of jobs have together.
    async fn shared(&self, runtime: RuntimeId, place: &Place, shared: &mut Vec<Guest>) -> Result<Guest, BenchError> {
        if let Some(guest) = shared.iter().find(|guest| guest.runtime == runtime) {
            return Ok(guest.clone());
        }
        let guest = self.acquire(runtime, place).await?;
        shared.push(guest.clone());
        Ok(guest)
    }
}
