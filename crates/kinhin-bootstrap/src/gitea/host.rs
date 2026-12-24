//! The runner on the machine itself. `HostRuntime+Gitea.swift`.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_domain::{HostOs, RegistrationRequest};

use crate::BootstrapError;
use crate::host::{HOST_JOB_LOGS, HOST_MARKER, HostAgent, HostCommand, HostFile, HostRegistration, HostRunner};
use crate::registration::runner_names;

const CONFIG: &str = "config.yaml";
const TOKEN: &str = ".kinhin-token";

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
    let runner = |(index, name): (usize, String)| {
        let own = format!("gitea-{index}");
        let register = [
            "register",
            "--no-interactive",
            "--instance",
            &url,
            "--token-file",
            TOKEN,
            "--name",
            &name,
            "--labels",
            &labels,
        ];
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
            run: command(&["daemon"], os),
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
fn host_labels(labels: &[String]) -> Vec<String> {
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
