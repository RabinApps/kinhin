//! Registering runners on the machine itself. The per-forge parts of `HostRuntime` in Swift.
//!
//! Swift sends Bash a script. Here the runtime gets the programs to run and the files to write, as data: that needs no
//! shell, so it is the same on Windows, and no value is ever quoted.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_domain::{ForgeId, HostOs, RegistrationGuest, RegistrationRequest, Secret};
use serde::{Deserialize, Serialize};

use crate::{BootstrapError, gitea, github};

/// The label that every runner on the machine itself has, so that a workflow can ask for one.
pub const HOST_MARKER: &str = "kinhin-host";
/// The folder in the one of a runner where the agent keeps a copy of each job's log, as in a container: the forge's API
/// has none.
pub const HOST_JOB_LOGS: &str = "joblogs";

/// The program of a forge that runs jobs on the machine itself.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum HostAgent {
    /// The one of Gitea and Forgejo: a single program.
    Gitea,
    /// GitHub's: a folder of programs, where a runner also keeps its registration. So each runner has a copy.
    GitHub,
}

impl HostAgent {
    /// The one for the runners of `forge`; `None` where they do not run on the machine itself yet.
    #[must_use]
    pub const fn of(forge: ForgeId) -> Option<Self> {
        match forge {
            ForgeId::Gitea | ForgeId::Forgejo => Some(Self::Gitea),
            ForgeId::GitHub => Some(Self::GitHub),
            ForgeId::GitLab | ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::Bitbucket => None,
        }
    }

    /// Its name, which its releases have too.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Gitea => "gitea-runner",
            Self::GitHub => "actions-runner",
        }
    }

    /// The folder that each runner gets a copy of, in the one of the agents. `None` when the runners share the program.
    #[must_use]
    pub const fn folder(self) -> Option<&'static str> {
        match self {
            Self::Gitea => None,
            Self::GitHub => Some("actions-runner"),
        }
    }

    /// Its program on `os`, in the [folder](Self::folder) or else in the one of the agents. When it can run, the agent is
    /// installed.
    #[must_use]
    pub const fn program(self, os: HostOs) -> &'static str {
        match (self, os) {
            (Self::Gitea, HostOs::Windows) => "gitea-runner.exe",
            (Self::Gitea, HostOs::Linux | HostOs::MacOs) => "gitea-runner",
            (Self::GitHub, HostOs::Windows) => "bin/Runner.Listener.exe",
            (Self::GitHub, HostOs::Linux | HostOs::MacOs) => "bin/Runner.Listener",
        }
    }
}

/// What makes the machine itself a forge's runners.
///
/// Every runner registers before the first one starts: a started runner runs job code as the same user, who could read
/// the token of one that still registers.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostRegistration {
    /// The runner agent.
    pub agent: HostAgent,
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
    /// The agent's settings, if it reads any from a file.
    pub config: Option<HostFile>,
    /// The registration token, for an agent that reads it from a file. Only the user may read it, and only while the
    /// runner registers: arguments can be seen by every user of the machine.
    pub token: Option<HostFile>,
    /// What registers it. `None` when the forge has made it already.
    pub register: Option<HostCommand>,
    /// What runs it until it is stopped.
    pub run: HostCommand,
}

/// How a program of the agent is called.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostCommand {
    /// The program, in the same folder as [`HostAgent::program`].
    pub program: String,
    /// Its arguments.
    pub arguments: Vec<String>,
    /// Variables that it gets besides those of kinhin. A secret can be in here: only the user can read them.
    pub environment: BTreeMap<String, String>,
}

/// A file with its content.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostFile {
    /// Its name.
    pub name: String,
    /// What is in it.
    pub content: String,
}

/// What registers and starts the runners of `request` on this machine, which has `os`, in `folder`, which is the
/// instance's own.
///
/// # Errors
/// [`BootstrapError::NotPorted`] for a forge whose runners do not run on the machine itself yet,
/// [`BootstrapError::UnreadablePath`] when the agent's settings cannot name `folder`, and
/// [`BootstrapError::MissingJitConfig`] when a runner of a scale set has none.
pub fn host_registration(
    request: &RegistrationRequest<'_>,
    folder: &Path,
    os: HostOs,
) -> Result<HostRegistration, BootstrapError> {
    let forge = request.forge.credentials().forge;
    match HostAgent::of(forge) {
        Some(HostAgent::Gitea) => gitea::host_registration(request, folder, os),
        Some(HostAgent::GitHub) => github::host_registration(request, os),
        None => Err(BootstrapError::NotPorted {
            forge,
            guest: RegistrationGuest::Host,
        }),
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
