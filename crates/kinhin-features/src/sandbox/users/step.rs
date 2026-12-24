//! What root does, one step after the other. `SandboxInstallStep` of `SandboxUserSystem.swift`.
//!
//! A step is described and carried out from the same value, so `--dry-run` shows what really happens.

use std::path::PathBuf;

use super::super::root_files::Access;
use super::layout::{GROUP, PASSWD, SUDOERS};

/// Folders in which every user can make files.
const SHARED_FOLDERS: [&str; 3] = ["/private/tmp", "/private/var/tmp", "/Users/Shared"];

/// One thing that root does.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Step {
    /// Makes a folder, or sets the rights of the one that is there.
    Folder {
        path: String,
        access: Access,
    },
    /// Writes a file as a whole.
    File {
        path: String,
        text: String,
        access: Access,
    },
    /// Writes the rules for `sudo`, once `visudo` has accepted them.
    Sudoers {
        text: String,
    },
    /// Writes the list of users as a whole. Only the lines that change are shown.
    Passwd {
        text: String,
        added: Vec<String>,
        removed: Vec<String>,
    },
    /// Copies a program of this kinhin to where only root can change it.
    Copy {
        from: PathBuf,
        to: &'static str,
    },
    CreateGroup {
        id: u32,
    },
    CreateUser {
        name: String,
        id: u32,
        group: u32,
        home: String,
    },
    /// Ends every process of a user, and fails when one is left.
    KillProcesses {
        id: u32,
    },
    /// Removes the crontab of a user, and its files in the folders that all share. Fails when one is left.
    RemoveLeftovers {
        name: String,
        id: u32,
    },
    DeleteUser {
        name: String,
    },
    DeleteGroup,
    RemoveFile {
        path: String,
    },
    /// Removes a folder and all in it, through no link and on no other disk.
    RemoveTree {
        path: String,
    },
    /// Removes a folder in which nothing is any more.
    RemoveEmptyFolder {
        path: &'static str,
    },
}

fn line(words: &[&str]) -> Vec<String> {
    words.iter().map(ToString::to_string).collect()
}

/// Looks through the shared folders for files of the user `id`, and does `then` with them.
fn find_shared(id: &str, then: &[&str]) -> Vec<String> {
    let parts: [&[&str]; 4] = [
        &["/usr/bin/find", "-P"],
        &SHARED_FOLDERS,
        &["-mindepth", "1", "-user", id],
        then,
    ];
    line(&parts.concat())
}

/// Prints one file that the user `id` still has in the shared folders.
pub(super) fn find_leftover(id: u32) -> Vec<String> {
    find_shared(&id.to_string(), &["-print", "-quit"])
}

impl Step {
    /// The programs of the system that it runs. None for one that only changes files.
    pub(super) fn commands(&self) -> Vec<Vec<String>> {
        let create = |record: &str, values: &[(&str, &str)]| {
            let dscl = ["/usr/bin/dscl", ".", "-create", record];
            let mut commands = vec![line(&dscl)];
            commands.extend(
                values
                    .iter()
                    .map(|(name, value)| [line(&dscl), line(&[name, value])].concat()),
            );
            commands
        };
        match self {
            Self::CreateGroup { id } => {
                let id = id.to_string();
                let values = [
                    ("PrimaryGroupID", id.as_str()),
                    ("RealName", "kinhin sandbox"),
                    ("Password", "*"),
                ];
                create(&format!("/Groups/{GROUP}"), &values)
            }
            Self::CreateUser { name, id, group, home } => {
                let (id, group) = (id.to_string(), group.to_string());
                let full_name = format!("kinhin sandbox user ({name})");
                let values = [
                    ("UniqueID", id.as_str()),
                    ("PrimaryGroupID", &group),
                    ("UserShell", "/usr/bin/false"),
                    ("RealName", &full_name),
                    ("IsHidden", "1"),
                    // No password gives this.
                    ("Password", "*"),
                    // The last one: a user with a home has all the rest, so a second installation leaves it alone.
                    ("NFSHomeDirectory", home),
                ];
                create(&format!("/Users/{name}"), &values)
            }
            Self::KillProcesses { id } => vec![line(&["/usr/bin/pkill", "-9", "-U", &id.to_string()])],
            Self::RemoveLeftovers { name, id } => {
                let id = id.to_string();
                let user_folders = [
                    "/usr/bin/find",
                    "-P",
                    "/private/var/folders",
                    "-mindepth",
                    "2",
                    "-maxdepth",
                    "2",
                ];
                let removed = ["-user", &id, "-exec", "/bin/rm", "-rf", "-x", "{}", "+"];
                vec![
                    line(&["/usr/bin/crontab", "-u", name, "-r"]),
                    // A file can be locked.
                    find_shared(&id, &["-exec", "/usr/bin/chflags", "-h", "nouchg,nouappnd", "{}", "+"]),
                    find_shared(&id, &["-delete"]),
                    // The temporary folder and the cache that macOS made for this user.
                    [line(&user_folders), line(&removed)].concat(),
                ]
            }
            Self::DeleteUser { name } => vec![line(&["/usr/bin/dscl", ".", "-delete", &format!("/Users/{name}")])],
            Self::DeleteGroup => vec![line(&["/usr/bin/dscl", ".", "-delete", &format!("/Groups/{GROUP}")])],
            Self::RemoveTree { path } => vec![
                line(&["/usr/bin/chflags", "-R", "-P", "nouchg,nouappnd", path]),
                line(&["/bin/rm", "-rf", "-x", path]),
            ],
            _ => Vec::new(),
        }
    }

    /// What `--dry-run` shows.
    pub(super) fn describe(&self) -> String {
        let of = |access: &Access| format!("(owner {}:{}, mode {:04o})", access.owner, access.group, access.mode);
        let indented = |text: &str| {
            let lines = text.lines().filter(|line| !line.is_empty());
            lines.flat_map(|line| ["\n    ", line]).collect::<String>()
        };
        match self {
            Self::Folder { path, access } => format!("mkdir {path} {}", of(access)),
            Self::File { path, text, access } => format!("write {path} {}:{}", of(access), indented(text)),
            Self::Sudoers { text } => format!(
                "write {SUDOERS} (owner 0:0, mode 0440), after `visudo -cf` accepts it, and `visudo -c` the whole \
                 configuration afterwards:{}",
                indented(text)
            ),
            Self::Passwd { added, removed, .. } => {
                let removed = removed.iter().map(|line| format!("\n    - {line}"));
                let added = added.iter().map(|line| format!("\n    + {line}"));
                let changes: String = removed.chain(added).collect();
                format!("change these lines of {PASSWD}, keeping every other:{changes}")
            }
            Self::Copy { from, to } => format!("copy {} to {to} (owner 0:0, mode 0755)", from.display()),
            Self::RemoveFile { path } => format!("remove {path}"),
            Self::RemoveEmptyFolder { path } => format!("rmdir {path} (only if empty)"),
            _ => {
                let commands = self.commands();
                let commands: Vec<_> = commands.iter().map(|command| command.join(" ")).collect();
                commands.join("\n")
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_some_steps_run_a_program() {
        let path = "/a".to_owned();
        assert_eq!(Step::RemoveFile { path }.commands(), [[""; 0]; 0]);
        assert_eq!(Step::DeleteGroup.commands()[0][0], "/usr/bin/dscl");
    }
}
