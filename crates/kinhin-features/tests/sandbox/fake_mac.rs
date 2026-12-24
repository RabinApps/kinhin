//! A Mac with sandbox users that only pretends: its users and groups are in memory, and its disk is a folder in which
//! nobody has to be root. `sudo` runs the real code of the commands that root runs.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::fs::{self, Permissions};
use std::io::ErrorKind;
use std::os::unix::fs::{PermissionsExt, symlink};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, MutexGuard, Weak};

use async_trait::async_trait;
use kinhin_config::{CaFileError, FileId, HostProbe, Machine};
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_domain::ShellResult;
use kinhin_features::sandbox::{
    Ephemeral, EphemeralCommand, EphemeralEnd, InstallOptions, Installer, RootHost, SRT_VERSION, Sandbox, SandboxUsers,
    UsersMachine,
};
use kinhin_testkit::tree::FakeTree;
use tokio_util::sync::CancellationToken;

use crate::rig::{Rig, redactor};

/// The one who installed the users.
pub const ANN: u32 = 501;
const PASSWD: &str = "nobody:*:-2:-2:Unprivileged User:/var/empty:/usr/bin/false\nroot:*:0:0:root:/var/root:/bin/sh\n";

/// What a shell of the user of a run does.
pub enum Shell {
    /// Prints this and ends with this code.
    Ends(i32, String),
    /// Goes on until its user has no processes any more.
    GoesOn,
    /// Goes on for ever.
    Hangs,
}

type Record = BTreeMap<String, String>;

#[derive(Default)]
pub struct State {
    pub users: BTreeMap<String, Record>,
    pub groups: BTreeMap<String, Record>,
    /// Who runs something.
    pub processes: BTreeSet<u32>,
    /// Whether processes go on after they were killed.
    pub is_stubborn: bool,
    /// Who has files in the shared folders that nothing removes.
    pub leftovers: BTreeSet<u32>,
    /// Every command line.
    pub calls: Vec<String>,
    /// What commands with such a part answer instead.
    pub answers: Vec<(&'static str, ShellResult)>,
    /// How many commands start until one does not.
    pub failure: Option<usize>,
    /// What each shell of a user read.
    pub scripts: Vec<String>,
    pub shells: VecDeque<Shell>,
    /// `SUDO_UID`.
    pub caller: Option<String>,
    /// The names of the next users of runs.
    pub digits: VecDeque<&'static str>,
}

pub struct FakeMac {
    pub rig: Rig,
    pub tree: Arc<FakeTree>,
    state: Mutex<State>,
    me: Weak<FakeMac>,
}

/// The links of the disk in a folder.
struct Below(PathBuf);

impl HostProbe for Below {
    fn is_time_zone(&self, _: &str) -> bool {
        false
    }

    fn check_ca_file(&self, _: &str) -> Result<(), CaFileError> {
        Ok(())
    }

    fn file_id(&self, _: &str) -> Option<FileId> {
        None
    }

