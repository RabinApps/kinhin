//! The runner on the machine itself. `HostRuntime+GitHub.swift`.
//!
//! The runner's own `config.sh` is only a shell around `Runner.Listener configure`, which runs without it on every
//! system. `run.sh` and `run.cmd` do more: they start the listener again after it has updated itself or lost its
//! connection. They get no argument, so there is nothing to quote.

use std::collections::BTreeMap;

use kinhin_domain::{ForgeRegistration, HostOs, RegistrationRequest};

use super::jit;
use crate::BootstrapError;
use crate::host::{HostAgent, HostCommand, HostRegistration, HostRunner};
use crate::registration::runner_names;

/// Where the jobs work, in the folder of the runner.
const WORK: &str = "_work";
/// The runner refuses to run as root without it. Jobs on the machine itself have the rights of kinhin on every forge.
const AS_ROOT: &str = "RUNNER_ALLOW_RUNASROOT";

/// The token travels in the environment of the listener, which takes it out before anything else runs. So does the config
/// of a runner that a scale set made; there is nothing to register then.
pub(crate) fn host_registration(
    request: &RegistrationRequest<'_>,
    os: HostOs,
) -> Result<HostRegistration, BootstrapError> {
    let names = runner_names(request);
    let is_made = request.forge.registration() == ForgeRegistration::JitConfig;
    let configs = if is_made { jit::configs(request)? } else { Vec::new() };
    let labels = request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec);
    let (url, labels) = (request.forge.registration_url(), labels.join(","));
    let register = |name: &str| {
        let words = [
            "configure",
            "--url",
            &url,
            "--labels",
            &labels,
            "--name",
            name,
            "--unattended",
            "--replace",
            "--ephemeral",
            "--work",
            WORK,
        ];
        HostCommand {
            program: HostAgent::GitHub.program(os).to_owned(),
            arguments: words.map(str::to_owned).into(),
            environment: variable("ACTIONS_RUNNER_INPUT_TOKEN", request.token.expose()),
        }
    };
    let runner = |(index, name): (usize, &String)| {
        let mut environment = variable(AS_ROOT, "1");
        let config = configs.get(index);
        environment.extend(config.map(|config| (jit::VARIABLE.to_owned(), (*config).to_owned())));
        let program = if os == HostOs::Windows { "run.cmd" } else { "run.sh" };
        HostRunner {
            folder: format!("github-{}", index + 1),
            folders: Vec::new(),
            config: None,
            token: None,
            register: (!is_made).then(|| register(name)),
            refusal: None,
            run: HostCommand {
                program: program.to_owned(),
                arguments: Vec::new(),
                environment,
            },
            input: None,
            settles: false,
            removal: None,
        }
    };
    Ok(HostRegistration {
        agent: HostAgent::GitHub,
        runners: names.iter().enumerate().map(runner).collect(),
    })
}

fn variable(name: &str, value: &str) -> BTreeMap<String, String> {
    BTreeMap::from([(name.to_owned(), value.to_owned())])
}
