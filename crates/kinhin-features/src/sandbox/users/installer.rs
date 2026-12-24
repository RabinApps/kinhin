//! `kinhin sandbox install` and `uninstall`. `SandboxUserInstaller.swift`.
//!
//! First it only reads, and makes a list of steps. `--dry-run` shows that list, and root carries out the same one. So an
//! installation that was cut off is completed by the next one.

use std::ops::RangeInclusive;
use std::sync::Arc;

use kinhin_core::file_lock::is_held;
use kinhin_core::os::{FileKind, Os};
use serde_json::json;
use tokio::task::spawn_blocking;

use super::super::HELPER_NAME;
use super::super::root_files::{Access, Done, ROOT, RootFiles, UsersError, refused};
use super::ephemeral::{PerTaskUser, removal};
use super::layout::{
    Account, FIRST_PERSON, GROUP, HELPER, LOCKS, MANIFEST, Manifest, PASSWD, POOL, POOL_IDS, PROGRAM, PROGRAMS,
    PoolMember, RUNS, SLOTS, SUDOERS, USERS_ROOT, USUAL_POOL, is_valid_owner, slot_file,
};
use super::machine::{Record, UsersMachine};
use super::step::Step;
use super::sudoers::{MARK, rules};

/// What `kinhin sandbox install` was given.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct InstallOptions {
    /// `--users`: how many users the pool gets.
    pub users: Option<u32>,
    /// `--dry-run`: only tells what it would do.
    pub is_dry_run: bool,
}

/// Installs and removes the sandbox users.
pub struct Installer {
    /// This Mac.
    pub machine: UsersMachine,
    /// Looks who holds a lock.
    pub os: Arc<dyn Os>,
    /// `SUDO_USER` and `SUDO_UID`: who called `sudo`. Without it, who runs the command.
    pub caller: Option<(String, u32)>,
}

/// What will be done, and what is left alone.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
struct Plan {
    steps: Vec<Step>,
    notes: Vec<String>,
}

/// The line about `account` in the list of users.
fn passwd_line(account: &Account) -> String {
    let Account {
        name, id, group, home, ..
    } = account;
    format!("{name}:*:{id}:{group}:kinhin sandbox:{home}:/usr/bin/false")
}

/// Whether what the system knows is `account`, or as much of it as an installation that was cut off leaves.
fn is_account(found: &Record, account: &Account) -> bool {
    found.id.is_none_or(|id| id == account.id)
        && found.group.is_none_or(|group| group == account.group)
        && found.home.as_ref().is_none_or(|home| *home == account.home)
}

/// What keeps a run from starting, of what an installation makes.
pub(super) fn missing_parts(files: RootFiles<'_>, manifest: &Manifest) -> Done<Vec<String>> {
    let mut missing = Vec::new();
    for program in [PROGRAM, HELPER] {
        let found = files.look(program)?;
        let is_roots =
            found.is_some_and(|held| held.kind == FileKind::Regular && held.owner == ROOT && held.mode & 0o022 == 0);
        if !is_roots {
            missing.push(format!("{program} is missing or not root's"));
        }
    }
    let listed = files.read(PASSWD)?.unwrap_or_default();
    for account in manifest.accounts() {
        let line = passwd_line(&account);
        if !listed.lines().any(|listed| listed == line) {
            missing.push(format!("{PASSWD} does not list {}", account.name));
        }
    }
    Ok(missing)
}

/// The change of the list of users from `text` to `lines`. `None` when there is none.
fn passwd_step(text: &str, lines: &[String]) -> Option<Step> {
    let before: Vec<_> = text.lines().map(str::to_owned).collect();
    let added: Vec<_> = lines.iter().filter(|line| !before.contains(line)).cloned().collect();
    let removed: Vec<_> = before.iter().filter(|line| !lines.contains(line)).cloned().collect();
    (!added.is_empty() || !removed.is_empty()).then(|| Step::Passwd {
        text: lines.iter().flat_map(|line| [line.as_str(), "\n"]).collect(),
        added,
        removed,
    })
}

