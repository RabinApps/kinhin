//! Removes what kinhin keeps on this machine, for ever. `ResetEverything.swift`, but it removes only the images
//! of VMs that kinhin made, and no VM that an earlier daemon left. The plan says so when there may be some.
//!
//! [`Reset::plan`] only reads. Whoever calls [`Reset::execute`] has shown the user that plan and asked twice.

mod images;
mod plan;
mod sandbox;

use std::ffi::{OsStr, OsString};
use std::io::ErrorKind;
use std::path::{Path, PathBuf};

use kinhin_core::os::{FileKind, Os};
use kinhin_core::paths::{Platform, prepare_support_directories};
use kinhin_core::{credentials, executable};
use kinhin_domain::{CategorizedError, ErrorCategory, counted};
use kinhin_schema::rpc::{HostInfoReply, RpcMethod, VmPhase};
use tokio::task::{JoinError, spawn_blocking};
use tokio_util::sync::CancellationToken;

pub use plan::{ResetPlan, ResetScope};
pub use sandbox::UsersUninstall;

use crate::{Client, Error, InstalledDaemon, ServiceError, SetupError, Workshop};

/// What the user types in the end, exactly. A client of the daemon sends it.
pub const RESET_WORD: &str = "reset";

/// Why nothing was reset, or not all of it.
#[derive(Debug, thiserror::Error)]
pub enum ResetError {
    /// There are none to remove.
    #[error("only a Mac has sandbox users")]
    NoSandbox,
    /// Emptying it would remove much more than kinhin's files.
    #[error(
        "{} is not a folder of its own, so it is not emptied: it is the home folder or holds it. Check KINHIN_SUPPORT_DIR",
        .0.display()
    )]
    NotOurFolder(PathBuf),
    /// The daemon is still installed. It would make everything again.
    #[error(transparent)]
    Service(#[from] ServiceError),
    /// The work broke down.
    #[error("the reset broke down: {0}")]
    Broken(#[source] JoinError),
}

impl CategorizedError for ResetError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Service(error) => error.category(),
            Self::NoSandbox | Self::NotOurFolder(_) | Self::Broken(_) => ErrorCategory::Other,
        }
    }
}

/// What a reset did.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ResetReport {
    /// One line for each step that is done.
    pub completed: Vec<String>,
    /// What is still there, one line each. A reset is only complete without any.
    pub left_behind: Vec<String>,
}

/// What a reset works with.
pub struct Reset {
    /// Knows where the files and the tokens are.
    pub workshop: Workshop,
    /// Reaches the daemon.
    pub daemon: Client,
    /// The daemon as a service, on a system that has them.
    pub service: Option<InstalledDaemon>,
    /// The system.
    pub platform: Platform,
    /// The value of `PATH`, where `tart` may be.
    pub path: Option<OsString>,
    /// Removes the sandbox users of a Mac.
    pub sandbox: UsersUninstall,
}

