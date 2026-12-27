//! The runner agents of an image: which ones, and in which version. Ported from `RunnerAgentSpec`, `AgentSelection` and
//! `RunnerVersions`.
//!
//! An image has the agent of each forge that there is a token for.

use std::collections::BTreeSet;

use futures_util::future::join_all;
use kinhin_bootstrap::vm_image::{VmSystem, agent_script};
use kinhin_bootstrap::windows_image;
use kinhin_bootstrap::{
    GITLAB_RUNNER_FEED, RunnerVersion, azure_agent_install_script, bitbucket_runner_install_script,
    buildkite_agent_install_script, gitea_runner_install_script, github_runner_install_script,
    gitlab_runner_install_script,
};
use kinhin_core::log::Log;
use kinhin_domain::{ForgeId, LinuxPlatform};
use reqwest::Method;
use reqwest::header::HeaderMap;
use serde::Deserialize;

use crate::web::ask;

/// Where the release feeds are, each without a slash at the end.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RunnerFeeds {
    /// The API of GitHub, which has the releases of its own runner and the agents of Buildkite and Azure Pipelines.
    pub github: String,
    /// The API of Gitea's own server.
    pub gitea: String,
    /// The API of gitlab.com.
    pub gitlab: String,
}

impl Default for RunnerFeeds {
    fn default() -> Self {
        Self {
            github: "https://api.github.com".to_owned(),
            gitea: "https://gitea.com/api/v1".to_owned(),
            gitlab: "https://gitlab.com/api/v4".to_owned(),
        }
    }
}

/// What the agents are installed in.
#[derive(Clone, Copy, Debug)]
pub(crate) enum Guest {
    /// A container with Linux, for this processor.
    Container(LinuxPlatform),
    /// A VM of Tart.
    Vm(VmSystem),
    /// A container with Windows.
    WindowsContainer,
}

/// The agent of one or two forges.
struct Agent {
    forge: ForgeId,
    /// Another forge that has the same one.
    also: Option<ForgeId>,
    /// What the user calls the token for them.
    credential: &'static str,
    /// What the user calls the agent.
    artifact: &'static str,
    /// Where its newest version is. Not every vendor says.
    feed: Option<Feed>,
    /// The version to take without that.
    pinned: RunnerVersion,
    /// What installs it in a container.
    container: fn(&RunnerVersion, LinuxPlatform) -> String,
}

/// What names the newest version of an agent.
struct Feed {
    /// What the user calls it.
    name: &'static str,
    server: fn(&RunnerFeeds) -> &str,
    path: &'static str,
    /// Finds that version in the answer, or says why there is none.
    read: fn(&[u8]) -> Result<RunnerVersion, String>,
}

/// In the order in which they are installed.
static AGENTS: [Agent; 6] = [
    Agent {
        forge: ForgeId::GitHub,
        // Its jobs are those of GitHub, in GitHub's own runner.
        also: Some(ForgeId::KinhinRelay),
        credential: "GitHub PAT",
        artifact: "actions-runner",
        feed: Some(Feed {
            name: "GitHub",
            server: |feeds| &feeds.github,
            path: "/repos/actions/runner/releases/latest",
            read: any_version_in,
        }),
        pinned: RunnerVersion::PINNED_GITHUB,
        container: github_runner_install_script,
    },
    Agent {
        forge: ForgeId::Gitea,
        also: Some(ForgeId::Forgejo),
        credential: "Gitea token",
        artifact: "gitea-runner",
        feed: Some(Feed {
            name: "Gitea",
            server: |feeds| &feeds.gitea,
            path: "/repos/gitea/runner/releases/latest",
            read: any_version_in,
        }),
        pinned: RunnerVersion::PINNED_GITEA,
        container: gitea_runner_install_script,
    },
    Agent {
        forge: ForgeId::GitLab,
        also: None,
        credential: "GitLab token",
        artifact: "gitlab-runner",
        feed: Some(Feed {
            name: "GitLab",
            server: |feeds| &feeds.gitlab,
            path: GITLAB_RUNNER_FEED,
            read: RunnerVersion::newest_of_gitlab,
        }),
        pinned: RunnerVersion::PINNED_GITLAB,
        container: gitlab_runner_install_script,
    },
    Agent {
        forge: ForgeId::Buildkite,
        also: None,
        credential: "Buildkite token",
        artifact: "buildkite-agent",
        feed: Some(Feed {
            name: "Buildkite",
            server: |feeds| &feeds.github,
            path: "/repos/buildkite/agent/releases/latest",
            read: finished_version_in,
        }),
        pinned: RunnerVersion::PINNED_BUILDKITE,
        container: buildkite_agent_install_script,
    },
    Agent {
        forge: ForgeId::AzureDevOps,
        also: None,
        credential: "Azure DevOps token",
        artifact: "the Azure Pipelines agent",
        feed: Some(Feed {
            name: "Azure Pipelines",
            server: |feeds| &feeds.github,
            path: "/repos/microsoft/azure-pipelines-agent/releases/latest",
            read: finished_version_in,
        }),
        pinned: RunnerVersion::PINNED_AZURE,
        container: azure_agent_install_script,
    },
    Agent {
        forge: ForgeId::Bitbucket,
        also: None,
        credential: "Bitbucket token",
        artifact: "the Bitbucket runner",
        feed: None,
        pinned: RunnerVersion::PINNED_BITBUCKET,
        container: |_, platform| bitbucket_runner_install_script(platform),
    },
];

