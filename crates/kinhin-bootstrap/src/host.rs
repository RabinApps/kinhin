//! Registering runners on the machine itself. The per-forge parts of `HostRuntime` in Swift.
//!
//! Swift sends Bash a script. Here the runtime gets the programs to run and the files to write, as data: that needs no
//! shell, so it is the same on Windows, and no value is ever quoted.

use std::path::Path;

use kinhin_domain::{ForgeId, RegistrationGuest, RegistrationRequest, Secret};
use serde::{Deserialize, Serialize};

use crate::{BootstrapError, gitea};

/// The label that every runner on the machine itself has, so that a workflow can ask for one.
pub const HOST_MARKER: &str = "kinhin-host";
/// The folder in the one of a runner where the agent keeps a copy of each job's log, as in a container: the forge's API
/// has none.
pub const HOST_JOB_LOGS: &str = "joblogs";

/// What makes the machine itself a forge's runners.
///
/// Every runner registers before the first one starts: a started runner runs job code as the same user, who could read
/// the token of one that still registers.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostRegistration {
    /// The runner agent, by its name without `.exe`.
    pub agent: String,
    /// The runners, at least one.
    pub runners: Vec<HostRunner>,
}

/// One runner. Its arguments name files relative to its folder, which it runs in.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostRunner {
    /// Its folder in the one of the instance.
    pub folder: String,
    /// The folders it needs in there.
    pub folders: Vec<String>,
    /// The agent's settings.
    pub config: HostFile,
    /// The registration token. Only the user may read it, and only while the runner registers: arguments can be seen by
    /// every user of the machine.
    pub token: HostFile,
    /// The arguments that register it.
    pub register: Vec<String>,
    /// The arguments that run it until it is stopped.
    pub run: Vec<String>,
}

/// A file with its content.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostFile {
    /// Its name.
    pub name: String,
    /// What is in it.
    pub content: String,
}

/// What registers and starts the runners of `request` on this machine, in `folder`, which is the instance's own.
///
/// # Errors
/// [`BootstrapError::NotPorted`] for a forge whose runners do not run on the machine itself yet, and
/// [`BootstrapError::UnreadablePath`] when the agent's settings cannot name `folder`.
pub fn host_registration(request: &RegistrationRequest<'_>, folder: &Path) -> Result<HostRegistration, BootstrapError> {
    let forge = request.forge.credentials().forge;
    match forge {
        ForgeId::Gitea | ForgeId::Forgejo => gitea::host_registration(request, folder),
        ForgeId::GitHub | ForgeId::GitLab | ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::Bitbucket => {
            Err(BootstrapError::NotPorted {
                forge,
                guest: RegistrationGuest::Host,
            })
        }
    }
}

impl HostRegistration {
    /// This as text, to go where the script of another guest goes. It holds the token.
    #[must_use]
    pub fn to_text(&self) -> Secret<String> {
        // A struct of texts can always be written.
        Secret::new(serde_json::to_string(self).unwrap_or_default())
    }

    /// Reads what [`to_text`](Self::to_text) wrote.
    ///
    /// # Errors
    /// When `text` is something else, such as a script.
    pub fn from_text(text: &Secret<String>) -> Result<Self, serde_json::Error> {
        serde_json::from_str(text.expose())
    }
}