/// The list of users. Without it nothing goes on: one with only our lines would take all others out.
fn passwd(files: RootFiles<'_>) -> Done<String> {
    let text = files.read(PASSWD)?.filter(|text| !text.is_empty());
    text.ok_or_else(|| UsersError(format!("{PASSWD} is not a file kinhin can read; nothing was changed")))
}

impl Installer {
    /// Makes the pool, the rule for `sudo` and the copy of kinhin, or repairs and extends what is there. Refuses a user, a group
    /// or a file with one of these names that kinhin did not make. Each step is told before it is done.
    ///
    /// # Errors
    ///
    /// When it is not root for a person, when something is in the way, or when a step fails. It can be run again then.
    pub async fn install(
        &self,
        options: InstallOptions,
        mut tell: impl FnMut(String) + Send,
    ) -> Result<(), UsersError> {
        let machine = &self.machine;
        let Some((owner, id)) = self
            .caller
            .clone()
            .filter(|(name, id)| is_valid_owner(name) && *id >= FIRST_PERSON)
        else {
            return refused("run this with sudo from your own account, not from a root shell");
        };
        let existing = machine.files(Manifest::load).await?;
        let is_update = existing.is_some();
        let (plan, count) = self.install_plan(existing, &owner, id, options.users).await?;
        self.carry_out(plan, "install", options.is_dry_run, &mut tell).await?;
        if !options.is_dry_run {
            let verb = if is_update { "updated" } else { "installed" };
            tell(format!(
                "{verb} {count} sandbox users for {owner}; check with `kinhin sandbox status`"
            ));
        }
        Ok(())
    }

    /// Removes what an installation made, and nothing that somebody changed since.
    ///
    /// # Errors
    ///
    /// While a task runs as one of the users, when it is not root, or when a step fails. It can be run again then.
    pub async fn uninstall(&self, is_dry_run: bool, mut tell: impl FnMut(String) + Send) -> Result<(), UsersError> {
        let plan = self.uninstall_plan().await?;
        self.carry_out(plan, "uninstall", is_dry_run, &mut tell).await
    }

    async fn carry_out(
        &self,
        plan: Plan,
        command: &str,
        is_dry_run: bool,
        tell: &mut (impl FnMut(String) + Send),
    ) -> Done {
        if is_dry_run && !plan.steps.is_empty() {
            tell(format!("`sudo kinhin sandbox {command}` would do this, as root:"));
            plan.steps.iter().for_each(|step| tell(step.describe()));
        } else if !plan.steps.is_empty() {
            let root = self.machine.root.require(&format!("sandbox {command}"));
            root.map_err(|why| UsersError(format!("{why} (--dry-run shows what it does)")))?;
            self.machine.perform(&plan.steps, &mut *tell).await?;
        }
        plan.notes.iter().for_each(|note| tell(format!("note: {note}")));
        Ok(())
    }

