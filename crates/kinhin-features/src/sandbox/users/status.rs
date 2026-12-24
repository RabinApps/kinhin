//! Whether tasks can run as sandbox users here. `SandboxUserStatus.swift`.
//!
//! A run asks the same questions, so what `kinhin sandbox status` says and what a run does cannot disagree.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::file_lock::is_held;
use kinhin_core::os::FileKind;
use tokio::task::spawn_blocking;

use super::super::root_files::{Done, UsersError};
use super::super::{Sandbox, Tools, text};
use super::installer::missing_parts;
use super::layout::{Account, INSTALL_USERS, Manifest, SUDOERS};
use super::machine::{Record, UsersMachine};
use super::provisioner::Provisioner;
use super::tools::{ADVICE, MOST_FILES, Reach, locate_for_users};
use crate::tasks::SandboxProblem;

/// One user of the pool.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PoolUser {
    /// Its name.
    pub name: String,
    /// Its number.
    pub id: u32,
    /// Whether a run of the Swift version has it now.
    pub is_busy: bool,
}

/// Whether `isolation: strict` tasks can run in the sandbox here.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct UsersStatus {
    /// Whether the users are installed.
    pub is_installed: bool,
    /// For whom.
    pub owner: Option<String>,
    /// Those of the pool.
    pub users: Vec<PoolUser>,
    /// What keeps a run from starting, of what an installation makes.
    pub problems: Vec<String>,
    /// What keeps them from the programs of the sandbox.
    pub tool_problems: Vec<String>,
    /// Whether root makes users for single runs. `None` when nobody asked.
    pub makes_users: Option<bool>,
    /// The command that repairs it, when one does.
    pub fix: Option<&'static str>,
}

impl UsersStatus {
    /// Whether a run can start.
    #[must_use]
    pub const fn is_ok(&self) -> bool {
        self.is_installed && self.problems.is_empty() && self.tool_problems.is_empty()
    }
}

/// The sandbox users of this Mac, for the user who runs kinhin.
#[derive(Clone)]
pub struct SandboxUsers {
    /// The sandbox of this machine.
    pub sandbox: Sandbox,
    /// The users of this machine.
    pub machine: UsersMachine,
}

/// Why `program` is of no use to them.
fn tool_problem(sandbox: &Sandbox, name: &str) -> Option<String> {
    let Some(program) = locate_for_users(Arc::clone(&sandbox.os))(name) else {
        return Some(format!(
            "{name} is not installed where the sandbox users can reach it (/usr/local or /opt/homebrew)"
        ));
    };
    let resolve = |path: &Path| PathBuf::from(sandbox.probe.resolve_links(&text(path)));
    let reach = Reach {
        os: &*sandbox.os,
        resolve: &resolve,
        most_files: MOST_FILES,
    };
    let why = if name == "srt" {
        reach.problem_with_package(&program)
    } else {
        reach.problem(&program)
    };
    why.map(|why| format!("{name}: {why}"))
}

impl SandboxUsers {
    /// What makes the users of single runs.
    pub(crate) fn provisioner(&self) -> Provisioner {
        Provisioner {
            commands: Arc::clone(&self.machine.commands),
            redactor: Arc::clone(&self.machine.redactor),
        }
    }

    /// What keeps the users from the programs of the sandbox.
    async fn tool_problems(&self) -> Vec<String> {
        let sandbox = self.sandbox.clone();
        let looking = spawn_blocking(move || {
            let problems = ["node", "rg", "srt"]
                .into_iter()
                .filter_map(|name| tool_problem(&sandbox, name));
            problems.collect()
        });
        // It fails only when the process ends.
        looking.await.unwrap_or_default()
    }

