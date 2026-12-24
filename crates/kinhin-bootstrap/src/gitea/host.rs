//! The runner on the machine itself. `HostRuntime+Gitea.swift`.

use std::path::Path;

use kinhin_domain::RegistrationRequest;

use crate::BootstrapError;
use crate::host::{HOST_JOB_LOGS, HOST_MARKER, HostFile, HostRegistration, HostRunner};

const CONFIG: &str = "config.yaml";
const TOKEN: &str = ".kinhin-token";

pub(crate) fn host_registration(
    request: &RegistrationRequest<'_>,
    folder: &Path,
) -> Result<HostRegistration, BootstrapError> {
    let path = || BootstrapError::UnreadablePath(folder.to_path_buf());
    let folder = folder.to_str().ok_or_else(path)?;
    let labels = request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec);
    let labels = host_labels(&labels).join(",");
    let url = request.forge.registration_url();
    let count = request.runner_count.max(1);
    let runner = |index: usize| {
        let own = format!("gitea-{index}");
        // The fleet looks for a single runner under the instance's own name.
        let name = if count == 1 {
            request.instance.to_string()
        } else {
            format!("{}-r{index}", request.instance)
        };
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
            config: HostFile {
                name: CONFIG.to_owned(),
                content: config(&Path::new(folder).join(&own)),
            },
            folder: own,
            folders: vec![HOST_JOB_LOGS.to_owned()],
            token: HostFile {
                name: TOKEN.to_owned(),
                content: request.token.expose().clone(),
            },
            register: arguments(&register),
            run: arguments(&["daemon"]),
        }
    };
    Ok(HostRegistration {
        agent: "gitea-runner".to_owned(),
        runners: (1..=count).map(runner).collect(),
    })
}

fn arguments(command: &[&str]) -> Vec<String> {
    let words = ["-c", CONFIG].iter().chain(command);
    words.map(|word| (*word).to_owned()).collect()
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