    async fn install_plan(
        &self,
        existing: Option<Manifest>,
        owner: &str,
        owner_id: u32,
        users: Option<u32>,
    ) -> Done<(Plan, usize)> {
        let machine = &self.machine;
        let helper = machine.kinhin.with_file_name(HELPER_NAME);
        if !helper.is_file() {
            // Nothing would run as these users without it.
            return refused(format!(
                "{} is missing, and without it a run cannot give up launchd",
                helper.display()
            ));
        }
        let there = existing
            .as_ref()
            .and_then(|manifest| u32::try_from(manifest.users.len()).ok());
        let count = users.or(there).unwrap_or(USUAL_POOL);
        if !POOL.contains(&count) {
            return refused(format!("the pool has {} to {} users", POOL.start(), POOL.end()));
        }
        let manifest = match existing {
            Some(manifest) => self.extended(manifest, owner, owner_id, 1..=count).await?,
            None => self.fresh(owner, owner_id, 1..=count).await?,
        };
        let listed = json!(manifest);
        let folder = |path: &str| Step::Folder {
            path: path.to_owned(),
            access: Access::of_root(0o755),
        };
        let mut steps = vec![
            folder(USERS_ROOT),
            // Before anything that it lists, so that what a cut-off installation made can be removed.
            Step::File {
                path: MANIFEST.to_owned(),
                text: format!("{listed}\n"),
                access: Access::of_root(0o644),
            },
            folder(LOCKS),
            folder(RUNS),
        ];
        if machine.group().await? != Some(Some(manifest.gid)) {
            steps.push(Step::CreateGroup { id: manifest.gid });
        }
        let accounts = manifest.accounts();
        for account in &accounts {
            let found = machine.user(&account.name).await?.unwrap_or_default();
            // macOS can refuse to write the home of a user again.
            if found.id.is_none() || found.group.is_none() || found.home.is_none() {
                steps.push(Step::CreateUser {
                    name: account.name.clone(),
                    id: account.id,
                    group: account.group,
                    home: account.home.clone(),
                });
            }
            steps.push(Step::Folder {
                path: account.home.clone(),
                access: Access {
                    owner: account.id,
                    group: account.group,
                    mode: 0o700,
                },
            });
            let lock = account.lock.clone();
            if machine.files(move |files| files.look(&lock)).await?.is_none() {
                steps.push(Step::File {
                    path: account.lock.clone(),
                    text: String::new(),
                    access: Access {
                        owner: owner_id,
                        group: ROOT,
                        mode: 0o600,
                    },
                });
            }
        }
        steps.push(folder(PROGRAMS));
        steps.push(Step::Copy {
            from: machine.kinhin.clone(),
            to: PROGRAM,
        });
        steps.push(Step::Copy {
            from: helper,
            to: HELPER,
        });
        steps.extend(listing(&machine.files(passwd).await?, &accounts)?);
        // Last, so that the rule never names a user who is not there.
        steps.push(Step::Sudoers {
            text: rules(owner, &accounts),
        });
        let notes = Vec::new();
        Ok((Plan { steps, notes }, accounts.len()))
    }

    /// Nothing of kinhin's is there. Nothing with one of its names may be there either.
    async fn fresh(&self, owner: &str, owner_id: u32, pool: RangeInclusive<u32>) -> Done<Manifest> {
        let machine = &self.machine;
        let mut taken = Vec::new();
        if machine.group().await?.is_some() {
            taken.push(format!("the group {GROUP}"));
        }
        for index in POOL {
            let name = format!("{GROUP}{index}");
            if machine.user(&name).await?.is_some() {
                taken.push(format!("the user {name}"));
            }
        }
        let files = machine.files(|files| Ok((files.look(SUDOERS)?.is_some(), !files.names(USERS_ROOT)?.is_empty())));
        let (has_rule, has_files) = files.await?;
        taken.extend(has_rule.then(|| SUDOERS.to_owned()));
        taken.extend(has_files.then(|| USERS_ROOT.to_owned()));
        if !taken.is_empty() {
            let taken = taken.join(", ");
            return refused(format!(
                "{taken} already exists and kinhin did not create it. Nothing was changed"
            ));
        }
        let manifest = Manifest {
            gid: self.free_id(&[]).await?,
            owner: owner.to_owned(),
            owner_id,
            users: Vec::new(),
            version: 1,
        };
        self.with_users(manifest, pool).await
    }

    async fn extended(&self, manifest: Manifest, owner: &str, id: u32, pool: RangeInclusive<u32>) -> Done<Manifest> {
        if (manifest.owner.as_str(), manifest.owner_id) != (owner, id) {
            return refused(format!(
                "the sandbox users are installed for {}. Uninstall them first",
                manifest.owner
            ));
        }
        let there = manifest.users.len();
        if manifest.users.iter().any(|user| !pool.contains(&user.index)) {
            return refused(format!("{there} users are installed. Uninstall to have fewer"));
        }
        // A group without a number is one that a cut-off installation left.
        if self
            .machine
            .group()
            .await?
            .flatten()
            .is_some_and(|group| group != manifest.gid)
        {
            return refused(format!("the group {GROUP} is not the one kinhin created"));
        }
        for account in manifest.accounts() {
            let found = self.machine.user(&account.name).await?;
            if found.is_some_and(|found| !is_account(&found, &account)) {
                let name = account.name;
                return refused(format!(
                    "the user {name} is not as kinhin created it. Uninstall, then install again"
                ));
            }
        }
        self.with_users(manifest, pool).await
    }

