//! The sandbox of a task that runs on this machine: Anthropic's `srt` around bubblewrap on Linux and Seatbelt on a Mac.
//! Ported from `Sources/KinhinKit/Sandbox`.
//!
//! **Ready to use for `isolation_status` and the doctor:** [`Sandbox::status`] says with which programs the sandbox works
//! here, or why it does not, how to install them, and what each profile allows. Its shape is that of
//! `app/lib/schema/sandbox_status.dart`: [`Check`] is `EngineCheck` and [`ProfileReach`] is `SandboxProfile`.
//! [`Sandbox::requirements`] is the quick part of it. A run asks the same question, so the two cannot disagree.
//!
//! What a run may touch is decided by plain functions of values, for every system: [`SandboxPolicy`] and
//! [`settings`]. On a Mac nothing runs without a small program in Swift beside kinhin: see [`MacHelper`].

mod folder;
mod launch;
mod launchd;
mod limit;
mod own_user;
mod policy;
mod reaper;
mod requirements;
#[cfg(unix)]
mod root_files;
mod seatbelt;
mod self_check;
mod settings;
mod status;
mod tool_roots;
#[cfg(unix)]
mod users;

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_config::HostProbe;
use kinhin_core::command::CommandRunner;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{HostArch, HostOs};
use tokio::task::spawn_blocking;

pub use folder::RunFolder;
#[cfg(unix)]
pub use kinhin_core::macos_helper::detach;
pub use kinhin_core::macos_helper::{HELPER_NAME, HELPER_PROTOCOL, HelperError, HelperProcess, MacHelper};
pub(crate) use launch::{PrepareError, Request, Script};
pub use launchd::LaunchdKeeper;
pub use limit::SandboxLimit;
#[cfg(unix)]
pub use own_user::change_own_user;
pub use own_user::{
    ALLOW_OWN_USER, ConsentError, OWN_USER_FILE, exposed_variables, is_own_user_allowed, no_own_user_choice,
    own_user_command,
};
pub use policy::{SandboxHost, SandboxPolicy, Wishes};
pub use requirements::{
    Check, INSTALL_USERS, LinuxTools, MINIMUM_NODE, SRT_VERSION, Tools, USERS_TOOLS, install_command,
};
#[cfg(unix)]
pub use root_files::{RootHost, UsersError};
pub(crate) use seatbelt::Identity;
pub(crate) use self_check::SelfCheckError;
pub use settings::settings;
pub use status::{ProfileReach, SandboxStatus};
pub use tool_roots::tool_roots;
#[cfg(unix)]
pub use users::{
    Ephemeral, EphemeralCommand, EphemeralEnd, InstallOptions, Installer, PoolUser, SandboxUsers, USERS_ROOT,
    UsersMachine, UsersStatus,
};
#[cfg(unix)]
pub(crate) use users::{PerTaskUser, Provisioner, UserRun};

/// Finds a program by its name.
pub type Locate = Arc<dyn Fn(&str) -> Option<PathBuf> + Send + Sync>;

/// What the sandbox needs on a Mac, besides the programs that can be installed.
#[derive(Clone)]
pub struct MacParts {
    /// Does what only Apple's own calls can do.
    pub helper: Arc<dyn MacHelper>,
    /// This program, which a run starts through to give up `launchd`.
    pub kinhin: PathBuf,
    /// Puts back what a run of Xcode changes in the login session.
    pub launchd: LaunchdKeeper,
    /// Says whether tasks may run as the user themselves: [`OWN_USER_FILE`].
    pub own_user_file: PathBuf,
    /// The variables that kinhin was started with and that may hold a secret: [`exposed_variables`].
    pub exposed: Vec<String>,
}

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
    /// What only a Mac has.
    pub mac: MacParts,
    /// The variables of this process that a run may have. See [`SandboxPolicy::ENVIRONMENT`].
    pub environment: BTreeMap<String, String>,
    /// Says where links lead.
    pub probe: Arc<dyn HostProbe + Send + Sync>,
    /// Masks what the programs say.
    pub redactor: Arc<LogRedactor>,
    /// kinhin's own log.
    pub log: Log,
}

impl Sandbox {
    /// Whether an administrator has to allow runs as the user themselves, and has not.
    pub async fn is_own_user_off(&self) -> bool {
        if self.system != HostOs::MacOs {
            return false;
        }
        let (os, file) = (Arc::clone(&self.os), self.mac.own_user_file.clone());
        let looking = spawn_blocking(move || is_own_user_allowed(&*os, &file));
        !looking.await.unwrap_or_default()
    }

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
