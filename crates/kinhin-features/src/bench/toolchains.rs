//! The suite of tools: for each one of the catalog how long it takes to install, to say that it is there, and to do something
//! small without the network. `ToolchainBenchmark.swift`.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_config::ToolchainPlatform;
use kinhin_domain::bench::{BenchmarkOutcome as Outcome, BenchmarkSuiteResult, ToolchainBenchRow};
use kinhin_domain::{RuntimeId, ShellResult};
use kinhin_images::RunningGuest;

use super::context::{Run, SHORT, skipped, suite};
use super::place::{Guest, Place};
use super::toolchain_plan::{ToolPlan, by_category, plan, plans};
use super::workloads::Workload;
use super::{BenchError, scripts};

const NAME: &str = "toolchains";
const CHECK: Duration = Duration::from_mins(5);
const WORK: Duration = Duration::from_mins(15);
const PACKAGES: Duration = Duration::from_mins(30);
const INSTALL: Duration = Duration::from_hours(1);
/// With less than this a guest is taken to be full, in KB.
const LITTLE_DISK: u32 = 4 * KB_PER_GB;
const KB_PER_GB: u32 = 1024 * 1024;

/// Which kind of guest an install script is for.
fn kind(guest: &Guest) -> RunningGuest {
    match (guest.runtime, guest.platform) {
        (_, ToolchainPlatform::MacOs) => RunningGuest::MacVm,
        (RuntimeId::Tart, ToolchainPlatform::Linux) => RunningGuest::LinuxVm,
        _ => RunningGuest::Container,
    }
}

fn row(plan: &ToolPlan, guest: &Guest) -> ToolchainBenchRow {
    ToolchainBenchRow {
        install_ms: None,
        installer: plan.installation.installer.clone(),
        note: None,
        platform: guest.platform_name().to_owned(),
        runtime: guest.runtime.as_str().to_owned(),
        skip_reason: None,
        status: Outcome::Ran,
        tool: plan.id.to_owned(),
        verify_ms: None,
        workload: None,
        workload_ms: None,
    }
}

/// How an entry ended before its last step.
enum Ended {
    Skipped(String),
    Failed(String),
}

impl From<BenchError> for Ended {
    fn from(error: BenchError) -> Self {
        Self::Failed(error.to_string())
    }
}

