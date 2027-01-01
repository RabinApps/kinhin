//! Buildkite. Its agent is a single program that registers by itself with the token it starts with.

pub(crate) mod install;

pub use install::buildkite_agent_install_script;

use std::collections::BTreeSet;

use kinhin_domain::{RUNTIME_TAG, RegistrationRequest, size_tag, split_agent_tag};

use crate::BootstrapError;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::registration::runner_names;
use crate::runner_user::{PRELUDE, shared_copy_script};
use crate::template::render;
use crate::user_agents::{EarlyEnd, SandboxedAgent, UserAgent, sandboxed_script, start_check_script};

const SINGLE: &str = include_str!("scripts/buildkite/single.sh");
const ISOLATED: &str = include_str!("scripts/buildkite/isolated.sh");
const ISOLATED_AGENT: &str = include_str!("scripts/buildkite/isolated-agent.sh");
const SANDBOXED_AGENT: &str = include_str!("scripts/buildkite/sandboxed-agent.sh");
/// Has an agent leave after its one job. It then is no longer among the connected agents, which tells the engine.
const ONE_JOB: &str = " --disconnect-after-job";
/// Where a container image has the agent, and where runner users have theirs.
const DIRECTORY: &str = "/opt/buildkite-agent";
const PROGRAM: &str = "/opt/buildkite-agent/buildkite-agent";
const LOG: &str = "agent.log";

/// The registration script.
///
/// The token gets to the agent in a file that is deleted before the start or over a pipe, never as an argument. The agent
/// needs it for its whole life, so it stays in the environment of that process, which a job of the same user can read.
/// That is why a `strict` runner has a token for one job: `runner_tokens` then names the job that `token` is for.
///
/// # Errors
/// [`BootstrapError::SharedBuildkiteJob`] for a token of one job and several runners.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> Result<String, BootstrapError> {
    let names = runner_names(request);
    let job = names.iter().find_map(|name| request.runner_tokens.get(name));
    let job = job.map(|job| job.expose().as_str());
    let agents = Agents {
        guest,
        token: shell_quote(request.token.expose()),
        tags: buildkite_tags(&request.forge.labels(), request.labels.unwrap_or_default()).join(","),
        job: job.unwrap_or_default(),
        lifetime: if request.route.ephemeral { ONE_JOB } else { "" },
    };
    Ok(match (&*names, job) {
        _ if request.route.runner_sandbox => agents.sandboxed(names),
        ([name], _) => agents.single(name),
        (_, Some(job)) => return Err(BootstrapError::SharedBuildkiteJob(job.to_owned())),
        _ => agents.isolated(request, &names),
    })
}

/// What all agents of an instance start with.
struct Agents<'a> {
    guest: Guest,
    /// As a shell word.
    token: String,
    /// `key=value`, with commas between them.
    tags: String,
    /// The one job to take, or nothing.
    job: &'a str,
    lifetime: &'static str,
}