impl Reset {
    /// What a reset of `scope` would remove.
    ///
    /// # Errors
    /// [`ResetError`] when this version cannot do it here.
    pub async fn plan(&self, scope: ResetScope) -> Result<ResetPlan, ResetError> {
        if scope == ResetScope::Sandbox && self.platform != Platform::MacOs {
            return Err(ResetError::NoSandbox);
        }
        if scope == ResetScope::Daemon && self.service.is_none() {
            return Err(ServiceError::NoServiceOnWindows.into());
        }
        let paths = &self.workshop.paths;
        let mut plan = ResetPlan::new(scope, self.platform, paths.support().to_owned());
        // The fleet does not use the sandbox users, so it goes on without them.
        plan.is_daemon_alive = scope != ResetScope::Sandbox && self.daemon.is_alive().await;
        if plan.is_daemon_alive {
            plan.running_jobs = self.running_jobs().await;
        }
        if scope.includes_daemon() {
            plan.service = self.service.as_ref().map(InstalledDaemon::name);
            let is_service = self.service.as_ref().is_some_and(InstalledDaemon::is_installed);
            if plan.is_daemon_alive && !is_service {
                let text = "the daemon that runs is no service, so it goes on without its files until you end it";
                plan.problems.push(text.to_owned());
            }
        }
        let (workshop, path, sandbox) = (self.workshop.clone(), self.path.clone(), self.sandbox.homes.clone());
        let look = spawn_blocking(move || {
            if scope.includes_config() {
                look_at_files(&workshop, &mut plan)?;
            }
            let may_have_vms = scope == ResetScope::All
                && plan.platform == Platform::MacOs
                && look_at_virtual_machines(&workshop, path.as_deref(), &mut plan);
            let may_have_users = [ResetScope::All, ResetScope::Sandbox].contains(&scope);
            plan.has_sandbox_users =
                may_have_users && plan.platform == Platform::MacOs && workshop.os.metadata(&sandbox).is_ok();
            Ok((plan, may_have_vms))
        });
        let (mut plan, may_have_vms) = look.await.map_err(ResetError::Broken).and_then(|found| found)?;
        if may_have_vms {
            self.look_at_images(&mut plan).await;
        }
        Ok(plan)
    }

    /// Removes what `plan` says. What cannot be removed does not end the reset, and is in the report.
    ///
    /// # Errors
    /// [`ResetError::Service`] when the daemon could not be removed: it would make again what is deleted after it.
    pub async fn execute(&self, plan: ResetPlan) -> Result<ResetReport, ResetError> {
        let mut report = ResetReport {
            left_behind: plan.problems.clone(),
            ..ResetReport::default()
        };
        // First the fleet, so that its instances go and nobody writes any state. Swift lets it go on when only the config
        // goes, with tokens that the user has removed and with a state that is deleted under it.
        if plan.is_daemon_alive {
            self.stop_fleet(&mut report).await;
        }
        if plan.scope.includes_daemon()
            && let Some(service) = &self.service
        {
            service.uninstall(&CancellationToken::new()).await?;
            report.completed.push(format!("removed the daemon {}", service.name()));
        }
        if plan.has_sandbox_users {
            match self.sandbox.run(&self.workshop.redactor).await {
                Ok(()) => report.completed.push("removed the sandbox users".to_owned()),
                Err(why) => report.left_behind.push(why),
            }
        } else if plan.scope == ResetScope::Sandbox {
            report.completed.push("no sandbox users installed".to_owned());
        }
        // Before the config and the state go, which say where Tart is and which images kinhin made.
        self.remove_images(&plan.images, &mut report).await;
        let (workshop, files) = (self.workshop.clone(), plan.config_files.clone());
        let kept = spawn_blocking(move || delete(&workshop, &files)).await;
        // The files go in two steps, and one line says whether both worked.
        let is_config_gone = kept.as_ref().is_ok_and(Vec::is_empty);
        report.left_behind.extend(kept.as_ref().err().map(ToString::to_string));
        report.left_behind.extend(kept.into_iter().flatten());
        // Before the state goes: the daemon has some of it open until then.
        if plan.scope.includes_config() && plan.is_daemon_alive {
            self.forget_setup(&mut report).await;
        }
        let workshop = self.workshop.clone();
        let wipe = spawn_blocking(move || {
            if plan.scope.includes_config() {
                wipe(&workshop, &plan, is_config_gone, &mut report);
            }
            let (scope, count) = (plan.scope.as_str(), report.left_behind.len());
            let items = counted(count, "item was", "items were");
            let text = format!("kinhin was reset (scope: {scope}), and {items} left behind");
            workshop.log.info("reset", &text);
            report
        });
        wipe.await.map_err(ResetError::Broken)
    }

