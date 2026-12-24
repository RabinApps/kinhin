//! What the commands about sandbox users read from this Mac, and what they change. `LiveSandboxUserSystem.swift`.
//!
//! Users and groups are asked of the system's own programs, by their full path and without a variable of the caller.

use std::collections::BTreeMap;
use std::fs::File;
use std::io::Cursor;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandRunner, failure_excerpt};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::ShellResult;
use tokio::runtime::Handle;
use tokio::task::spawn_blocking;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::super::RootHost;
use super::super::root_files::{Access, Done, RootFiles, UsersError, failed, refused};
use super::layout::{GROUP, PASSWD, SUDOERS};
use super::step::{Step, find_leftover};

/// How often the processes of a user are ended until none is left. One can start others meanwhile.
const KILLS: u32 = 50;
/// How long it waits in between.
const PAUSE: Duration = Duration::from_millis(100);

/// This Mac, for the commands about sandbox users.
#[derive(Clone)]
pub struct UsersMachine {
    /// Its disk, and who runs the command.
    pub root: RootHost,
    /// Runs the programs of the system.
    pub commands: Arc<dyn CommandRunner>,
    /// Masks what they say.
    pub redactor: Arc<LogRedactor>,
    /// This program, without links. The helper is beside it.
    pub kinhin: PathBuf,
}

/// What the system knows of a user. An installation that was cut off can leave one without some of it.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(super) struct Record {
    pub(super) id: Option<u32>,
    pub(super) group: Option<u32>,
    pub(super) home: Option<String>,
}

impl UsersMachine {
    /// Does `work` with the files of root, away from the threads that must not wait.
    pub(super) async fn files<T: Send + 'static>(
        &self,
        work: impl FnOnce(RootFiles<'_>) -> Done<T> + Send + 'static,
    ) -> Done<T> {
        let tree = Arc::clone(&self.root.tree);
        let working = spawn_blocking(move || work(RootFiles(&*tree)));
        // It fails only when the process ends.
        working.await.unwrap_or(refused("the work on the files was cut off"))
    }

    /// Runs a program of the system, whatever it returns.
    async fn run(&self, line: &[String]) -> Done<ShellResult> {
        let command = Command::new("/usr/bin/env", ["-i".to_owned()].iter().chain(line).cloned());
        let result = self.commands.run(&command, &CancellationToken::new()).await;
        result.map_err(|error| UsersError(format!("{}: {error}", line.join(" "))))
    }

    /// Runs one that has to succeed.
    async fn check(&self, line: &[String]) -> Done<ShellResult> {
        let result = self.run(line).await?;
        if result.exit_code == 0 {
            return Ok(result);
        }
        refused(format!(
            "{} failed: {}",
            line.join(" "),
            failure_excerpt(&result, &self.redactor)
        ))
    }

    /// What the system knows about `record`, such as `/Users/ann`. `None` when there is none.
    async fn attributes(&self, record: &str) -> Done<Option<BTreeMap<String, String>>> {
        let result = self
            .run(&["/usr/bin/dscl", "-plist", ".", "-read", record].map(str::to_owned))
            .await?;
        if result.exit_code != 0 {
            if result.stderr.contains("eDSRecordNotFound") {
                return Ok(None);
            }
            let why = failure_excerpt(&result, &self.redactor);
            return refused(format!("could not look up {record}: {why}"));
        }
        let read = parse_attributes(&result.stdout);
        read.map_or_else(
            || refused(format!("could not read the record {record}")),
            |read| Ok(Some(read)),
        )
    }

    /// The local user `name`.
    pub(super) async fn user(&self, name: &str) -> Done<Option<Record>> {
        let read = self.attributes(&format!("/Users/{name}")).await?;
        let number = |read: &BTreeMap<String, String>, name: &str| read.get(name)?.parse().ok();
        Ok(read.map(|read| Record {
            id: number(&read, "UniqueID"),
            group: number(&read, "PrimaryGroupID"),
            home: read.get("NFSHomeDirectory").cloned(),
        }))
    }

    /// The number of the group of the sandbox users, if there is one. An installation that was cut off can leave one without.
    pub(super) async fn group(&self) -> Done<Option<Option<u32>>> {
        let read = self.attributes(&format!("/Groups/{GROUP}")).await?;
        Ok(read.map(|read| read.get("PrimaryGroupID").and_then(|id| id.parse().ok())))
    }

    /// Whether somebody was added to that group.
    pub(super) async fn has_group_members(&self) -> Done<bool> {
        let read = self.attributes(&format!("/Groups/{GROUP}")).await?;
        let members = read.and_then(|read| read.get("GroupMembership").cloned());
        Ok(members.is_some_and(|members| !members.is_empty()))
    }

