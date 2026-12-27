//! The runner of a job from Kinhin Relay. GitHub's starts like one of a scale set. A job of a Gitea or GitLab server comes
//! with a runner that Relay has registered there for this job alone, so nothing here registers one: the server's own
//! runner program gets the credentials and takes the one job.
//!
//! No image of a Relay account has these programs, so each instance downloads the one that it needs.

use kinhin_domain::RegistrationRequest;
use serde::{Deserialize, Serialize};
use serde_json::json;

use crate::BootstrapError;
use crate::container::verified_download_of;
use crate::gitea::GITEA_RUNNER_RELEASES;
use crate::github::jit;
use crate::gitlab::GITLAB_RUNNER_RELEASES;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::template::render;

/// The versions that Relay's own command line runs its jobs with, tested together with it.
const GITEA_VERSION: &str = "6.2.1";
const GITLAB_VERSION: &str = "19.7.0";

/// What a runner logs once it has its job.
const GITEA_TAKEN: &str = "'msg=\"task '";
const GITLAB_TAKEN: &str = "'Checking for jobs.*received'";

const START: &str = include_str!("scripts/relay/start.sh");
const GITEA: &str = include_str!("scripts/relay/gitea.sh");
const GITEA_RUN: &str = include_str!("scripts/relay/gitea-run.sh");
const GITLAB: &str = include_str!("scripts/relay/gitlab.sh");
const GITLAB_RUN: &str = include_str!("scripts/relay/gitlab-run.sh");

/// The server that a [`PushedRunner`] belongs to.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum PushedForge {
    /// Gitea.
    Gitea,
    /// GitLab.
    GitLab,
}

/// A runner that Relay registered with a server for one job.
#[derive(Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PushedRunner {
    /// What the server is.
    pub forge: PushedForge,
    /// Its address, without a slash at the end.
    pub server: String,
    /// The server's number of the runner.
    pub id: String,
    /// Gitea's other name for it.
    #[serde(default)]
    pub uuid: Option<String>,
    /// What the runner logs in with.
    pub token: String,
    /// The name that the server shows.
    pub name: String,
    /// The label that only this job asks for.
    pub label: String,
}

impl PushedRunner {
    /// What is wrong with it as the runner of the job `route`, without its token or an address that may hold a password.
    ///
    /// # Errors
    /// Why it cannot be started.
    pub fn check(&self, route: &str) -> Result<(), &'static str> {
        let is_plain = |text: &str| !text.is_empty() && !text.chars().any(char::is_control);
        if ![&self.token, &self.name, &self.label]
            .into_iter()
            .all(|text| is_plain(text))
        {
            return Err("its token, name or label is empty or has control characters");
        }
        // A colon would give the label a schema, which says where Gitea's runner has its steps.
        let is_name = |byte: u8| byte.is_ascii_alphanumeric() || b"-_.".contains(&byte);
        if !self.label.ends_with(&format!("-{route}")) || !self.label.bytes().all(is_name) {
            return Err("its label is not for this job");
        }
        if self.forge == PushedForge::Gitea && (self.number().is_none() || self.uuid.is_none()) {
            return Err("it has no id or uuid for Gitea");
        }
        Ok(())
    }

    fn number(&self) -> Option<i64> {
        self.id.parse().ok()
    }

    /// The text that stands for it where a runner of GitHub has its config. [`registration_script`] reads it back.
    #[must_use]
    pub fn to_config(&self) -> String {
        json!(self).to_string()
    }

    /// `None` for the config of GitHub's runner, which is base64 and so never an object.
    fn from_config(config: &str) -> Option<Self> {
        serde_json::from_str(config).ok()
    }
}

/// The script that starts the runner of a job, which [`runner_process_script`](crate::runner_process_script) looks at.
///
/// # Errors
/// [`BootstrapError::MissingJitConfig`] when the job came without one, and [`BootstrapError::SandboxedRelayRunner`] for a
/// runner of Gitea or GitLab in a sandbox.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> Result<String, BootstrapError> {
    let configs = jit::configs(request)?;
    let Some(runner) = configs.first().and_then(|config| PushedRunner::from_config(config)) else {
        return jit::watched_registration_script(request, guest);
    };
    if request.route.runner_sandbox {
        return Err(BootstrapError::SandboxedRelayRunner);
    }
    let (around, state) = jit::Around::watched(guest);
    let (download, settings, run, taken) = match runner.forge {
        PushedForge::Gitea => (
            gitea_download(),
            gitea_settings(&runner),
            render(GITEA_RUN, &[("taken", GITEA_TAKEN)]),
            GITEA_TAKEN,
        ),
        PushedForge::GitLab => (
            gitlab_download(),
            render(GITLAB, &[("token", &shell_quote(&runner.token))]),
            GITLAB_RUN.to_owned(),
            GITLAB_TAKEN,
        ),
    };
    let script = render(
        START,
        &[
            ("directory", &guest.word("kinhin-relay-runner")),
            ("download", &download),
            ("settings", &settings),
            ("before", &around.before),
            ("run", &shell_quote(&run)),
            ("server", &shell_quote(&runner.server)),
            ("name", &shell_quote(&runner.name)),
            ("after", &around.after),
            ("taken", taken),
            ("state", state),
        ],
    );
    Ok(script)
}

/// The `.runner` file that `gitea-runner register --ephemeral` would have written. `:host` has the steps in the instance
/// itself, as GitHub's runner has them.
fn gitea_settings(runner: &PushedRunner) -> String {
    let registration = json!({
        "id": runner.number(),
        "uuid": runner.uuid,
        "name": runner.name,
        "token": runner.token,
        "address": runner.server,
        "labels": [format!("{}:host", runner.label)],
        "ephemeral": true,
    });
    render(GITEA, &[("registration", &shell_quote(&registration.to_string()))])
}

fn gitea_download() -> String {
    let release = format!("{GITEA_RUNNER_RELEASES}/gitea/runner/releases/download/v{GITEA_VERSION}");
    let program = format!("gitea-runner-{GITEA_VERSION}-$kinhin_system-$kinhin_arch");
    download(&release, &program, "checksums.txt")
}

fn gitlab_download() -> String {
    let release = format!("{GITLAB_RUNNER_RELEASES}/v{GITLAB_VERSION}");
    let program = "binaries/gitlab-runner-$kinhin_system-$kinhin_arch";
    download(&release, program, "release.sha256")
}

/// Downloads `program`, whose name the shell completes, and checks it with the release's own `list`.
fn download(release: &str, program: &str, list: &str) -> String {
    let digest = format!(
        "curl --proto-redir '=https' --tlsv1.2 -fsSL '{release}/{list}' | awk -v a=\"{program}\" \
         '{{ sub(/^[*.\\/]+/, \"\", $2) }} $2 == a {{ print $1 }}' | head -1"
    );
    verified_download_of(&format!("\"{release}/{program}\""), "runner", &digest)
}
