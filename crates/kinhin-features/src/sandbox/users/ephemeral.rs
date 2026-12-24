//! What root does for the users of one run: makes one, runs a shell as one, and removes one. `EphemeralUserRoot.swift` and
//! `EphemeralUserCommand.swift`.
//!
//! `sudo` starts it, by a rule that names every command as a whole. A run has a slot, which is a number. Who is in it stands in
//! a file that only root can read, so a name never comes from the caller. Each command first sees that it runs as root, for the
//! user who installed the sandbox users.

use kinhin_core::os::FileKind;
use kinhin_core::tree::Held;

pub(crate) use super::layout::PerTaskUser;

use super::super::root_files::{Access, Done, RootFiles, UsersError, refused};
use super::UsersMachine;
use super::layout::{Manifest, RUN_IDS, RUNS, SLOTS, has_root_folder, slot_file};
use super::machine::Record;
use super::step::Step;
use super::sudoers::shell_as;

/// How often a name is chosen until one is free.
const TRIES: u32 = 16;

/// One command, as the rule for `sudo` writes it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EphemeralCommand {
    /// Makes a user, and prints one line about it.
    Create,
    /// Sees whether users can be made.
    Probe,
    /// Removes the user in a slot, with its processes and files.
    Remove(u32),
    /// Runs a shell as the user in a slot, which reads its script from the standard input.
    Run(u32),
}

impl EphemeralCommand {
    /// Reads the words after `sandbox ephemeral`. A number has to be written as the rule writes it: `1` and not `01`.
    #[must_use]
    pub fn parse(words: &[String]) -> Option<Self> {
        let slot = |word: &str| {
            let slot = word.parse().ok().filter(|slot| SLOTS.contains(slot));
            slot.filter(|slot: &u32| slot.to_string() == word)
        };
        let words: Vec<_> = words.iter().map(String::as_str).collect();
        match words[..] {
            ["create"] => Some(Self::Create),
            ["probe"] => Some(Self::Probe),
            ["remove", number] => slot(number).map(Self::Remove),
            ["run", number] => slot(number).map(Self::Run),
            _ => None,
        }
    }
}

/// What a command leaves to do for the program that `sudo` started.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum EphemeralEnd {
    /// Print this.
    Print(String),
    /// Become this command line.
    Become(Vec<String>),
}

/// The commands about the users of one run.
pub struct Ephemeral {
    /// This Mac.
    pub machine: UsersMachine,
    /// `SUDO_UID`: who called `sudo`.
    pub caller: Option<String>,
    /// Eight digits for a new name.
    pub digits: Box<dyn Fn() -> Option<String> + Send + Sync>,
}

impl Ephemeral {
    /// Does what `command` says.
    ///
    /// # Errors
    ///
    /// When this is not root for the user who installed the sandbox users, or something is not as kinhin made it.
    pub async fn run(&self, command: EphemeralCommand) -> Result<EphemeralEnd, UsersError> {
        let manifest = self.authorized().await?;
        let nothing = |()| EphemeralEnd::Print(String::new());
        match command {
            EphemeralCommand::Create => {
                let user = self.create(&manifest).await?;
                Ok(EphemeralEnd::Print(format!("{} {}", user.slot, user.record())))
            }
            EphemeralCommand::Probe => self.probe().await.map(nothing),
            EphemeralCommand::Remove(slot) => self.remove(&manifest, slot).await.map(nothing),
            EphemeralCommand::Run(slot) => self.shell(&manifest, slot).await.map(EphemeralEnd::Become),
        }
    }

    async fn authorized(&self) -> Done<Manifest> {
        self.machine.root.require("sandbox ephemeral").map_err(UsersError)?;
        let Some(manifest) = self.machine.files(Manifest::load).await? else {
            return refused("the sandbox users are not installed");
        };
        if self.caller != Some(manifest.owner_id.to_string()) {
            return refused("only the user the sandbox users were installed for may use them");
        }
        if !self.machine.files(|files| has_root_folder(files, RUNS)).await? {
            return refused(format!(
                "{RUNS} is missing or not a folder only root can change; run `sudo kinhin sandbox setup`"
            ));
        }
        Ok(manifest)
    }