    /// `manifest` with a user for each number in `pool`.
    async fn with_users(&self, mut manifest: Manifest, pool: RangeInclusive<u32>) -> Done<Manifest> {
        for index in pool {
            if manifest.users.iter().any(|user| user.index == index) {
                continue;
            }
            let name = format!("{GROUP}{index}");
            if self.machine.user(&name).await?.is_some() {
                return refused(format!("the user {name} already exists and kinhin did not create it"));
            }
            let used = manifest.users.iter().map(|user| user.uid).chain([manifest.gid]);
            let uid = self.free_id(&used.collect::<Vec<_>>()).await?;
            manifest.users.push(PoolMember { index, uid });
        }
        Ok(manifest)
    }

    async fn free_id(&self, used: &[u32]) -> Done<u32> {
        for id in POOL_IDS.filter(|id| !used.contains(id)) {
            if !self.machine.is_id_taken(id).await? {
                return Ok(id);
            }
        }
        refused("no free number for a sandbox user or their group")
    }

    async fn uninstall_plan(&self) -> Done<Plan> {
        let machine = &self.machine;
        let is_root = machine.root.require("").is_ok();
        let Some(manifest) = machine.files(Manifest::load).await? else {
            let notes = vec!["no sandbox users are installed".to_owned()];
            return Ok(Plan {
                steps: Vec::new(),
                notes,
            });
        };
        let accounts = manifest.accounts();
        self.refuse_when_busy(&accounts).await?;
        let mut plan = Plan::default();
        // The rule goes first and the list last, so that it can be run again when it is cut off.
        match machine
            .files(|files| Ok((files.look(SUDOERS)?.is_some(), files.read(SUDOERS))))
            .await?
        {
            (false, _) => {}
            (true, Ok(Some(text))) if text.starts_with(MARK) => plan.steps.push(remove_file(SUDOERS)),
            // Only root can read it. Without root this is only a look at what would be done.
            (true, Err(_)) if !is_root => plan.steps.push(remove_file(SUDOERS)),
            _ => plan
                .notes
                .push(format!("{SUDOERS} was not written by kinhin and is left in place")),
        }
        self.remove_run_users(&manifest, is_root, &mut plan).await?;
        for account in &accounts {
            let found = machine.user(&account.name).await?;
            let is_ours = found.as_ref().is_none_or(|found| is_account(found, account));
            if is_ours {
                plan.steps.push(Step::KillProcesses { id: account.id });
            }
            // Only while the user is there: their number can have gone to somebody else since.
            if is_ours && found.is_some() {
                plan.steps.push(Step::RemoveLeftovers {
                    name: account.name.clone(),
                    id: account.id,
                });
            }
            let home = account.home.clone();
            if machine.files(move |files| files.look(&home)).await?.is_some() {
                plan.steps.push(Step::RemoveTree {
                    path: account.home.clone(),
                });
            }
            if !is_ours {
                let text = format!(
                    "the user {} is no longer the one kinhin created and is left in place",
                    account.name
                );
                plan.notes.push(text);
            } else if found.is_some() {
                plan.steps.push(Step::DeleteUser {
                    name: account.name.clone(),
                });
            }
        }
        if let Some(group) = machine.group().await? {
            if group.is_none_or(|group| group == manifest.gid) && !machine.has_group_members().await? {
                plan.steps.push(Step::DeleteGroup);
            } else {
                plan.notes
                    .push(format!("the group {GROUP} was changed by someone and is left in place"));
            }
        }
        let text = machine.files(passwd).await?;
        let ours: Vec<_> = accounts.iter().map(passwd_line).collect();
        let kept: Vec<_> = text
            .lines()
            .filter(|line| !ours.iter().any(|ours| ours == line))
            .map(str::to_owned)
            .collect();
        plan.steps.extend(passwd_step(&text, &kept));
        for path in [PROGRAMS, LOCKS] {
            if machine.files(move |files| files.look(path)).await?.is_some() {
                plan.steps.push(Step::RemoveTree { path: path.to_owned() });
            }
        }
        plan.steps.push(Step::RemoveEmptyFolder { path: RUNS });
        plan.steps.push(remove_file(MANIFEST));
        plan.steps.push(Step::RemoveEmptyFolder { path: USERS_ROOT });
        Ok(plan)
    }