/// Whether there is an agent for any of `forges`.
pub(crate) fn has_agent(forges: &BTreeSet<ForgeId>) -> bool {
    AGENTS.iter().any(|agent| agent.is_for(forges))
}

/// Installs the agents for `forges` in `guest`, each in its newest version. `component` is that of the bake in the log.
pub(crate) async fn install_scripts(
    forges: &BTreeSet<ForgeId>,
    guest: Guest,
    component: &str,
    feeds: &RunnerFeeds,
    log: &Log,
) -> Vec<String> {
    let (wanted, others): (Vec<_>, Vec<_>) = AGENTS.iter().partition(|agent| agent.is_for(forges));
    for Agent {
        credential, artifact, ..
    } in others
    {
        let text = format!("no {credential} stored — skipping {artifact} install");
        log.info(component, &text);
    }
    join_all(wanted.iter().map(|agent| agent.script(guest, component, feeds, log))).await
}

impl Agent {
    fn is_for(&self, forges: &BTreeSet<ForgeId>) -> bool {
        forges.contains(&self.forge) || self.also.is_some_and(|forge| forges.contains(&forge))
    }

    /// Installs it.
    async fn script(&self, guest: Guest, component: &str, feeds: &RunnerFeeds, log: &Log) -> String {
        let version = self.version(feeds, log).await;
        let Self {
            credential, artifact, ..
        } = self;
        let shown = version.as_str();
        let script = match guest {
            Guest::Container(platform) => Some((self.container)(&version, platform)),
            Guest::Vm(system) => Some(agent_script(self.forge, &version, system)),
            Guest::WindowsContainer => windows_image::agent_script(self.forge, &version),
        };
        let text = match script {
            Some(_) => format!("{credential} found — baking {artifact} {shown}"),
            None => format!("nobody publishes a checksum of {artifact} for Windows — skipping its install"),
        };
        log.info(component, &text);
        script.unwrap_or_default()
    }

    /// The newest version. An image can be made without the feed.
    async fn version(&self, feeds: &RunnerFeeds, log: &Log) -> RunnerVersion {
        let Some(feed) = &self.feed else {
            return self.pinned.clone();
        };
        feed.newest(feeds).await.unwrap_or_else(|why| {
            let (name, pinned) = (feed.name, self.pinned.as_str());
            let text = format!("{name} runner version lookup failed, using pinned {pinned}: {why}");
            log.warn("image", &text);
            self.pinned.clone()
        })
    }
}

impl Feed {
    async fn newest(&self, feeds: &RunnerFeeds) -> Result<RunnerVersion, String> {
        let url = format!("{}{}", (self.server)(feeds), self.path);
        let answer = ask(Method::GET, &url, HeaderMap::new()).await?;
        if answer.status.is_success() {
            (self.read)(&answer.body)
        } else {
            Err(format!("HTTP {}", answer.status.as_u16()))
        }
    }
}

/// The version of the one release in the answer.
fn any_version_in(feed: &[u8]) -> Result<RunnerVersion, String> {
    version_in(feed, false)
}

/// The same, but a version with a dash is not a finished one.
fn finished_version_in(feed: &[u8]) -> Result<RunnerVersion, String> {
    version_in(feed, true)
}

fn version_in(feed: &[u8], only_finished: bool) -> Result<RunnerVersion, String> {
    #[derive(Deserialize)]
    struct Answer {
        tag_name: String,
    }
    let Answer { tag_name } = serde_json::from_slice(feed).map_err(|error| error.to_string())?;
    let version = tag_name.strip_prefix('v').map(RunnerVersion::new);
    let version = version.and_then(Result::ok);
    let version = version.filter(|version| !(only_finished && version.as_str().contains('-')));
    version.ok_or_else(|| format!("tag '{tag_name}' is not a stable v-prefixed version"))
}
