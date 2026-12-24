//! Finds out from the inside whether the sandbox of a run holds, before anything of the task runs in it. Swift only looks
//! whether bubblewrap can make namespaces.
//!
//! It is started exactly as the run is, with the same settings. A change of the system, or a program that does less than it
//! says, is found here.

use std::io;
use std::path::Path;
use std::time::Duration;

use kinhin_config::SandboxProfile;
use kinhin_core::command::{Command, CommandError, failure_excerpt};
use kinhin_core::private_file::write_private_file;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::launch::MARKER;
use super::{RunFolder, Sandbox, Tools};
use crate::tasks::quoted;

/// How long it may take on a busy machine.
const LONGEST: Duration = Duration::from_mins(1);
/// The namespaces that a run has for itself.
const NAMESPACES: [&str; 5] = ["ipc", "mnt", "net", "pid", "user"];
/// How a script says what is wrong.
const FAIL: &str = "fail() { echo \"$1\" >&2; exit 1; }\n";
/// What the script says when all is well.
pub(super) const HOLDS: &str = "kinhin: the sandbox holds";

/// Why a run does not start.
#[derive(Debug, PartialEq, Eq, thiserror::Error)]
pub(crate) enum SelfCheckError {
    /// It was cancelled.
    #[error("cancelled")]
    Cancelled,
    /// The sandbox does not hold, or nobody can tell.
    #[error("{0}")]
    Fails(String),
}

impl Sandbox {
    /// Whether the sandbox of `folder` holds.
    pub(crate) async fn self_check(
        &self,
        folder: &RunFolder,
        tools: &Tools,
        profile: SandboxProfile,
        cancel: &CancellationToken,
    ) -> Result<(), SelfCheckError> {
        let failed = |why: String| SelfCheckError::Fails(format!("self-check: {why}"));
        let script = if tools.linux.is_some() {
            linux_script(&self.namespaces(cancel).await?, folder)
        } else {
            mac_script(folder, self.detaches(profile))
        };
        let (sandbox, place) = (self.clone(), folder.clone());
        let writing = spawn_blocking(move || {
            let write = |text: &str, file: String| write_private_file(&*sandbox.os, text.as_bytes(), Path::new(&file));
            write(MARKER, place.outside_marker())?;
            write(&script, place.check())
        });
        let written = writing.await.map_err(io::Error::from).map_err(kinhin_core::Error::Os);
        let written = written.and_then(|written| written);
        written.map_err(|error| failed(error.to_string()))?;
        let mut command = self.command(folder, tools, profile, &folder.check());
        command.timeout = LONGEST;
        let result = match self.commands.run(&command, cancel).await {
            Ok(result) => result,
            Err(CommandError::Cancelled) => return Err(SelfCheckError::Cancelled),
            Err(error) => return Err(failed(error.to_string())),
        };
        if result.exit_code != 0 || result.stdout.trim() != HOLDS {
            let why = failure_excerpt(&result, &self.redactor);
            return Err(failed(why));
        }
        let (os, written) = (self.os.clone(), planted(folder));
        let looking = spawn_blocking(move || os.symlink_metadata(Path::new(&written)).is_ok());
        // Who cannot look does not know, so that counts as a file.
        if looking.await.unwrap_or(true) {
            return Err(failed("a run can write outside of its folders".to_owned()));
        }
        Ok(())
    }

    /// The namespaces of this process, as the system names them.
    async fn namespaces(&self, cancel: &CancellationToken) -> Result<Vec<String>, SelfCheckError> {
        let paths = NAMESPACES.map(|name| format!("/proc/self/ns/{name}"));
        let list = r#"for path; do readlink "$path" || exit 1; done"#;
        let arguments = ["-c".to_owned(), list.to_owned(), "sh".to_owned()];
        let command = Command::new("/bin/sh", arguments.into_iter().chain(paths));
        let listed = match self.commands.run(&command, cancel).await {
            Ok(result) => result.stdout,
            Err(CommandError::Cancelled) => return Err(SelfCheckError::Cancelled),
            Err(_) => String::new(),
        };
        let names: Vec<String> = listed.lines().map(str::to_owned).collect();
        let is_complete = names.len() == NAMESPACES.len()
            && names
                .iter()
                .zip(NAMESPACES)
                .all(|(name, kind)| name.starts_with(&format!("{kind}:[")));
        if !is_complete {
            let text = "self-check: the namespaces of this process cannot be read";
            return Err(SelfCheckError::Fails(text.to_owned()));
        }
        Ok(names)
    }
}

/// A file that the check tries to write. On Linux that seems to work, in an empty folder in the memory.
pub(super) fn planted(folder: &RunFolder) -> String {
    format!("{}/written", folder.root())
}

/// `outside` are the namespaces that it must not be in.
fn linux_script(outside: &[String], folder: &RunFolder) -> String {
    let compare = outside.iter().zip(NAMESPACES).map(|(outside, name)| {
        format!(
            "inside=$(readlink /proc/self/ns/{name}) || fail 'its {name} namespace cannot be read'\n\
             [ \"$inside\" != {} ] || fail 'it shares the {name} namespace of this machine'\n",
            quoted(outside)
        )
    });
    let compare: String = compare.collect();
    let files = files_script(folder, &[folder.outside_marker(), folder.settings()]);
    format!(
        "{FAIL}{compare}\
         privileges= filter= rights=\n\
         while read -r name value rest; do\n\
         case $name in\n\
         NoNewPrivs:) privileges=$value ;;\n\
         Seccomp:) filter=$value ;;\n\
         CapPrm: | CapEff:) rights=$rights$value ;;\n\
         esac\n\
         done </proc/self/status\n\
         [ \"$privileges\" = 1 ] || fail 'it can gain privileges'\n\
         [ \"$filter\" = 2 ] || fail 'no filter keeps it from sockets and namespaces'\n\
         case $rights in '' | *[!0]*) fail 'it has privileges' ;; esac\n\
         {files}"
    )
}

/// A Mac has no namespaces. That no shared memory is open is for the launcher, which starts nothing without its rule.
pub(super) fn mac_script(folder: &RunFolder, is_detached: bool) -> String {
    let files = files_script(folder, &[folder.outside_marker()]);
    let launchd = if is_detached {
        "if /bin/launchctl managername >/dev/null 2>&1; then fail 'it reaches launchd'; fi\n"
    } else {
        ""
    };
    format!("{FAIL}{launchd}{files}")
}

/// What it can read, cannot read, and cannot write.
fn files_script(folder: &RunFolder, closed: &[String]) -> String {
    let (own, written) = (quoted(&folder.check()), quoted(&planted(folder)));
    let closed: Vec<_> = closed.iter().map(|path| quoted(path)).collect();
    let closed = closed.join(" ");
    format!(
        "cat {own} >/dev/null || fail 'it cannot read its own files'\n\
         for path in {closed}; do\n\
         if cat \"$path\" >/dev/null 2>&1; then fail 'it reads files that are closed'; fi\n\
         done\n\
         (echo written >{written}) 2>/dev/null\n\
         echo '{HOLDS}'\n"
    )
}
