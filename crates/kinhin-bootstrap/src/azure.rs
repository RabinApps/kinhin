//! Azure Pipelines. An agent is a directory: `config.sh` registers it there and `run.sh` runs it, so every agent needs a
//! copy of its own.

pub(crate) mod install;

pub use install::azure_agent_install_script;

use std::collections::BTreeSet;

use kinhin_domain::{IsolationMode, RegistrationRequest, capability_name, capability_value};

use crate::BootstrapError;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::registration::runner_names;
use crate::runner_user::{PRELUDE, RunnerUser, Template};
use crate::template::render;
use crate::user_agents::{EarlyEnd, SandboxedAgent, UserAgent, sandboxed_script, start_check_script, words};

const SINGLE: &str = include_str!("scripts/azure/single.sh");
/// Shares the blocks of the files on macOS, where that is instant. `cp` on Linux knows no such option, and may leave a part.
const COPY_IN_VM: &str = include_str!("scripts/azure/copy-in-vm.sh");
const ISOLATED: &str = include_str!("scripts/azure/isolated.sh");
const SANDBOXED_START: &str = include_str!("scripts/azure/sandboxed-start.sh");
const SANDBOXED_REGISTER: &str = include_str!("scripts/azure/sandboxed-register.sh").trim_ascii_end();

/// Puts a program in the place of the agent's worker, which the agent starts once for its job. It waits until the host
/// has had Azure close the agent to other jobs, and then becomes the worker. The job's message, secrets included, waits
/// in the pipe to the worker meanwhile, and nothing here reads it. It gives up before the agent does, and the job then
/// fails without having run.
const HOLD: &str = include_str!("scripts/azure/hold.sh");
/// Not through `run.sh`, which starts the agent again after it has updated itself, and that would replace the program
/// above. The variable that turns updates off has a dot in its name, so only `env` can set it. An agent waits for its
/// worker for 300 seconds at most.
const HELD_RUN: &str =
    "exec env agent.disableupdate=1 VSTS_AGENT_CHANNEL_TIMEOUT=300 ./bin/Agent.Listener run --once < /dev/null";
/// Lets the job of a `strict` agent go, which waits in the guest since [`registration_script`](crate::registration_script)
/// put a program before it. It gives the agent a minute to get to its job, and then exits with [`AZURE_NOT_HELD_EXIT`]:
/// that agent may be running its job already.
pub const AZURE_RELEASE_SCRIPT: &str = include_str!("scripts/azure/release.sh").trim_ascii_end();
/// The exit status of [`AZURE_RELEASE_SCRIPT`] when no job waits.
pub const AZURE_NOT_HELD_EXIT: i32 = 3;

/// Registers an agent: the organization, the pool and the name are its `$1`, `$2` and `$3`.
const REGISTER: &str = "./config.sh --unattended --url \"$1\" --auth pat --pool \"$2\" --agent \"$3\" --replace \
                        --acceptTeeEula --work \"$PWD/_work\"";
/// Where `config.sh` finds the account's token.
const TOKEN: &str = "VSTS_AGENT_INPUT_TOKEN";
const LOG: &str = "agent.log";

/// The registration script.
///
/// An agent registers with the account's own token. It gets that over the environment of the one command that
/// registers, and the token is gone from the guest before the agent has a job. So the agent cannot remove itself: the
/// forge deletes its record once it has disconnected.
///
/// # Errors
/// [`BootstrapError::StrictAzureShares`] for a strict instance with several agents or a sandbox.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> Result<String, BootstrapError> {
    let is_strict = request.route.isolation.mode == IsolationMode::Strict;
    if is_strict && (request.runner_count > 1 || request.route.runner_sandbox) {
        return Err(BootstrapError::StrictAzureShares);
    }
    let names = runner_names(request);
    let agents = Agents {
        guest,
        organization: request.forge.registration_url(),
        pool: request.forge.scope(),
        capabilities: capabilities(&request.forge.labels(), request.labels.unwrap_or_default()),
        lifetime: if request.route.ephemeral { " --once" } else { "" },
    };
    Ok(match &*names {
        _ if request.route.runner_sandbox => agents.sandboxed(request, names),
        [name] => agents.single(request, name, is_strict),
        _ => agents.isolated(request, &names),
    })
}