    /// Makes a user in the first slot that is free. The number of the user follows from that of the slot, which only one caller
    /// can have. In Swift each looks for a free number by itself, so two at the same time can get the same one.
    async fn create(&self, manifest: &Manifest) -> Done<PerTaskUser> {
        // A home that is left belongs to its number, and must not come to the next user with it.
        let used = self
            .machine
            .files(|files| Ok(homes(files)?.into_iter().map(|(_, owner)| owner).collect::<Vec<_>>()));
        let used = used.await?;
        for slot in SLOTS {
            let id = id_of(slot);
            if used.contains(&id) || !self.claim(slot).await? {
                continue;
            }
            let made = match self.machine.is_id_taken(id).await {
                Ok(true) => None,
                Ok(false) => Some(self.make_user(manifest, slot).await),
                Err(error) => Some(Err(error)),
            };
            if let Some(Ok(user)) = made {
                return Ok(user);
            }
            // What stopped it is told. A user that cannot be removed again keeps the slot.
            let removed = self.remove(manifest, slot).await;
            made.map_or(removed, |made| made.map(drop))?;
        }
        refused("no slot is free for a user of one run")
    }

    /// Takes `slot`. `false` when somebody has it.
    async fn claim(&self, slot: u32) -> Done<bool> {
        let path = slot_file(slot);
        // Another caller can be faster after the look.
        let claiming = self
            .machine
            .files(move |files| Ok(files.look(&path)?.is_none() && files.claim(&path).is_ok()));
        claiming.await
    }

    async fn make_user(&self, manifest: &Manifest, slot: u32) -> Done<PerTaskUser> {
        for _ in 0..TRIES {
            let digits = (self.digits)().unwrap_or_default();
            let Some(user) = PerTaskUser::new(slot, &digits, id_of(slot), manifest.gid) else {
                return refused("no name could be made for a user of one run");
            };
            if self.machine.user(&user.name).await?.is_some() {
                continue;
            }
            let (name, id, group, home) = (user.name.clone(), user.id, user.group, user.home.clone());
            let private = Access {
                owner: id,
                group,
                mode: 0o700,
            };
            let made = self.take(vec![
                // First, so that what is made after it can always be removed again.
                Step::File {
                    path: slot_file(slot),
                    text: user.record(),
                    access: Access::of_root(0o600),
                },
                Step::CreateUser {
                    name,
                    id,
                    group,
                    home: home.clone(),
                },
                Step::Folder {
                    path: home,
                    access: private,
                },
            ]);
            made.await?;
            self.is_as_made(&user).await?;
            return Ok(user);
        }
        refused("no free name for a user of one run")
    }

    async fn is_as_made(&self, user: &PerTaskUser) -> Done {
        let (home, id) = (user.home.clone(), user.id);
        let found = self.machine.files(move |files| files.look(&home)).await?;
        let is_home = |held: &Held| held.kind == FileKind::Directory && held.owner == id;
        if self.machine.user(&user.name).await?.as_ref() == Some(&record_of(user))
            && found.as_ref().is_some_and(is_home)
        {
            return Ok(());
        }
        refused(format!("{} is not a user as kinhin makes them", user.name))
    }

    /// Who is in `slot`, or `None` when nobody is.
    async fn recorded(&self, manifest: &Manifest, slot: u32) -> Done<Option<PerTaskUser>> {
        let path = slot_file(slot);
        let Some(text) = self.machine.files(move |files| files.read(&path)).await? else {
            return Ok(None);
        };
        if text.is_empty() {
            return Ok(None);
        }
        let user = PerTaskUser::parse(slot, &text).filter(|user| user.group == manifest.gid);
        user.map_or_else(
            || refused(format!("slot {slot} does not hold a user that kinhin made")),
            |user| Ok(Some(user)),
        )
    }