    /// Whether a user or a group has the number `id`, also one of a server that this Mac asks.
    pub(super) async fn is_id_taken(&self, id: u32) -> Done<bool> {
        let id = id.to_string();
        for (records, attribute) in [("/Users", "UniqueID"), ("/Groups", "PrimaryGroupID")] {
            let search = ["/usr/bin/dscl", "/Search", "-search", records, attribute, &id].map(str::to_owned);
            if !self.check(&search).await?.stdout.trim().is_empty() {
                return Ok(true);
            }
        }
        Ok(false)
    }

    /// Whether the user `id` runs something.
    pub(super) async fn has_processes(&self, id: u32) -> Done<bool> {
        let line = ["/usr/bin/pgrep", "-U", &id.to_string()].map(str::to_owned);
        match self.run(&line).await?.exit_code {
            0 => Ok(true),
            1 => Ok(false),
            code => refused(format!("{} ended with {code}", line.join(" "))),
        }
    }

    /// Carries `steps` out, one after the other, and tells each before.
    pub(super) async fn perform(&self, steps: &[Step], mut tell: impl FnMut(String) + Send) -> Done {
        for step in steps {
            tell(step.describe());
            self.take(step.clone()).await?;
        }
        Ok(())
    }

    async fn take(&self, step: Step) -> Done {
        match step {
            Step::Folder { path, access } => self.files(move |files| files.make_folder(&path, access)).await,
            Step::File { path, text, access } => {
                self.files(move |files| files.write(&path, &mut text.as_bytes(), access))
                    .await
            }
            Step::Passwd { text, .. } => {
                let access = Access::of_root(0o644);
                self.files(move |files| files.write(PASSWD, &mut text.as_bytes(), access))
                    .await
            }
            Step::Sudoers { text } => self.write_sudoers(text).await,
            Step::Copy { from, to } => {
                self.files(move |files| {
                    let mut program = File::open(&from).map_err(failed(format!("opening {}", from.display())))?;
                    files.write(to, &mut program, Access::of_root(0o755))
                })
                .await
            }
            Step::RemoveFile { path } => self.files(move |files| files.remove_file(&path)).await,
            Step::RemoveEmptyFolder { path } => self.files(move |files| files.remove_empty_folder(path)).await,
            Step::KillProcesses { id } => self.kill_processes(id, &step.commands()).await,
            Step::RemoveLeftovers { id, .. } => {
                for command in step.commands() {
                    // Each also fails when there is nothing to remove. What counts is whether something is left.
                    self.run(&command).await?;
                }
                let left = self.run(&find_leftover(id)).await?.stdout;
                let Some(left) = left.lines().next() else {
                    return Ok(());
                };
                refused(format!("{left} of the user {id} could not be removed"))
            }
            Step::CreateGroup { .. }
            | Step::CreateUser { .. }
            | Step::DeleteUser { .. }
            | Step::DeleteGroup
            | Step::RemoveTree { .. } => {
                for command in step.commands() {
                    self.check(&command).await?;
                }
                Ok(())
            }
        }
    }

    /// Swift ends them once and does not look whether that worked. The number of the user goes to somebody else later, who
    /// would have those processes then.
    async fn kill_processes(&self, id: u32, commands: &[Vec<String>]) -> Done {
        for _ in 0..KILLS {
            for command in commands {
                self.run(command).await?;
            }
            if !self.has_processes(id).await? {
                return Ok(());
            }
            sleep(PAUSE).await;
        }
        refused(format!("the processes of the user {id} do not end"))
    }

    async fn write_sudoers(&self, text: String) -> Done {
        let before = self.files(|files| files.read(SUDOERS)).await?;
        let machine = self.clone();
        let runtime = Handle::current();
        let written = self.files(move |files| {
            let access = Access::of_root(0o440);
            files.staged(SUDOERS, &mut text.as_bytes(), access, |staged| {
                // Before it is in its place: with a rule that `sudo` cannot read, nobody gets to be root any more.
                let line = ["/usr/sbin/visudo", "-cf", staged].map(str::to_owned);
                runtime.block_on(machine.check(&line)).map(drop)
            })
        });
        written.await?;
        let whole = self.check(&["/usr/sbin/visudo", "-c"].map(str::to_owned)).await;
        let Err(why) = whole else {
            return Ok(());
        };
        // Something else is wrong with the rules of this Mac. What worked before stays.
        let back = self.files(move |files| match before {
            Some(before) => files.write(SUDOERS, &mut before.as_bytes(), Access::of_root(0o440)),
            None => files.remove_file(SUDOERS),
        });
        back.await.and(Err(why))
    }
}

/// The members of a record, without what is in front of their names. `None` when it is no record.
fn parse_attributes(text: &str) -> Option<BTreeMap<String, String>> {
    let record = plist::Value::from_reader(Cursor::new(text)).ok()?;
    let members = record.as_dictionary()?.iter().map(|(name, values)| {
        let name = name.rsplit(':').next().unwrap_or_default().to_owned();
        let values = values
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(plist::Value::as_string);
        (name, values.collect::<Vec<_>>().join(" "))
    });
    Some(members.collect())
}