    /// How many jobs the fleet runs now. None when the daemon does not say.
    async fn running_jobs(&self) -> usize {
        let status = self.daemon.status(false).await;
        let records = status.map(|status| status.records).unwrap_or_default();
        records.iter().filter(|record| record.phase == VmPhase::Busy).count()
    }

    /// Has a daemon that stays look for the config, which is gone, so that it waits for a new one.
    async fn forget_setup(&self, report: &mut ResetReport) {
        // It refuses, because there is no config. What counts is what it says then.
        let reloaded = self.daemon.command(RpcMethod::ReloadConfig, None).await;
        let is_gone = matches!(reloaded, Err(Error::ConnectionFailed { .. }));
        let answer = self.daemon.command(RpcMethod::HostInfo, None).await;
        let payload = answer.ok().and_then(|answer| answer.payload);
        let host = payload.and_then(|payload| serde_json::from_slice::<HostInfoReply>(payload.document()).ok());
        // Swift's has no answer to that and keeps what it has.
        if !is_gone && host.is_none_or(|host| host.setup_complete) {
            let text = "the daemon still has the old config and tokens in memory; `kinhin daemon restart` ends that";
            report.left_behind.push(text.to_owned());
        }
    }

    async fn stop_fleet(&self, report: &mut ResetReport) {
        match self.daemon.command(RpcMethod::Stop, None).await {
            Ok(_) => report.completed.push("stopped the fleet".to_owned()),
            // One without a fleet has nothing to stop.
            Err(Error::Rejected(why)) => {
                let text = format!("the daemon refused to stop: {why}");
                self.workshop.log.warn("reset", &text);
            }
            Err(error) => {
                let text = format!("could not stop the fleet ({error}); its instances may still be there");
                report.left_behind.push(text);
            }
        }
    }
}

/// The config, the tokens and the folder.
fn look_at_files(workshop: &Workshop, plan: &mut ResetPlan) -> Result<(), ResetError> {
    let (os, paths) = (&*workshop.os, &workshop.paths);
    if !is_own_folder(paths.support(), &workshop.home) {
        return Err(ResetError::NotOurFolder(paths.support().to_owned()));
    }
    let files = [paths.config(), paths.config_backup()].into_iter();
    plan.config_files = files.filter(|file| os.symlink_metadata(file).is_ok()).collect();
    if plan.scope == ResetScope::All {
        plan.cache_bytes = size(os, &paths.default_toolchain_cache());
    }
    let tokens = credentials::open(workshop.credentials.clone()).and_then(|store| store.list());
    match tokens {
        Ok(tokens) => plan.tokens = tokens,
        Err(error) => {
            let place = workshop.credentials.place();
            let text =
                format!("could not read {place} ({error}); stored tokens were not listed and may not be removed");
            plan.token_problem = Some(text);
        }
    }
    Ok(())
}

/// Whether a Mac may have VMs and images. Some of them only the Swift command removes.
fn look_at_virtual_machines(workshop: &Workshop, path: Option<&OsStr>, plan: &mut ResetPlan) -> bool {
    let configured = match workshop.config() {
        Ok(config) => config.guest.tart_path,
        Err(SetupError::NoConfig(_)) => None,
        Err(error) => {
            plan.config_error = Some(workshop.without_secrets(&error.to_string(), None));
            None
        }
    };
    let configured = configured.as_deref().map(Path::new);
    let has_tart = configured.is_some() || executable::find(&*workshop.os, "tart", None, path, &[]).is_some();
    if has_tart {
        let text = "this version cannot remove Tart VMs that an earlier daemon left, nor images that kinhin did not make; \
                    they stay. `kinhin cleanup --yes` before the reset removes the VMs that kinhin has a record of";
        plan.problems.push(text.to_owned());
    }
    has_tart
}

