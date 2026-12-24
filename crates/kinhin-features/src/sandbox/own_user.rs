//! Whether a Mac lets a task run in the sandbox as the user themselves. `OwnUserSandboxPolicy.swift`.
//!
//! Such a run can read the variables of the user's other programs, so it is off until an administrator turns it on. That is a
//! file which only root can write, and not a key in `config.yaml`, which anything that runs as the user can edit.

use std::path::Path;
use std::time::Duration;

use kinhin_core::command::{Command, failure_excerpt};
use kinhin_core::os::{FileKind, Os};
use kinhin_core::state_file::read_bounded;
use kinhin_domain::HostOs;
use tokio_util::sync::CancellationToken;

use super::{Sandbox, text};
use crate::tasks::quoted;

/// The file that says so. Only root can write it, so that nothing that runs as the user can allow it to itself.
pub const OWN_USER_FILE: &str = "/Library/Application Support/Kinhin/own-user-sandbox";

/// Allows it.
pub const ALLOW_OWN_USER: &str = r#"sudo "$(command -v kinhin)" sandbox allow-own-user"#;

/// What the file says.
const ALLOWED: &str = "allow\n";

/// How long the administrator has to answer.
const THINKING: Duration = Duration::from_mins(5);
/// What macOS says when a person does not give a password.
const CANCELLED: &str = "(-128)";

/// Why it was not changed.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum ConsentError {
    /// There is nothing to choose on this system.
    #[error("{0}")]
    NoChoice(&'static str),
    /// The administrator did not agree.
    #[error("cancelled: the administrator did not agree, so nothing was changed")]
    Cancelled,
    /// Something else is in the way.
    #[error("could not change the setting: {0}")]
    Failed(String),
}

/// The start of a name counts here, because these come in many kinds.
const PLAIN_STARTS: [&str; 4] = ["LC_", "TERM_", "XPC_", "__CF"];
/// Variables that never hold a secret: those of a login, of a terminal and of a service.
const PLAIN: [&str; 25] = [
    "COLORTERM",
    "COMMAND_MODE",
    "EDITOR",
    "HOME",
    "KINHIN_DOCKER_PATH",
    "KINHIN_INSTANCE_PREFIX",
    "KINHIN_SUPPORT_DIR",
    "KINHIN_TOKEN_STORE",
    "LANG",
    "LOGNAME",
    "LaunchInstanceID",
    "MANPATH",
    "OLDPWD",
    "PAGER",
    "PATH",
    "PWD",
    "SECURITYSESSIONID",
    "SHELL",
    "SHLVL",
    "SSH_AUTH_SOCK",
    "TART_HOME",
    "TERM",
    "TMPDIR",
    "USER",
    "_",
];

/// Those of `names` that may hold a secret.
///
/// macOS shows a program's variables to every other program of the same user, and with them to a task that runs as that user.
/// Swift wipes them from its own memory with calls that need unsafe code. Until the program is started without them, such a
/// task is refused while there are any.
#[must_use]
pub fn exposed_variables(names: impl Iterator<Item = String>) -> Vec<String> {
    let is_plain = |name: &str| PLAIN.contains(&name) || PLAIN_STARTS.iter().any(|start| name.starts_with(start));
    names.filter(|name| !is_plain(name)).collect()
}

/// Whether a task as the user can run beside a kinhin that was started with `exposed`.
pub(super) fn environment(exposed: &[String]) -> Result<String, String> {
    if exposed.is_empty() {
        return Ok("nothing that a task could read".to_owned());
    }
    Err(format!(
        "a task as your own user could read what kinhin was started with: {}; start kinhin without these variables, as \
         `kinhin daemon install` does",
        exposed.join(", ")
    ))
}

/// Why nobody can choose on `os` whether sandboxed tasks run as the user themselves. `None` where they can.
#[must_use]
pub const fn no_own_user_choice(os: HostOs) -> Option<&'static str> {
    match os {
        HostOs::MacOs => None,
        HostOs::Linux => {
            Some("sandboxed tasks always run as your own user on Linux: only macOS asks an administrator for it")
        }
        HostOs::Windows => Some("Windows has no sandbox for tasks"),
    }
}

/// The words of the command line that turn it on or off.
#[must_use]
pub const fn own_user_command(is_allowed: bool) -> &'static str {
    if is_allowed {
        "allow-own-user"
    } else {
        "refuse-own-user"
    }
}