    fn resolve_links(&self, path: &str) -> String {
        if path.starts_with(self.0.to_str().unwrap()) {
            return Machine.resolve_links(path);
        }
        let real = fs::canonicalize(self.0.join(path.trim_start_matches('/')));
        real.map_or(path.to_owned(), |real| {
            format!("/{}", real.strip_prefix(&self.0).unwrap().display())
        })
    }
}

pub fn result(exit_code: i32, stdout: &str, stderr: &str) -> ShellResult {
    ShellResult {
        exit_code,
        stdout: stdout.to_owned(),
        stderr: stderr.to_owned(),
    }
}

fn plist(record: &Record) -> String {
    let member = |(name, value): (&String, &String)| {
        format!("<key>dsAttrTypeStandard:{name}</key><array><string>{value}</string></array>")
    };
    let members: Vec<_> = record.iter().map(member).collect();
    format!(
        "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict>{}</dict></plist>",
        members.concat()
    )
}

impl FakeMac {
    /// Nothing is installed, and all programs are there.
    pub fn new() -> Arc<Self> {
        let rig = Rig::mac([]);
        let top = rig.folder.path().to_owned();
        let write = |path: &str, text: &str| {
            let path = top.join(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(&path, text).unwrap();
            fs::set_permissions(&path, Permissions::from_mode(0o755)).unwrap();
        };
        for folder in [
            "private/var",
            "private/etc/sudoers.d",
            "opt/homebrew/bin",
            "opt/homebrew/lib/srt/dist",
        ] {
            fs::create_dir_all(top.join(folder)).unwrap();
        }
        write("private/etc/passwd", PASSWD);
        for program in [
            "app/kinhin",
            "app/kinhin-macos-helper",
            "opt/homebrew/bin/node",
            "opt/homebrew/bin/rg",
        ] {
            write(program, program);
        }
        write("usr/bin/sandbox-exec", "");
        write("opt/homebrew/lib/srt/dist/cli.js", "");
        let package = format!(r#"{{"version": "{SRT_VERSION}"}}"#);
        write("opt/homebrew/lib/srt/package.json", &package);
        symlink("../lib/srt/dist/cli.js", top.join("opt/homebrew/bin/srt")).unwrap();
        for folder in [
            "",
            "private",
            "private/var",
            "private/etc",
            "private/etc/sudoers.d",
            "opt",
            "opt/homebrew",
        ] {
            fs::set_permissions(top.join(folder), Permissions::from_mode(0o755)).unwrap();
        }
        rig.os.serve_below(&top);
        rig.runner
            .on("--version", [kinhin_testkit::command::Reply::says("v24.1.0\n")]);
        let root = [("UniqueID", "0")].map(|(name, value)| (name.to_owned(), value.to_owned()));
        let state = State {
            users: BTreeMap::from([("root".to_owned(), BTreeMap::from(root))]),
            caller: Some(ANN.to_string()),
            ..State::default()
        };
        Arc::new_cyclic(|me| Self {
            tree: Arc::new(FakeTree::new(&top, Some((0, 0)))),
            rig,
            state: Mutex::new(state),
            me: me.clone(),
        })
    }

    /// The users are there, for Ann.
    pub async fn installed() -> Arc<Self> {
        let mac = Self::new();
        mac.installer(0)
            .install(InstallOptions::default(), |_| {})
            .await
            .unwrap();
        mac
    }

    pub fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap()
    }

    /// How many users and groups there are.
    pub fn counts(&self) -> (usize, usize) {
        let state = self.state();
        (state.users.len(), state.groups.len())
    }

    pub fn at(&self, path: &str) -> PathBuf {
        self.rig.folder.path().join(path.trim_start_matches('/'))
    }

    pub fn machine(&self, effective_user: u32) -> UsersMachine {
        UsersMachine {
            root: RootHost {
                tree: self.tree.clone(),
                effective_user,
            },
            commands: self.me.upgrade().unwrap(),
            redactor: redactor(),
            kinhin: self.at("app/kinhin"),
        }
    }

    pub fn installer(&self, effective_user: u32) -> Installer {
        Installer {
            machine: self.machine(effective_user),
            os: self.rig.os.clone(),
            caller: Some(("ann".to_owned(), ANN)),
        }
    }

    pub fn ephemeral(&self) -> Ephemeral {
        let me = self.me.upgrade().unwrap();
        Ephemeral {
            machine: self.machine(0),
            caller: self.state().caller.clone(),
            digits: Box::new(move || me.state().digits.pop_front().map(str::to_owned)),
        }
    }

    pub fn users(&self) -> SandboxUsers {
        let sandbox = Sandbox {
            commands: self.me.upgrade().unwrap(),
            probe: Arc::new(Below(self.rig.folder.path().to_owned())),
            ..self.rig.sandbox.clone()
        };
        SandboxUsers {
            sandbox,
            machine: self.machine(ANN),
        }
    }

    /// The homes of the users of runs, and the files of their slots.
    pub fn runs(&self) -> Vec<String> {
        let entries = fs::read_dir(self.at("private/var/kinhin-sandbox/runs")).unwrap();
        let mut names: Vec<_> = entries
            .map(|entry| entry.unwrap().file_name().into_string().unwrap())
            .collect();
        names.sort();
        names
    }

    fn records(
        &self,
        record: &str,
        then: impl FnOnce(&mut BTreeMap<String, Record>, String) -> ShellResult,
    ) -> ShellResult {
        let state = &mut *self.state();
        let (kind, name) = record.trim_start_matches('/').split_once('/').unwrap();
        let records = if kind == "Users" {
            &mut state.users
        } else {
            &mut state.groups
        };
        then(records, name.to_owned())
    }

    fn dscl(&self, words: &[&str]) -> ShellResult {
        let done = || result(0, "", "");
        let unknown = || result(56, "", "<dscl_cmd> DS Error: -14136 (eDSRecordNotFound)");
        match *words {
            [".", "-create", record] => self.records(record, |records, name| {
                records.entry(name).or_default();
                done()
            }),
            [".", "-create", record, attribute, value] => self.records(record, |records, name| {
                records
                    .get_mut(&name)
                    .unwrap()
                    .insert(attribute.to_owned(), value.to_owned());
                done()
            }),
            ["-plist", ".", "-read", record] => self.records(record, |records, name| {
                records
                    .get(&name)
                    .map_or_else(unknown, |record| result(0, &plist(record), ""))
            }),
            [".", "-delete", record] => self.records(record, |records, name| {
                records.remove(&name).map_or_else(unknown, |_| done())
            }),
            ["/Search", "-search", records, attribute, id] => {
                let state = self.state();
                let records = if records == "/Users" {
                    &state.users
                } else {
                    &state.groups
                };
                let has_it = |record: &Record| record.get(attribute).is_some_and(|value| value == id);
                let found: Vec<_> = records.iter().filter(|(_, record)| has_it(record)).collect();
                let lines: Vec<_> = found
                    .iter()
                    .map(|(name, _)| format!("{name}\t\t{attribute} = ({id})\n"))
                    .collect();
                result(0, &lines.concat(), "")
            }
            _ => panic!("dscl {words:?}"),
        }
    }

    async fn sudo(&self, words: &[&str], command: &Command, on_text: &mut OnText<'_>) -> ShellResult {
        let words: Vec<_> = words.iter().map(ToString::to_string).collect();
        let command_of_root = EphemeralCommand::parse(&words).unwrap();
        let shell = match self.ephemeral().run(command_of_root).await {
            Ok(EphemeralEnd::Print(text)) => return result(0, &text, ""),
            Ok(EphemeralEnd::Become(shell)) => shell,
            Err(error) => return result(1, "", &error.to_string()),
        };
        let id: u32 = shell[2].parse().unwrap();
        let script = command.input.as_ref().unwrap().expose().clone();
        let next = {
            let mut state = self.state();
            state.scripts.push(String::from_utf8(script).unwrap());
            state.processes.insert(id);
            state.shells.pop_front().unwrap()
        };
        match next {
            Shell::Ends(code, text) => {
                self.state().processes.remove(&id);
                on_text(&text);
                result(code, &text, "")
            }
            Shell::GoesOn => {
                while self.state().processes.contains(&id) {
                    tokio::task::yield_now().await;
                }
                result(137, "", "")
            }
            Shell::Hangs => std::future::pending().await,
        }
    }
}

#[async_trait]
impl CommandRunner for FakeMac {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_text: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let program = command.program.to_str().unwrap();
        let words: Vec<_> = std::iter::once(program)
            .chain(command.arguments.iter().map(String::as_str))
            .collect();
        let line = words.join(" ");
        {
            let mut state = self.state();
            state.calls.push(line.clone());
            let failure = state.failure.take();
            state.failure = failure.and_then(|working| working.checked_sub(1));
            if failure == Some(0) {
                return Err(CommandError::Wait(ErrorKind::Other.into()));
            }
            let answer = state.answers.iter().find(|(part, _)| line.contains(part));
            if let Some((_, answer)) = answer {
                return Ok(answer.clone());
            }
        }
        let id = |id: &str| id.parse::<u32>().unwrap();
        Ok(match *words {
            ["/usr/bin/env", "-i", "/usr/bin/dscl", ref words @ ..] => self.dscl(words),
            ["/usr/bin/env", "-i", "/usr/bin/pkill", "-9", "-U", user] => {
                let mut state = self.state();
                let is_there = state.processes.contains(&id(user));
                if !state.is_stubborn {
                    state.processes.remove(&id(user));
                }
                result(i32::from(!is_there), "", "")
            }
            ["/usr/bin/env", "-i", "/usr/bin/pgrep", "-U", user] => {
                let is_there = self.state().processes.contains(&id(user));
                result(i32::from(!is_there), "", "")
            }
            [
                "/usr/bin/env",
                "-i",
                "/usr/bin/find",
                ..,
                "-user",
                user,
                "-print",
                "-quit",
            ] => {
                let is_there = self.state().leftovers.contains(&id(user));
                result(0, if is_there { "/private/tmp/left\n" } else { "" }, "")
            }
            ["/usr/bin/env", "-i", "/bin/rm", "-rf", "-x", path] => {
                fs::remove_dir_all(self.at(path)).unwrap();
                result(0, "", "")
            }
            [
                "/usr/bin/env",
                "-i",
                "/usr/bin/sudo",
                "-n",
                "/private/var/kinhin-sandbox/bin/kinhin",
                "sandbox",
                "ephemeral",
                ref words @ ..,
            ] => {
                assert_eq!(command.directory.as_deref(), Some(Path::new("/")));
                self.sudo(words, command, on_text).await
            }
            [
                "/usr/bin/env",
                "-i",
                "/usr/bin/crontab" | "/usr/bin/find" | "/usr/bin/chflags" | "/usr/sbin/visudo",
                ..,
            ] => result(0, "", ""),
            _ => return self.rig.runner.stream(command, cancel, on_text).await,
        })
    }
}