impl Run<'_> {
    /// Measures the tools `ids`, or all of them.
    pub(super) async fn toolchains(
        &self,
        runtime: RuntimeId,
        place: &Place,
        ids: Option<&[String]>,
    ) -> Result<BenchmarkSuiteResult, BenchError> {
        let mut guest = self.acquire(runtime, place).await?;
        let platform = guest.platform_name();
        let is_thorough = super::options::is_thorough(self.options);
        let mut plans = plans(kind(&guest), ids);
        if is_thorough {
            plans = by_category(plans);
        }
        let mut rows = Vec::new();
        let mut installed = BTreeSet::new();
        let mut last: Option<&ToolPlan> = None;
        for plan in &plans {
            // What is installed needs a guest that has nothing of it: containers are cheap, a VM serves a category.
            let is_used = last.is_some_and(|last| runtime != RuntimeId::Tart || last.category != plan.category);
            last = Some(plan);
            if is_thorough && is_used {
                self.release(&guest.id).await;
                installed.clear();
                guest = match self.acquire(runtime, place).await {
                    Ok(guest) => guest,
                    Err(error) => {
                        self.go_on()?;
                        rows.push(ToolchainBenchRow {
                            status: Outcome::Failed,
                            note: Some(format!("could not boot a fresh guest: {error}")),
                            ..row(plan, &guest)
                        });
                        continue;
                    }
                };
            }
            rows.push(self.entry(plan, &guest, &mut installed).await?);
        }
        self.release(&guest.id).await;
        let result = if rows.is_empty() {
            let why = format!("no selected toolchain applies to a {platform} guest");
            skipped(NAME, runtime, why)
        } else {
            BenchmarkSuiteResult {
                toolchains: Some(rows),
                ..suite(NAME, runtime)
            }
        };
        Ok(BenchmarkSuiteResult {
            platform: Some(platform.to_owned()),
            ..result
        })
    }

    async fn entry(
        &self,
        plan: &ToolPlan,
        guest: &Guest,
        installed: &mut BTreeSet<&'static str>,
    ) -> Result<ToolchainBenchRow, BenchError> {
        self.progress.step(plan.id);
        let mut row = row(plan, guest);
        if let Workload::Script { name, .. } = &plan.workload {
            row.workload = Some(name.clone());
        }
        let ended = self.measure(plan, guest, installed, &mut row).await;
        self.go_on()?;
        match ended {
            Ok(()) => {}
            Err(Ended::Skipped(why)) => (row.status, row.skip_reason) = (Outcome::Skipped, Some(why)),
            Err(Ended::Failed(why)) => (row.status, row.note) = (Outcome::Failed, Some(why)),
        }
        Ok(row)
    }

    async fn measure(
        &self,
        plan: &ToolPlan,
        guest: &Guest,
        installed: &mut BTreeSet<&'static str>,
        row: &mut ToolchainBenchRow,
    ) -> Result<(), Ended> {
        self.install_packages(plan, guest).await?;
        if super::options::is_thorough(self.options) {
            self.install_requirement(plan, guest, installed).await?;
            self.install(plan, guest, row).await?;
            installed.insert(plan.id);
        } else {
            let (result, took) = self.check(plan, guest).await?;
            if !result.succeeded() {
                let why = "not installed in this image (a thorough run times the install)";
                return Err(Ended::Skipped(why.to_owned()));
            }
            row.verify_ms = Some(took);
        }
        self.work(plan, guest, row).await
    }

    async fn check(&self, plan: &ToolPlan, guest: &Guest) -> Result<(ShellResult, f64), BenchError> {
        let script = format!("{{ {}; }} >/dev/null", plan.installation.check);
        self.time(self.run(guest, &script, CHECK)).await
    }

    /// Runs what has to be there before anything is timed.
    async fn prepare(&self, guest: &Guest, name: String, script: &str, timeout: Duration) -> Result<(), BenchError> {
        let result = self.run(guest, script, timeout).await?;
        if result.succeeded() {
            Ok(())
        } else {
            Err(BenchError::step(name, self.detail(&result)))
        }
    }

    async fn install_packages(&self, plan: &ToolPlan, guest: &Guest) -> Result<(), BenchError> {
        if plan.packages.is_empty() {
            return Ok(());
        }
        self.progress.step(format!("{} › guest packages", plan.id));
        let script = scripts::guest_packages(&plan.packages, guest.runtime == RuntimeId::Tart);
        self.prepare(guest, "guest packages".to_owned(), &script, PACKAGES)
            .await
    }

    /// Installs what an entry is built with, if the guest does not have it.
    async fn install_requirement(
        &self,
        entry: &ToolPlan,
        guest: &Guest,
        installed: &mut BTreeSet<&'static str>,
    ) -> Result<(), BenchError> {
        if entry.installation.needs_ruby {
            self.progress.step(format!("{} › ruby from mise", entry.id));
            let script = "mise which 'ruby' >/dev/null 2>&1 || mise use --global 'ruby'@latest";
            self.prepare(guest, "ruby from mise".to_owned(), script, INSTALL)
                .await?;
        }
        let missing = entry.requires.filter(|id| !installed.contains(id));
        let Some(tool) = missing.and_then(|id| plan(id, kind(guest))) else {
            return Ok(());
        };
        if !self.check(&tool, guest).await?.0.succeeded() {
            self.progress.step(format!("{} › prerequisite {}", entry.id, tool.id));
            let name = format!("prerequisite {}", tool.id);
            self.prepare(guest, name, &tool.installation.script, INSTALL).await?;
        }
        installed.insert(tool.id);
        Ok(())
    }

    async fn install(&self, plan: &ToolPlan, guest: &Guest, row: &mut ToolchainBenchRow) -> Result<(), Ended> {
        let (result, took) = self.check(plan, guest).await?;
        if result.succeeded() {
            row.verify_ms = Some(took);
            row.note = Some("preinstalled".to_owned());
            return Ok(());
        }
        self.progress.step(format!("{} › install", plan.id));
        let installing = self.run(guest, &plan.installation.script, INSTALL);
        let (result, took) = self.time(installing).await?;
        if !result.succeeded() {
            let detail = self.detail(&result);
            // A guest without room says nothing about the tool.
            let is_full = self.full_disk(guest, &detail).await?;
            return Err(is_full.map_or_else(|| Ended::Failed(format!("install failed: {detail}")), Ended::Skipped));
        }
        row.install_ms = Some(took);
        let (result, took) = self.check(plan, guest).await?;
        row.verify_ms = Some(took);
        if result.succeeded() {
            Ok(())
        } else {
            let detail = self.detail(&result);
            Err(Ended::Failed(format!("verify failed after install: {detail}")))
        }
    }

    /// What to say when an install ended with `detail` since the guest has no room.
    async fn full_disk(&self, guest: &Guest, detail: &str) -> Result<Option<String>, BenchError> {
        let detail = detail.to_lowercase();
        if !["space", "extract", "write error"]
            .iter()
            .any(|sign| detail.contains(sign))
        {
            return Ok(None);
        }
        let free = self.run(guest, scripts::FREE_DISK, SHORT).await?;
        let free = free.stdout.trim().parse::<u32>().ok();
        Ok(free.filter(|free| *free < LITTLE_DISK).map(|free| {
            let gigabytes = f64::from(free) / f64::from(KB_PER_GB);
            format!("the guest has only {gigabytes:.1} GB free; free disk space and re-run")
        }))
    }

    async fn work(&self, plan: &ToolPlan, guest: &Guest, row: &mut ToolchainBenchRow) -> Result<(), Ended> {
        let script = match &plan.workload {
            Workload::Script { script, .. } => script,
            Workload::Nothing(why) => {
                row.skip_reason = Some(why.clone());
                let notes: Vec<String> = row.note.take().into_iter().chain(["verify only".to_owned()]).collect();
                row.note = Some(notes.join("; "));
                return Ok(());
            }
        };
        self.progress.step(format!("{} › workload", plan.id));
        let (result, took) = self.time(self.run(guest, script, WORK)).await?;
        if result.exit_code == scripts::CANNOT_RUN {
            let why = scripts::last_line(&result.stdout);
            row.skip_reason = Some(why.unwrap_or("workload skipped".to_owned()));
            row.workload = None;
        } else if result.succeeded() {
            row.workload_ms = Some(took);
        } else {
            let detail = self.detail(&result);
            return Err(Ended::Failed(format!("workload failed: {detail}")));
        }
        Ok(())
    }
}