    /// The programs for a run, or why none can start.
    pub(crate) async fn tools(&self) -> Result<Tools, SandboxProblem> {
        let separate = |UsersError(detail)| SandboxProblem::SeparateUser { detail };
        let manifest = self.machine.files(Manifest::load).await.map_err(separate)?;
        let install_command = INSTALL_USERS.to_owned();
        let Some(manifest) = manifest else {
            return Err(SandboxProblem::UsersNotInstalled { install_command });
        };
        if manifest.owner_id != self.machine.root.effective_user {
            let owner = manifest.owner;
            return Err(SandboxProblem::UsersWrongOwner { owner });
        }
        let missing = self.machine.files(move |files| missing_parts(files, &manifest)).await;
        if !missing.map_err(separate)?.is_empty() {
            return Err(SandboxProblem::UsersNeedReinstall { install_command });
        }
        let problems = self.tool_problems().await;
        if !problems.is_empty() {
            let detail = format!("{ADVICE}: {}", problems.join("; "));
            return Err(SandboxProblem::Requirement { detail });
        }
        let sandbox = Sandbox {
            locate: locate_for_users(Arc::clone(&self.sandbox.os)),
            ..self.sandbox.clone()
        };
        sandbox.tools().await
    }

    /// Why no run can start, if none can.
    pub async fn problem(&self) -> Option<SandboxProblem> {
        self.tools().await.err()
    }

    /// Whether a run can start. With `asks_root` it also asks through `sudo` whether root still makes users.
    pub async fn status(&self, asks_root: bool) -> UsersStatus {
        let mut status = UsersStatus::default();
        let manifest = match self.machine.files(Manifest::load).await {
            Ok(Some(manifest)) => manifest,
            Ok(None) => {
                status.fix = Some(INSTALL_USERS);
                return status;
            }
            Err(UsersError(why)) => {
                status.problems.push(why);
                return status;
            }
        };
        status.is_installed = true;
        status.owner = Some(manifest.owner.clone());
        if manifest.owner_id != self.machine.root.effective_user {
            let why = format!("the sandbox users are installed for {}, not for you", manifest.owner);
            status.problems.push(why);
            return status;
        }
        let listed = manifest.clone();
        let parts = self.machine.files(move |files| {
            let mut missing = missing_parts(files, &listed)?;
            if files.look(SUDOERS)?.is_none() {
                missing.push(format!("the sudoers rule {SUDOERS} is missing"));
            }
            Ok(missing)
        });
        status.problems = parts.await.unwrap_or_else(|UsersError(why)| vec![why]);
        for account in manifest.accounts() {
            let found = self.pool_user(&account, manifest.owner_id).await;
            let (is_busy, problems) = found.unwrap_or_else(|UsersError(why)| (false, vec![why]));
            status.problems.extend(problems);
            status.users.push(PoolUser {
                name: account.name,
                id: account.id,
                is_busy,
            });
        }
        if asks_root {
            let probed = self.provisioner().probe().await;
            status.makes_users = Some(probed.is_ok());
            status.problems.extend(probed.err());
        }
        if !status.problems.is_empty() {
            status.fix = Some(INSTALL_USERS);
        }
        status.tool_problems = self.tool_problems().await;
        status
    }

    /// Whether `account` is in use, and what is wrong with it.
    async fn pool_user(&self, account: &Account, owner: u32) -> Done<(bool, Vec<String>)> {
        let record = self.machine.user(&account.name).await?;
        let expected = Record {
            id: Some(account.id),
            group: Some(account.group),
            home: Some(account.home.clone()),
        };
        let (os, account) = (Arc::clone(&self.sandbox.os), account.clone());
        let look = self.machine.files(move |files| {
            let mut problems = Vec::new();
            let Account {
                name, id, home, lock, ..
            } = &account;
            if record != Some(expected) {
                problems.push(format!("the user {name} is missing or changed"));
            }
            let is_home = |held: kinhin_core::tree::Held| {
                held.kind == FileKind::Directory && held.owner == *id && held.mode & 0o777 == 0o700
            };
            if !files.look(home)?.is_some_and(is_home) {
                problems.push(format!("{home} is missing or not private to {name}"));
            }
            let is_lock = |held: kinhin_core::tree::Held| held.kind == FileKind::Regular && held.owner == owner;
            let has_lock = files.look(lock)?.is_some_and(is_lock);
            if !has_lock {
                problems.push(format!("{lock} is missing or not yours"));
            }
            Ok((has_lock && is_held(&*os, Path::new(lock)), problems))
        });
        look.await
    }
}