/// Whether `folder` can be emptied: it must not hold the user's home, as a wrong `KINHIN_SUPPORT_DIR` might. Not in Swift.
fn is_own_folder(folder: &Path, home: &Path) -> bool {
    let real = |path: &Path| std::fs::canonicalize(path).unwrap_or_else(|_| path.to_owned());
    // Also as they are written: a home that is not there has no real path.
    let holds_home = home.starts_with(folder) || real(home).starts_with(real(folder));
    folder.parent().is_some() && real(folder).parent().is_some() && !holds_home
}

/// The bytes in `folder`; nothing when it is empty or not there. What cannot be read does not count.
fn size(os: &dyn Os, folder: &Path) -> Option<u64> {
    let mut bytes = 0;
    let mut folders = vec![folder.to_owned()];
    while let Some(folder) = folders.pop() {
        for name in os.read_dir(&folder).unwrap_or_default() {
            let path = folder.join(name);
            match os.symlink_metadata(&path) {
                Ok(found) if found.kind == FileKind::Directory => folders.push(path),
                Ok(found) => bytes += found.size,
                Err(_) => {}
            }
        }
    }
    (bytes > 0).then_some(bytes)
}

/// Deletes `files`. Returns a line for each one that stays.
fn delete(workshop: &Workshop, files: &[PathBuf]) -> Vec<String> {
    let kept = files.iter().filter_map(|path| {
        let error = remove(&*workshop.os, path).err()?;
        let name = path.file_name().unwrap_or_default().display();
        Some(format!("could not delete {name}: {error}"))
    });
    kept.collect()
}

/// Removes the files beside the config, and the tokens after them.
fn wipe(workshop: &Workshop, plan: &ResetPlan, is_config_gone: bool, report: &mut ResetReport) {
    let (os, paths) = (&*workshop.os, &workshop.paths);
    let before = report.left_behind.len();
    let support = paths.support();
    let done = if plan.scope == ResetScope::All {
        match os.read_dir(support) {
            Ok(names) => {
                let files: Vec<_> = names.iter().map(|name| support.join(name)).collect();
                report.left_behind.extend(delete(workshop, &files));
            }
            Err(error) if error.kind() == ErrorKind::NotFound => {}
            Err(error) => report.left_behind.push(format!(
                "could not list {} ({error}); nothing in it was removed",
                support.display()
            )),
        }
        format!("emptied {}", support.display())
    } else {
        let kept = delete(workshop, &[paths.logs(), paths.state()]);
        report.left_behind.extend(kept);
        "removed config, logs and state".to_owned()
    };
    if is_config_gone && report.left_behind.len() == before {
        report.completed.push(done);
    }
    // Without its folder there is nothing to prepare, and doing it could bring back that of an older version.
    if os.metadata(support).is_ok() {
        for warning in prepare_support_directories(os, paths).warnings {
            workshop.log.warn("reset", &warning.to_string());
        }
    }
    wipe_tokens(workshop, plan, report);
}

/// They go last: when the files are gone, a token that is left is the only way back in, and must not go unnoticed.
fn wipe_tokens(workshop: &Workshop, plan: &ResetPlan, report: &mut ResetReport) {
    let wiped = credentials::open(workshop.credentials.clone()).and_then(|store| store.delete_all());
    match wiped {
        // The file with the tokens may have gone with the folder.
        Ok(removed) => report.completed.push(plan.tokens_gone(removed.len())),
        Err(error) => report.left_behind.push(format!(
            "the tokens in {} could not be removed ({error}); remove them with `kinhin auth clear`",
            workshop.credentials.place()
        )),
    }
}

/// Removes `path`, whatever it is. A link goes, and what it leads to stays. One that is gone is fine.
fn remove(os: &dyn Os, path: &Path) -> std::io::Result<()> {
    let removed = os.symlink_metadata(path).and_then(|found| match found.kind {
        FileKind::Directory => os.remove_dir_all(path),
        FileKind::Regular | FileKind::Symlink | FileKind::Other => os.remove_file(path),
    });
    match removed {
        Err(error) if error.kind() == ErrorKind::NotFound => Ok(()),
        removed => removed,
    }
}
