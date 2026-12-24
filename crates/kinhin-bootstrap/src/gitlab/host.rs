//! The runner on the machine itself. `HostRuntime+GitLab.swift`.
//!
//! The forge made the runner already, so there is nothing to register: the runner starts, takes one job and ends. It
//! does not remove itself from the server, so whoever looks after it does.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_domain::{ForgeId, HostOs, IsolationMode, RegistrationGuest, RegistrationRequest};

use super::runners;
use crate::BootstrapError;
use crate::host::{HostAgent, HostCommand, HostRegistration, HostRemoval, HostRunner};

const BUILDS: &str = "builds";
const CACHE: &str = "cache";

pub(crate) fn host_registration(
    request: &RegistrationRequest<'_>,
    folder: &Path,
    os: HostOs,
) -> Result<HostRegistration, BootstrapError> {
    // The token is good until the runner is removed. In a container it is revoked before the job, which takes a shell
    // of ours in front of the job's; here nothing does that.
    if request.route.isolation.mode == IsolationMode::Strict {
        return Err(BootstrapError::NotPorted {
            forge: ForgeId::GitLab,
            guest: RegistrationGuest::Host,
        });
    }
    let path = || BootstrapError::UnreadablePath(folder.to_path_buf());
    let folder = Path::new(folder.to_str().ok_or_else(path)?);
    let url = request.forge.registration_url();
    let url = url.trim_end_matches('/');
    let runner = |(index, runner): (usize, super::Runner<'_>)| {
        let (own, token) = (format!("gitlab-{index}"), runner.token.expose());
        let place = |name: &str| folder.join(&own).join(name).to_string_lossy().into_owned();
        let arguments = [
            "run-single",
            "--description",
            &runner.name,
            "--executor",
            "shell",
            "--builds-dir",
            &place(BUILDS),
            "--cache-dir",
            &place(CACHE),
            "--max-builds",
            "1",
        ]
        .map(str::to_owned);
        // Arguments can be seen by every user of the machine. The agent hands its environment on to its job.
        let environment = [("CI_SERVER_URL", url), ("CI_SERVER_TOKEN", token)];
        let environment = environment.map(|(name, value)| (name.to_owned(), value.to_owned()));
        HostRunner {
            folders: [BUILDS, CACHE].map(str::to_owned).into(),
            config: None,
            token: None,
            register: None,
            refusal: None,
            run: HostCommand {
                program: HostAgent::GitLab.program(os).to_owned(),
                arguments: arguments.into(),
                environment: BTreeMap::from(environment),
            },
            input: None,
            settles: false,
            removal: Some(HostRemoval {
                url: format!("{url}/api/v4/runners"),
                body: serde_json::json!({"token": token}).to_string(),
            }),
            folder: own,
        }
    };
    Ok(HostRegistration {
        agent: HostAgent::GitLab,
        runners: (1..).zip(runners(request)?).map(runner).collect(),
    })
}