impl Sandbox {
    /// Turns it on or off for a program that is not root: macOS asks for an administrator, each time, and this program then
    /// writes the file as root.
    ///
    /// # Errors
    ///
    /// When there is nothing to choose, the administrator does not agree, or it does not work. Nothing has changed then.
    pub async fn choose_own_user(&self, is_allowed: bool) -> Result<(), ConsentError> {
        if let Some(why) = no_own_user_choice(self.system) {
            return Err(ConsentError::NoChoice(why));
        }
        let line = format!(
            "{} sandbox {}",
            quoted(&text(&self.mac.kinhin)),
            own_user_command(is_allowed)
        );
        let command = Command {
            timeout: THINKING,
            ..Command::new("/usr/bin/osascript", as_administrator(&line))
        };
        let result = self.commands.run(&command, &CancellationToken::new()).await;
        let result = result.map_err(|error| ConsentError::Failed(error.to_string()))?;
        if result.exit_code == 0 {
            Ok(())
        } else if result.stderr.contains(CANCELLED) {
            Err(ConsentError::Cancelled)
        } else {
            Err(ConsentError::Failed(failure_excerpt(&result, &self.redactor)))
        }
    }
}

/// What `osascript` is given to run `line` as root, once an administrator has agreed. The line is an argument and no part of
/// the script, so nothing in it is a command of that.
fn as_administrator(line: &str) -> [String; 7] {
    let ask = "do shell script (item 1 of argv) with administrator privileges";
    ["-e", "on run argv", "-e", ask, "-e", "end run", line].map(str::to_owned)
}

/// `kinhin sandbox allow-own-user` and `refuse-own-user`: turns it on or off in [`OWN_USER_FILE`] of a machine with `os`, and
/// returns what that means.
///
/// # Errors
///
/// Where there is nothing to choose, when this is not root, or when the file cannot be written safely.
#[cfg(unix)]
pub fn change_own_user(root: &super::RootHost, os: HostOs, is_allowed: bool) -> Result<&'static str, String> {
    if let Some(why) = no_own_user_choice(os) {
        return Err(why.to_owned());
    }
    root.require(&format!("sandbox {}", own_user_command(is_allowed)))?;
    set_own_user_allowed(&*root.tree, OWN_USER_FILE, is_allowed).map_err(|error| error.to_string())
}

/// Turns it on or off in `file`, and returns what that means. It has to run as root.
///
/// # Errors
///
/// When the folder is one that somebody else can change, or the disk refuses.
#[cfg(unix)]
fn set_own_user_allowed(
    tree: &dyn kinhin_core::tree::Tree,
    file: &str,
    is_allowed: bool,
) -> Result<&'static str, super::UsersError> {
    use super::root_files::{Access, RootFiles};

    let files = RootFiles(tree);
    if !is_allowed {
        files.remove_file(file)?;
        return Ok("sandboxed tasks as your own user are refused; isolation: strict runs them as a sandbox user");
    }
    let folder = file.rsplit_once('/').map_or("/", |(folder, _)| folder);
    let made = files.make_folder(folder, Access::of_root(0o755));
    made.and_then(|()| files.write(file, &mut ALLOWED.as_bytes(), Access::of_root(0o644)))?;
    Ok(
        "sandboxed tasks may run as your own user (isolation: shared): they can read the variables of your other programs",
    )
}

/// Whether the administrator has allowed it in `file`: a file and a folder that only root can write, no links, with exactly
/// what `kinhin sandbox allow-own-user` writes. Anything else means no.
#[must_use]
pub fn is_own_user_allowed(os: &dyn Os, file: &Path) -> bool {
    let is_trusted = |path: &Path, kind: FileKind| {
        let info = os.symlink_metadata(path);
        info.is_ok_and(|info| info.kind == kind && info.owner == 0 && info.mode & 0o022 == 0)
    };
    let folder = file.parent().unwrap_or(file);
    is_trusted(folder, FileKind::Directory)
        && is_trusted(file, FileKind::Regular)
        && read_bounded(os, file, 64).is_ok_and(|content| content == ALLOWED.as_bytes())
}

#[cfg(test)]
mod tests {
    use kinhin_core::private_file::write_private_file;
    use kinhin_testkit::os::FaultyOs;
    use tempfile::TempDir;

    use super::*;

    #[test]
    fn a_variable_that_nobody_knows_may_be_a_secret() {
        let names = ["HOME", "LC_ALL", "KINHIN_TOKEN_MAIN", "HOMEWORK", "TERM_PROGRAM"];
        let exposed = exposed_variables(names.map(str::to_owned).into_iter());
        assert_eq!(exposed, ["KINHIN_TOKEN_MAIN", "HOMEWORK"]);
        assert!(environment(&[]).is_ok());
        assert!(
            environment(&exposed)
                .unwrap_err()
                .contains("with: KINHIN_TOKEN_MAIN, HOMEWORK; ")
        );
    }