/// What all agents of an instance start with.
struct Agents<'a> {
    guest: Guest,
    organization: String,
    pool: &'a str,
    /// `name=value`. An agent takes its environment for its capabilities.
    capabilities: Vec<String>,
    lifetime: &'static str,
}

impl Agents<'_> {
    fn exports(&self) -> String {
        let exports = self.capabilities.iter().map(|one| export(one));
        exports.collect::<Vec<_>>().join("\n")
    }

    fn single(&self, request: &RegistrationRequest<'_>, name: &str, is_strict: bool) -> String {
        let quoted_name = shell_quote(name);
        // The agent refuses to run as root unless it is told that this is fine.
        let (as_root, copy) = match self.guest {
            Guest::Container => (
                export("AGENT_ALLOW_RUNASROOT=1"),
                format!("cp -a /opt/azure-agent /opt/azure-agents/{quoted_name}"),
            ),
            Guest::Vm => (String::new(), render(COPY_IN_VM, &[("name", &quoted_name)])),
        };
        let exports = [as_root, self.exports()];
        let exports = exports.iter().filter(|exports| !exports.is_empty());
        let exports: Vec<_> = exports.map(String::as_str).collect();
        let run = format!("./run.sh{} < /dev/null || true", self.lifetime);
        let (hold, run) = if is_strict { (HOLD, HELD_RUN) } else { ("", &*run) };
        render(
            SINGLE,
            &[
                ("exports", &exports.join("\n")),
                ("directory", &self.guest.word("azure-agents")),
                ("copy", &copy),
                ("name", &quoted_name),
                // The name of an instance holds nothing that a shell acts on.
                ("plain_name", name),
                ("token", &shell_quote(request.token.expose())),
                ("url", &shell_quote(&self.organization)),
                ("pool", &shell_quote(self.pool)),
                ("hold", hold),
                ("command", &shell_quote(run)),
            ],
        )
    }

    /// One guest user per agent. All register before the first one starts, since a started one already runs job code.
    fn isolated(&self, request: &RegistrationRequest<'_>, names: &[String]) -> String {
        let count = names.len().to_string();
        let agent = |(index, name): (usize, &String)| {
            let label = format!("azure pipelines agent {name}");
            UserAgent::new(index, format!("/opt/azure-agents/{name}"), label, LOG, "agent.pid")
        };
        let agents: Vec<_> = (1..).zip(names).map(agent).collect();
        let sudo = request.route.runner_user_sudo;
        let run = format!("exec ./run.sh{}", self.lifetime);
        let template = self.guest.path("azure-agent");
        let template = Template {
            path: &template,
            program: "config.sh",
            fallback: None,
        };
        let mut users = Vec::new();
        let mut registrations = Vec::new();
        let mut starts = Vec::new();
        for ((index, agent), name) in (1..).zip(&agents).zip(names) {
            users.push(format!(
                "$kinhin_sudo rm -rf {}\n{}",
                shell_quote(&agent.directory),
                agent.set_up_copy_script(template, None, sudo)
            ));
            let arguments = [&*self.organization, self.pool, name];
            let failure = format!("error: {} failed to register:", agent.label);
            registrations.push(format!(
                "# Azure Pipelines agent {index} of {count}, as {}.\n{}\n{}",
                agent.user(),
                agent.run_script(REGISTER, &arguments, (TOKEN, request.token), &failure),
                agent.lock_registration_script()
            ));
            starts.push(agent.start_script(&run, &[], None));
        }
        let early_end = if request.route.ephemeral {
            EarlyEnd::FailsOnError
        } else {
            EarlyEnd::Fails
        };
        let variables: Vec<_> = self.capabilities.iter().map(|one| name_of(one)).collect();
        let forward = format!(
            "KINHIN_FORWARD_ENV=\"${{KINHIN_FORWARD_ENV:-}} {}\"",
            variables.join(" ")
        );
        render(
            ISOLATED,
            &[
                ("exports", &self.exports()),
                ("prelude", PRELUDE),
                ("forward", if variables.is_empty() { "" } else { &forward }),
                ("users", &users.join("\n")),
                ("registrations", &registrations.join("\n")),
                ("starts", &starts.join("\n")),
                ("check", &start_check_script(&agents, early_end)),
                ("count", &count),
            ],
        )
    }

    /// The capabilities are no secret, and as arguments of `env` they get past `sudo`, which clears the environment.
    fn sandboxed(&self, request: &RegistrationRequest<'_>, names: Vec<String>) -> String {
        let environment = if self.capabilities.is_empty() {
            String::new()
        } else {
            format!("env {} ", words(self.capabilities.iter().map(String::as_str)))
        };
        let run = format!("exec ./run.sh{} >> agent.log 2>&1 < /dev/null", self.lifetime);
        let agent = |(index, name): (usize, String)| {
            let user = RunnerUser::new(index);
            let values = [
                ("token", &*shell_quote(request.token.expose())),
                ("user", user.name()),
                ("environment", &environment),
                ("register", &shell_quote(SANDBOXED_REGISTER)),
                ("url", &shell_quote(&self.organization)),
                ("pool", &shell_quote(self.pool)),
                ("name", &shell_quote(&name)),
                ("plain_name", &name),
                ("run", &shell_quote(&run)),
            ];
            let start = render(SANDBOXED_START, &values);
            SandboxedAgent { name, start }
        };
        let agents: Vec<_> = (1..).zip(names).map(agent).collect();
        sandboxed_script(&format!("-a {}/.", self.guest.word("azure-agent")), &agents, None)
    }
}