    async fn shell(&self, manifest: &Manifest, slot: u32) -> Done<Vec<String>> {
        let Some(user) = self.recorded(manifest, slot).await? else {
            return refused(format!("nobody is in slot {slot}"));
        };
        self.is_as_made(&user).await?;
        Ok(shell_as(user.id, &user.name))
    }

    /// Fails when anything is left. The slot stays in use then.
    async fn remove(&self, manifest: &Manifest, slot: u32) -> Done {
        if let Some(user) = self.recorded(manifest, slot).await? {
            self.take(removal(&self.machine, &user).await?).await?;
            let home = user.home.clone();
            let left = self.machine.files(move |files| files.look(&home)).await?;
            if left.is_some() || self.machine.user(&user.name).await?.is_some() {
                return refused(format!("{} or its home could not be removed", user.name));
            }
        }
        self.take(vec![Step::RemoveFile { path: slot_file(slot) }]).await
    }

    /// Swift also finds a fault when a run goes on. Here only the user of a run that is over is one.
    async fn probe(&self) -> Done {
        // It has to answer at all.
        self.machine.user("root").await?;
        let mut left = Vec::new();
        for (home, owner) in self.machine.files(homes).await? {
            if !self.machine.has_processes(owner).await? {
                left.push(home);
            }
        }
        if left.is_empty() {
            return Ok(());
        }
        refused(format!("users of an earlier run are left: {}", left.join(", ")))
    }

    async fn take(&self, steps: Vec<Step>) -> Done {
        self.machine.perform(&steps, drop).await
    }
}

fn record_of(user: &PerTaskUser) -> Record {
    Record {
        id: Some(user.id),
        group: Some(user.group),
        home: Some(user.home.clone()),
    }
}

/// The number of the user in `slot`.
const fn id_of(slot: u32) -> u32 {
    RUN_IDS.start().saturating_add(slot).saturating_sub(*SLOTS.start())
}

/// The homes of the users of one run, each with the number of its owner.
fn homes(files: RootFiles<'_>) -> Done<Vec<(String, u32)>> {
    let mut homes = Vec::new();
    for name in files.names(RUNS)?.into_iter().filter(|name| !name.starts_with("slot-")) {
        let held = files.look(&format!("{RUNS}/{name}"))?;
        homes.extend(held.map(|held| (name, held.owner)));
    }
    Ok(homes)
}

/// What removes `user`, once it is certain that it is one of kinhin's.
pub(super) async fn removal(machine: &UsersMachine, user: &PerTaskUser) -> Done<Vec<Step>> {
    let mut steps = Vec::new();
    if let Some(found) = machine.user(&user.name).await? {
        let expected = record_of(user);
        // One that was cut off while it was made lacks some of it.
        let is_ours = found.id.is_none_or(|id| Some(id) == expected.id)
            && found.group.is_none_or(|group| Some(group) == expected.group)
            && found.home.is_none_or(|home| Some(home) == expected.home);
        if !is_ours {
            return refused(format!("{} is not a user as kinhin makes them, so it stays", user.name));
        }
        // Only a number of kinhin's own is ever used here, so no process of root or of a person ends.
        steps.push(Step::KillProcesses { id: user.id });
        steps.push(Step::RemoveLeftovers {
            name: user.name.clone(),
            id: user.id,
        });
        steps.push(Step::DeleteUser {
            name: user.name.clone(),
        });
    }
    let home = user.home.clone();
    if let Some(held) = machine.files(move |files| files.look(&home)).await? {
        // Root's own when it was cut off before the user got it.
        if held.kind != FileKind::Directory || ![0, user.id].contains(&held.owner) {
            return refused(format!(
                "{} is not the home of a user of one run, so it stays",
                user.home
            ));
        }
        // Before the user is gone: until then the number is taken.
        let at = steps.len().saturating_sub(1);
        steps.insert(
            at,
            Step::RemoveTree {
                path: user.home.clone(),
            },
        );
    }
    Ok(steps)
}