    /// A run of the Swift version holds the lock of its user.
    async fn refuse_when_busy(&self, accounts: &[Account]) -> Done {
        let (os, all) = (Arc::clone(&self.os), accounts.to_vec());
        let looking = spawn_blocking(move || {
            let is_busy = |account: &Account| {
                let lock = std::path::Path::new(&account.lock);
                os.symlink_metadata(lock).is_ok() && is_held(&*os, lock)
            };
            let busy = all.iter().filter(|account| is_busy(account));
            busy.map(|account| account.name.clone()).collect::<Vec<_>>()
        });
        // It fails only when the process ends.
        refuse_busy(&looking.await.unwrap_or_default())
    }

    /// Swift removes the list of what it made while a run goes on. Its user then stays for good, because nothing says any more
    /// that it was kinhin's.
    async fn remove_run_users(&self, manifest: &Manifest, is_root: bool, plan: &mut Plan) -> Done {
        let machine = &self.machine;
        for slot in SLOTS {
            let path = slot_file(slot);
            if machine.files(move |files| files.look(&path)).await?.is_none() {
                continue;
            }
            let path = slot_file(slot);
            let text = machine.files(move |files| files.read(&path)).await;
            if text.is_err() && !is_root {
                plan.notes.push(format!("only root can read who is in slot {slot}"));
                continue;
            }
            let text = text?.unwrap_or_default();
            if !text.is_empty() {
                let user = PerTaskUser::parse(slot, &text).filter(|user| user.group == manifest.gid);
                let Some(user) = user else {
                    return refused(format!("slot {slot} does not hold a user that kinhin made"));
                };
                if machine.has_processes(user.id).await? {
                    return refuse_busy(&[user.name]);
                }
                plan.steps.extend(removal(machine, &user).await?);
            }
            plan.steps.push(remove_file(&slot_file(slot)));
        }
        Ok(())
    }
}

fn remove_file(path: &str) -> Step {
    Step::RemoveFile { path: path.to_owned() }
}

fn refuse_busy(names: &[String]) -> Done {
    if names.is_empty() {
        return Ok(());
    }
    refused(format!(
        "a task is running as {}. Wait for it, or stop it, first",
        names.join(", ")
    ))
}

/// Adds `accounts` to the list of users in `text`. A line with one of their names and something else in it is not ours.
fn listing(text: &str, accounts: &[Account]) -> Done<Option<Step>> {
    let ours: Vec<_> = accounts.iter().map(passwd_line).collect();
    let mut lines: Vec<_> = text
        .lines()
        .filter(|line| !ours.iter().any(|ours| ours == line))
        .map(str::to_owned)
        .collect();
    let is_other = |account: &&Account| lines.iter().any(|line| line.starts_with(&format!("{}:", account.name)));
    let others: Vec<_> = accounts
        .iter()
        .filter(is_other)
        .map(|account| account.name.as_str())
        .collect();
    if !others.is_empty() {
        return refused(format!("{PASSWD} already lists {} differently", others.join(", ")));
    }
    lines.extend(ours);
    Ok(passwd_step(text, &lines))
}
