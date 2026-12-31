//! Registering runners on the machine itself. The per-forge parts of `HostRuntime` in Swift.
//!
//! Swift sends Bash a script. Here the runtime gets the programs to run and the files to write, as data: that needs no
//! shell, so it is the same on Windows, and no value is ever quoted.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_domain::{ForgeId, HostOs, RegistrationGuest, RegistrationRequest, Secret};
use serde::{Deserialize, Serialize};

use crate::{BootstrapError, bitbucket, gitea, github, gitlab};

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
    /// GitLab's: a single program, which takes one job and ends.
    GitLab,
    /// Bitbucket's: a Java program and the JDK it needs, which the runners share.
    Bitbucket,
}

impl HostAgent {
    /// The one for the runners of `forge`; `None` for Buildkite, Azure DevOps and Kinhin Relay, which have none on the machine
    /// itself.
    ///
    /// Host mode needs an account of one repository. A cluster, an agent pool and a machine of Relay always serve many, so
    /// the config refuses them together with a route to the machine itself. Swift has scripts for the first two that this
    /// rule never lets run.
    #[must_use]
    pub const fn of(forge: ForgeId) -> Option<Self> {
        match forge {
            ForgeId::Gitea | ForgeId::Forgejo => Some(Self::Gitea),
            ForgeId::GitHub => Some(Self::GitHub),
            ForgeId::GitLab => Some(Self::GitLab),
            ForgeId::Bitbucket => Some(Self::Bitbucket),
            ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::KinhinRelay => None,
        }
    }

    /// Its name, which its releases have too.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Gitea => "gitea-runner",
            Self::GitHub => "actions-runner",
            Self::GitLab => "gitlab-runner",
            Self::Bitbucket => "bitbucket-runner",
        }
    }

    /// Whether each runner gets a copy of the agent, because it keeps its registration beside its program.
    #[must_use]
    pub const fn is_copied(self) -> bool {
        match self {
            Self::GitHub => true,
            Self::Gitea | Self::GitLab | Self::Bitbucket => false,
        }
    }

    /// Its own folder in the one of the agents. `None` for one that is a single program.
    #[must_use]
    pub const fn folder(self) -> Option<&'static str> {
        match self {
            Self::Gitea | Self::GitLab => None,
            Self::GitHub => Some("actions-runner"),
            Self::Bitbucket => Some("bitbucket-runner"),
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
            (Self::GitLab, HostOs::Windows) => "gitlab-runner.exe",
            (Self::GitLab, HostOs::Linux | HostOs::MacOs) => "gitlab-runner",
            // Java. The JDK for macOS is a bundle.
            (Self::Bitbucket, HostOs::Windows) => "jdk/bin/java.exe",
            (Self::Bitbucket, HostOs::Linux) => "jdk/bin/java",
            (Self::Bitbucket, HostOs::MacOs) => "jdk/Contents/Home/bin/java",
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
    /// What the registration may say that keeps the runner from starting, although it succeeded.
    pub refusal: Option<HostRefusal>,
    /// What runs it until it is stopped.
    pub run: HostCommand,
    /// What it reads from its standard input when it starts, such as a secret. Otherwise that is empty.
    pub input: Option<String>,
    /// Nothing has shown yet that it can run, so it has only started when it has not failed after a moment.
    pub settles: bool,
    /// What removes it from its server once it has ended. `None` when it does that itself.
    pub removal: Option<HostRemoval>,
}

/// The request that removes a runner from its server: a `DELETE` with JSON. It holds the runner's token.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostRemoval {
    /// Its address.
    pub url: String,
    /// Its body.
    pub body: String,
}

/// A registration that a runner must not start with.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostRefusal {
    /// What the agent then says.
    pub said: String,
    /// Why no runner starts, for the user.
    pub why: String,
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
/// instance's own. The runner agents are in the folder `agents`.
///
/// # Errors
/// [`BootstrapError::NotPorted`] for a forge whose runners do not run on the machine itself yet,
/// or not under `isolation: strict`, [`BootstrapError::UnreadablePath`] when the agent's settings cannot name `folder`,
/// [`BootstrapError::MissingJitConfig`] when a runner of a scale set has none, and
/// [`BootstrapError::MissingRunnerToken`] or [`BootstrapError::MissingBitbucketBundle`] when one of GitLab or Bitbucket has
/// none. Bitbucket also has [`BootstrapError::StrictBitbucket`], and [`BootstrapError::UncheckedBitbucketRunner`] on
/// Windows.
pub fn host_registration(
    request: &RegistrationRequest<'_>,
    folder: &Path,
    agents: &Path,
    os: HostOs,
) -> Result<HostRegistration, BootstrapError> {
    let forge = request.forge.credentials().forge;
    match HostAgent::of(forge) {
        Some(HostAgent::Gitea) => gitea::host_registration(request, folder, os),
        Some(HostAgent::GitHub) => github::host_registration(request, os),
        Some(HostAgent::GitLab) => gitlab::host_registration(request, folder, os),
        Some(HostAgent::Bitbucket) => bitbucket::host_registration(request, folder, agents, os),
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