fn export(variable: &str) -> String {
    format!("export {}", shell_quote(variable))
}

fn name_of(capability: &str) -> &str {
    capability.split_once('=').map_or(capability, |(name, _)| name)
}

/// The capabilities of the agents: the labels of the account, and those of the pool whose name the account does not use.
/// What the pool runs on (`kinhin-docker`) is among them, so a job can ask for it. A plain label is `true`.
pub(crate) fn capabilities(account_labels: &[String], pool_labels: &[String]) -> Vec<String> {
    let mut names = BTreeSet::new();
    let capability = |label: &String| {
        let name = capability_name(label)?;
        let value = capability_value(label).unwrap_or("true");
        let is_new = !value.contains(char::is_control) && names.insert(name.to_lowercase());
        is_new.then(|| format!("{name}={value}"))
    };
    account_labels
        .iter()
        .chain(pool_labels)
        .filter_map(capability)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    // AzureDevOpsForgeTests.testLabelsBecomeCapabilityEnvironment and testPoolMarkersBecomeValidCapabilities
    #[test]
    fn labels_become_capabilities() {
        let owned = |labels: &[&str]| labels.iter().map(|label| (*label).to_owned()).collect::<Vec<_>>();
        for (account, pool, expected) in [
            (&["kinhin", "xcode=16"][..], &[][..], &["kinhin=true", "xcode=16"][..]),
            (
                &["kinhin"],
                &["kinhin", "kinhin-docker", "xcode=16", "9lives", "---", "self-hosted"],
                &[
                    "kinhin=true",
                    "kinhin_docker=true",
                    "xcode=16",
                    "_9lives=true",
                    "self_hosted=true",
                ],
            ),
            (&["xcode=16"], &["Xcode=15"], &["xcode=16"]),
            (&[], &["a=b\nINJECT=1", "a=c"], &["a=c"]),
        ] {
            assert_eq!(capabilities(&owned(account), &owned(pool)), expected);
        }
        assert_eq!(["a=b=c", "a"].map(name_of), ["a", "a"]);
    }
}
