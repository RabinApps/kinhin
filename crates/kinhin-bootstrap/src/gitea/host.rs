//! The runner on the machine itself. `HostRuntime+Gitea.swift`.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_domain::{HostOs, IsolationMode, RegistrationRequest};

use crate::BootstrapError;
use crate::host::{
    HOST_JOB_LOGS, HOST_MARKER, HostAgent, HostCommand, HostFile, HostRefusal, HostRegistration, HostRunner,
};
use crate::registration::runner_names;

const CONFIG: &str = "config.yaml";
const TOKEN: &str = ".kinhin-token";
/// What the agent says when the server does not hold the runner to one job. The registration succeeds all the same.
const NOT_EPHEMERAL: &str = "cannot register new runner as ephemeral";
/// The start is the one of the script for containers, by which the fleet knows it.
const REFUSAL: &str = "kinhin: isolation: strict starts no runner here: this server ignores --ephemeral, and a job on the \
                       host could read the runner's credential and take other jobs; upgrade the server (Gitea 1.24+, \
                       Forgejo 15+) or set isolation: shared";

pub(crate) fn host_registration(
    request: &RegistrationRequest<'_>,
    folder: &Path,
    os: HostOs,
) -> Result<HostRegistration, BootstrapError> {
    let path = || BootstrapError::UnreadablePath(folder.to_path_buf());
    let folder = folder.to_str().ok_or_else(path)?;
    let labels = request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec);
    let labels = host_labels(&labels).join(",");
    let url = request.forge.registration_url();
    let is_one_job = request.route.isolation.mode == IsolationMode::Strict;
    let runner = |(index, name): (usize, String)| {
        let own = format!("gitea-{index}");
        let mut register = vec!["register", "--no-interactive"];
        // Swift never asks for this on the machine itself, so there a job can read a credential that outlives it.
        register.extend(is_one_job.then_some("--ephemeral"));
        register.extend([
            "--instance",
            &url,
            "--token-file",
            TOKEN,
            "--name",
            &name,
            "--labels",
            &labels,
        ]);
        HostRunner {
            config: Some(HostFile {
                name: CONFIG.to_owned(),
                content: config(&Path::new(folder).join(&own)),
            }),
            folder: own,
            folders: vec![HOST_JOB_LOGS.to_owned()],
            token: Some(HostFile {
                name: TOKEN.to_owned(),
                content: request.token.expose().clone(),
            }),
            register: Some(command(&register, os)),
            refusal: is_one_job.then(|| HostRefusal {
                said: NOT_EPHEMERAL.to_owned(),
                why: REFUSAL.to_owned(),
            }),
            run: command(&["daemon"], os),
            input: None,
            settles: false,
            removal: None,
        }
    };
    Ok(HostRegistration {
        agent: HostAgent::Gitea,
        runners: (1..).zip(runner_names(request)).map(runner).collect(),
    })
}

fn command(command: &[&str], os: HostOs) -> HostCommand {
    let words = ["-c", CONFIG].iter().chain(command);
    HostCommand {
        program: HostAgent::Gitea.program(os).to_owned(),
        arguments: words.map(|word| (*word).to_owned()).collect(),
        environment: BTreeMap::new(),
    }
}

/// Keeps the folders of jobs and their logs in the runner's own, which is removed with the instance.
fn config(folder: &Path) -> String {
    // JSON text is YAML too, whatever the path holds.
    let path = |name: &str| serde_json::Value::from(folder.join(name).to_string_lossy()).to_string();
    format!(
        "log:\n  job:\n    dir: {}\nhost:\n  workdir_parent: {}\n",
        path(HOST_JOB_LOGS),
        path("work")
    )
}

/// `labels` for jobs that run on the machine itself: with any other schema, or none, the agent would look for Docker.
pub(crate) fn host_labels(labels: &[String]) -> Vec<String> {
    let mut found: Vec<String> = Vec::new();
    for label in labels.iter().map(String::as_str).chain([HOST_MARKER]) {
        let name = label.split(':').find(|part| !part.is_empty()).unwrap_or_default();
        let label = format!("{name}:host");
        if !name.is_empty() && !found.contains(&label) {
            found.push(label);
        }
    }
    found
}
