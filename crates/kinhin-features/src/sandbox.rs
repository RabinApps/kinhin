//! The sandbox of a task that runs on this machine: Anthropic's `srt` around bubblewrap on Linux and Seatbelt on a Mac.
//! Ported from `Sources/KinhinKit/Sandbox`.
//!
//! **Ready to use for `isolation_status` and the doctor:** [`Sandbox::status`] says with which programs the sandbox works
//! here, or why it does not, how to install them, and what each profile allows. Its shape is that of
//! `app/lib/schema/sandbox_status.dart`: [`Check`] is `EngineCheck` and [`ProfileReach`] is `SandboxProfile`.
//! [`Sandbox::requirements`] is the quick part of it. A run asks the same question, so the two cannot disagree.
//!
//! What a run may touch is decided by plain functions of values, for every system: [`SandboxPolicy`] and
//! [`settings`]. Runs only start on Linux so far; a Mac needs the helper for what a run leaves behind.

mod folder;
mod launch;
mod limit;
mod own_user;
mod policy;
mod reaper;
mod requirements;
mod self_check;
mod settings;
mod status;
mod tool_roots;

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::command::CommandRunner;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{HostArch, HostOs};

pub use folder::RunFolder;
pub(crate) use launch::{PrepareError, Request};
pub use limit::SandboxLimit;
pub use own_user::{OWN_USER_FILE, is_own_user_allowed};
pub use policy::{SandboxHost, SandboxPolicy, Wishes};
pub use requirements::{Check, MINIMUM_NODE, SRT_VERSION, Tools, install_command};
pub(crate) use self_check::SelfCheckError;
pub use settings::settings;
pub use status::{ProfileReach, SandboxStatus};
pub use tool_roots::tool_roots;

/// Finds a program by its name.
pub type Locate = Arc<dyn Fn(&str) -> Option<PathBuf> + Send + Sync>;

/// The sandbox of one machine.
#[derive(Clone)]
pub struct Sandbox {
    /// Runs the programs. It has to stop whole process groups.
    pub commands: Arc<dyn CommandRunner>,
    /// The machine.
    pub os: Arc<dyn Os>,
    /// Its system.
    pub system: HostOs,
    /// Its processor.
    pub arch: HostArch,
    /// Finds the programs that the sandbox needs.
    pub locate: Locate,
    /// The home of the user.
    pub home: PathBuf,
    /// The folder with kinhin's own files.
    pub support: PathBuf,
    /// The folder with one folder for each run. It is in `support`.
    pub work: PathBuf,
    /// Where the sockets of a run go, whose paths have to be short: `/tmp`.
    pub sockets: PathBuf,
    /// Where the system lists its processes: `/proc`.
    pub processes: PathBuf,
    /// The variables of this process that a run may have. See [`SandboxPolicy::ENVIRONMENT`].
    pub environment: BTreeMap<String, String>,
    /// Masks what the programs say.
    pub redactor: Arc<LogRedactor>,
    /// kinhin's own log.
    pub log: Log,
}

impl Sandbox {
    /// The folder of `run`.
    pub(crate) fn folder(&self, run: &str) -> RunFolder {
        RunFolder::new(&text(&self.work.join(run)), &text(&self.sockets))
    }
}

/// `path` for a file that another program reads. One that is no Unicode gives nothing, which is refused as no absolute
/// path: a similar path would protect the wrong folder.
fn text(path: &Path) -> String {
    path.to_str().unwrap_or_default().to_owned()
}