    #[test]
    fn only_the_file_that_root_wrote_allows_it() {
        let folder = TempDir::new().unwrap();
        let file = folder.path().join("own-user-sandbox");
        let write = |text: &str| write_private_file(&FaultyOs::new(), text.as_bytes(), &file).unwrap();
        let as_root = FaultyOs::new();
        as_root.report_owner(0);
        assert!(!is_own_user_allowed(&as_root, &file));
        write("allow\n");
        assert!(is_own_user_allowed(&as_root, &file));
        assert!(!is_own_user_allowed(&as_root, &folder.path().join("none/file")));
        for content in ["allow", "allow\nmore", "", &"x".repeat(100)] {
            write(content);
            assert!(!is_own_user_allowed(&as_root, &file));
        }
        write("allow\n");
        let as_user = FaultyOs::new();
        as_user.report_owner(501);
        assert!(!is_own_user_allowed(&as_user, &file));
    }

    #[cfg(unix)]
    #[test]
    fn a_link_or_a_file_that_others_can_write_does_not() {
        use std::fs;
        use std::os::unix::fs::{PermissionsExt, symlink};

        let folder = TempDir::new().unwrap();
        let (file, link) = (folder.path().join("file"), folder.path().join("link"));
        let os = FaultyOs::new();
        os.report_owner(0);
        write_private_file(&FaultyOs::new(), b"allow\n", &file).unwrap();
        symlink(&file, &link).unwrap();
        assert!(is_own_user_allowed(&os, &file) && !is_own_user_allowed(&os, &link));
        for (path, mode) in [(file.as_path(), 0o664), (folder.path(), 0o777)] {
            fs::set_permissions(path, fs::Permissions::from_mode(mode)).unwrap();
            assert!(!is_own_user_allowed(&os, &file));
            fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
        }
    }

    #[cfg(unix)]
    #[test]
    fn only_root_on_a_mac_changes_it() {
        use std::sync::Arc;

        use super::super::RootHost;
        use kinhin_testkit::tree::FakeTree;

        let disk = TempDir::new().unwrap();
        std::fs::create_dir_all(disk.path().join("Library/Application Support")).unwrap();
        for path in ["Library/Application Support", "Library", ""] {
            let open = std::os::unix::fs::PermissionsExt::from_mode(0o755);
            std::fs::set_permissions(disk.path().join(path), open).unwrap();
        }
        let root = |effective_user| RootHost {
            tree: Arc::new(FakeTree::new(disk.path(), Some((0, 0)))),
            effective_user,
        };
        let why = change_own_user(&root(501), HostOs::MacOs, true).unwrap_err();
        assert_eq!(why, format!("this needs root: {ALLOW_OWN_USER}"));
        for os in [HostOs::Linux, HostOs::Windows] {
            assert_eq!(
                change_own_user(&root(0), os, true).unwrap_err(),
                no_own_user_choice(os).unwrap()
            );
        }
        let real = disk.path().join(OWN_USER_FILE.trim_start_matches('/'));
        assert!(!real.exists());
        assert!(
            change_own_user(&root(0), HostOs::MacOs, true)
                .unwrap()
                .contains("may run as your own user")
        );
        assert!(real.exists());
        assert!(
            change_own_user(&root(0), HostOs::MacOs, false)
                .unwrap()
                .contains("are refused")
        );
        assert!(!real.exists());
        for is_allowed in [true, false] {
            for working in 0.. {
                let broken = Arc::new(FakeTree::new(disk.path(), Some((0, 0))));
                broken.fail_after(working);
                let host = RootHost {
                    tree: broken.clone(),
                    effective_user: 0,
                };
                let changed = change_own_user(&host, HostOs::MacOs, is_allowed);
                let is_over = broken.take_failure();
                // What only tidies up may fail, and then it is done all the same.
                assert!(changed.is_err() || real.exists() == is_allowed);
                if is_over {
                    break;
                }
            }
        }
    }

    #[cfg(unix)]
    #[test]
    fn root_turns_it_on_and_off() {
        use kinhin_testkit::tree::FakeTree;

        let disk = TempDir::new().unwrap();
        let mut folders = std::fs::DirBuilder::new();
        folders.recursive(true);
        std::os::unix::fs::DirBuilderExt::mode(&mut folders, 0o755);
        folders.create(disk.path().join("Library/Application Support")).unwrap();
        let tree = FakeTree::new(disk.path(), Some((0, 0)));
        let real = disk.path().join(OWN_USER_FILE.trim_start_matches('/'));
        let os = FaultyOs::new();
        os.report_owner(0);
        for is_allowed in [false, true, true, false] {
            set_own_user_allowed(&tree, OWN_USER_FILE, is_allowed).unwrap();
            assert_eq!(is_own_user_allowed(&os, &real), is_allowed);
        }
        // Somebody else made the folder.
        let folder = std::fs::File::open(real.parent().unwrap()).unwrap();
        kinhin_core::tree::Tree::give(&tree, &folder, 501, 0).unwrap();
        let why = set_own_user_allowed(&tree, OWN_USER_FILE, false)
            .unwrap_err()
            .to_string();
        assert!(why.contains("is not a folder only root can change"), "{why}");
    }
}
