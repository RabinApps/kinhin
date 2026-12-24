//! The runner agents of a Linux image: which ones, and in which version. Ported from `RunnerAgentSpec`,
//! `AgentSelection` and `RunnerVersions`.
//!
//! An image has the agent of each forge that there is a token for.

use std::collections::BTreeSet;

use futures_util::future::join_all;
use kinhin_bootstrap::{
    RunnerVersion, azure_agent_install_script, bitbucket_runner_install_script, buildkite_agent_install_script,
    gitea_runner_install_script, github_runner_install_script, gitlab_runner_install_script,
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

/// The agent of one or more forges.
struct Agent {
    forges: &'static [ForgeId],
    /// What the user calls the token for them.
    credential: &'static str,
    /// What the user calls the agent.
    artifact: &'static str,
    release: Release,
}

/// Which version of an agent there is.
enum Release {
    /// The one that a feed names.
    Newest {
        /// What the user calls the feed.
        feed: &'static str,
        server: fn(&RunnerFeeds) -> &str,
        path: &'static str,
        /// Whether a version with a dash is not a finished one.
        only_finished: bool,
        /// The one to take when the feed does not say.
        pinned: RunnerVersion,
        script: fn(&RunnerVersion, LinuxPlatform) -> String,
    },
    /// The one in this script: the vendor has no feed.
    Fixed(fn(LinuxPlatform) -> String),
}

/// In the order in which they are installed.
static AGENTS: [Agent; 6] = [
    Agent {
        forges: &[ForgeId::GitHub],
        credential: "GitHub PAT",
        artifact: "actions-runner",
        release: Release::Newest {
            feed: "GitHub",
            server: |feeds| &feeds.github,
            path: "/repos/actions/runner/releases/latest",
            only_finished: false,
            pinned: RunnerVersion::PINNED_GITHUB,
            script: github_runner_install_script,
        },
    },
    Agent {
        forges: &[ForgeId::Gitea, ForgeId::Forgejo],
        credential: "Gitea token",
        artifact: "gitea-runner",
        release: Release::Newest {
            feed: "Gitea",
            server: |feeds| &feeds.gitea,
            path: "/repos/gitea/runner/releases/latest",
            only_finished: false,
            pinned: RunnerVersion::PINNED_GITEA,
            script: gitea_runner_install_script,
        },
    },
    Agent {
        forges: &[ForgeId::GitLab],
        credential: "GitLab token",
        artifact: "gitlab-runner",
        release: Release::Newest {
            feed: "GitLab",
            server: |feeds| &feeds.gitlab,
            path: "/projects/gitlab-org%2Fgitlab-runner/releases/permalink/latest",
            only_finished: true,
            pinned: RunnerVersion::PINNED_GITLAB,
            script: gitlab_runner_install_script,
        },
    },
    Agent {
        forges: &[ForgeId::Buildkite],
        credential: "Buildkite token",
        artifact: "buildkite-agent",
        release: Release::Newest {
            feed: "Buildkite",
            server: |feeds| &feeds.github,
            path: "/repos/buildkite/agent/releases/latest",
            only_finished: true,
            pinned: RunnerVersion::PINNED_BUILDKITE,
            script: buildkite_agent_install_script,
        },
    },
    Agent {
        forges: &[ForgeId::AzureDevOps],
        credential: "Azure DevOps token",
        artifact: "the Azure Pipelines agent",
        release: Release::Newest {
            feed: "Azure Pipelines",
            server: |feeds| &feeds.github,
            path: "/repos/microsoft/azure-pipelines-agent/releases/latest",
            only_finished: true,
            pinned: RunnerVersion::PINNED_AZURE,
            script: azure_agent_install_script,
        },
    },
    Agent {
        forges: &[ForgeId::Bitbucket],
        credential: "Bitbucket token",
        artifact: "the Bitbucket runner",
        release: Release::Fixed(bitbucket_runner_install_script),
    },
];

/// Whether there is an agent for any of `forges`.
pub(crate) fn has_agent(forges: &BTreeSet<ForgeId>) -> bool {
    AGENTS.iter().any(|agent| agent.is_for(forges))
}

/// Installs the agents for `forges`, each in its newest version.
pub(crate) async fn install_scripts(
    forges: &BTreeSet<ForgeId>,
    platform: LinuxPlatform,
    feeds: &RunnerFeeds,
    log: &Log,
) -> Vec<String> {
    let (wanted, others): (Vec<_>, Vec<_>) = AGENTS.iter().partition(|agent| agent.is_for(forges));
    for Agent {
        credential, artifact, ..
    } in others
    {
        log.info(
            COMPONENT,
            &format!("no {credential} stored — skipping {artifact} install"),
        );
    }
    join_all(wanted.iter().map(|agent| agent.script(platform, feeds, log))).await
}

/// The component in the log.
const COMPONENT: &str = "docker-image";

impl Agent {
    fn is_for(&self, forges: &BTreeSet<ForgeId>) -> bool {
        self.forges.iter().any(|forge| forges.contains(forge))
    }

    /// Installs it.
    async fn script(&self, platform: LinuxPlatform, feeds: &RunnerFeeds, log: &Log) -> String {
        let (version, script) = self.release.script(platform, feeds, log).await;
        let Self {
            credential, artifact, ..
        } = self;
        log.info(COMPONENT, &format!("{credential} found — baking {artifact}{version}"));
        script
    }
}

impl Release {
    /// The version, with a space before it if it is known, and what installs it. An image can be made without the feed.
    async fn script(&self, platform: LinuxPlatform, feeds: &RunnerFeeds, log: &Log) -> (String, String) {
        let (feed, url, only_finished, pinned, script) = match self {
            Self::Fixed(script) => return (String::new(), script(platform)),
            Self::Newest {
                feed,
                server,
                path,
                only_finished,
                pinned,
                script,
            } => (feed, format!("{}{path}", server(feeds)), *only_finished, pinned, script),
        };
        let answer = ask(Method::GET, &url, HeaderMap::new()).await;
        let version = answer.and_then(|answer| {
            if answer.status.is_success() {
                version_in(&answer.body, only_finished)
            } else {
                Err(format!("HTTP {}", answer.status.as_u16()))
            }
        });
        let version = version.unwrap_or_else(|why| {
            let pinned_text = pinned.as_str();
            let text = format!("{feed} runner version lookup failed, using pinned {pinned_text}: {why}");
            log.warn("image", &text);
            pinned.clone()
        });
        (format!(" {}", version.as_str()), script(&version, platform))
    }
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