impl Agents<'_> {
    fn single(&self, name: &str) -> String {
        render(
            SINGLE,
            &[
                ("directory", &self.guest.word("buildkite-agent")),
                ("program", &self.guest.word("buildkite-agent/buildkite-agent")),
                ("name", &shell_quote(name)),
                // The name of an instance holds nothing that a shell acts on.
                ("plain_name", name),
                ("token", &self.token),
                ("lifetime", self.lifetime),
                ("tags", &shell_quote(&self.tags)),
                ("job", &shell_quote(self.job)),
            ],
        )
    }

    /// One guest user per agent. Every directory is ready before the first agent starts, since a started one already
    /// runs job code.
    fn isolated(&self, request: &RegistrationRequest<'_>, names: &[String]) -> String {
        let command = render(ISOLATED_AGENT, &[("lifetime", self.lifetime)]);
        let agent = |(index, name): (usize, &String)| {
            let label = format!("buildkite agent '{name}'");
            UserAgent::new(index, format!("{DIRECTORY}/run-{index}"), label, LOG, "agent.pid")
        };
        let agents: Vec<_> = (1..).zip(names).map(agent).collect();
        let sudo = request.route.runner_user_sudo;
        let users: Vec<_> = agents.iter().map(|agent| agent.set_up_script(sudo)).collect();
        let secret = Some(("BUILDKITE_AGENT_TOKEN", request.token));
        let starts = agents
            .iter()
            .zip(names)
            .map(|(agent, name)| agent.start_script(&command, &[PROGRAM, name, &self.tags], secret));
        let mut shared_copy = shared_copy_script(&self.guest.path("buildkite-agent/buildkite-agent"), PROGRAM);
        if !shared_copy.is_empty() {
            shared_copy.insert(0, '\n');
        }
        render(
            ISOLATED,
            &[
                ("prelude", PRELUDE),
                ("shared_copy", &shared_copy),
                ("users", &users.join("\n")),
                ("starts", &starts.collect::<Vec<_>>().join("\n")),
                ("check", &start_check_script(&agents, EarlyEnd::FailsOnError)),
                ("count", &names.len().to_string()),
            ],
        )
    }

    fn sandboxed(&self, names: Vec<String>) -> String {
        let command = render(SANDBOXED_AGENT, &[("lifetime", self.lifetime)]);
        let agent = |(index, name): (usize, String)| {
            let arguments = [&*name.clone(), &self.tags, self.job];
            SandboxedAgent::new(index, name, &self.token, &command, &arguments)
        };
        let agents: Vec<_> = (1..).zip(names).map(agent).collect();
        sandboxed_script(&self.guest.word("buildkite-agent/buildkite-agent"), &agents, Some(LOG))
    }
}

/// The tags of the agents: the labels of the account, and those of the pool whose key the account does not use. What the
/// pool runs on (`kinhin-docker`) becomes a tag too, the only thing a job can ask for. Its labels without a key mean
/// nothing to Buildkite.
#[must_use]
pub fn buildkite_tags(account_labels: &[String], pool_labels: &[String]) -> Vec<String> {
    let mut tags = account_labels.to_vec();
    let key_of = |tag: &str| split_agent_tag(tag).map(|(key, _)| key.to_owned());
    let mut keys: BTreeSet<_> = tags.iter().filter_map(|tag| key_of(tag)).collect();
    for label in pool_labels {
        let tag = match label.strip_prefix("kinhin-") {
            Some(runtime @ ("docker" | "container" | "host")) => format!("{RUNTIME_TAG}={runtime}"),
            _ => size_tag(label).unwrap_or_else(|| label.clone()),
        };
        if key_of(&tag).is_some_and(|key| keys.insert(key)) {
            tags.push(tag);
        }
    }
    tags
}

#[cfg(test)]
mod tests {
    use super::*;

    // BuildkiteRegistrationScriptTests, the tags
    #[test]
    fn the_pool_adds_what_the_account_does_not_say() {
        let owned = |labels: &[&str]| labels.iter().map(|label| (*label).to_owned()).collect::<Vec<_>>();
        for (account, pool, expected) in [
            (vec!["queue=kinhin"], vec![], vec!["queue=kinhin"]),
            (
                vec!["queue=kinhin", "os=linux"],
                vec!["self-hosted", "x64", "os=macos", "node=22", "node=20", "kinhin-docker"],
                vec!["queue=kinhin", "os=linux", "node=22", "kinhin-runtime=docker"],
            ),
            (
                vec!["queue=a"],
                vec!["kinhin-cpu-8", "kinhin-memory-16gb"],
                vec!["queue=a", "kinhin-cpu=8", "kinhin-memory=16gb"],
            ),
            (
                vec!["queue=a", "kinhin-runtime=mine"],
                vec!["kinhin-docker"],
                vec!["queue=a", "kinhin-runtime=mine"],
            ),
            (
                vec!["queue=a"],
                vec!["kinhin-host", "kinhin-container", "kinhin-other"],
                vec!["queue=a", "kinhin-runtime=host"],
            ),
        ] {
            assert_eq!(buildkite_tags(&owned(&account), &owned(&pool)), expected);
        }
    }
}
