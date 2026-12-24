//! Gitea and Forgejo. Both use Gitea's runner, `gitea-runner`, whose command line has `register` and `daemon` only.

mod host;
mod install;
mod release;

pub(crate) use host::host_registration;
pub use install::gitea_runner_install_script;
pub use release::{GITEA_RUNNER_RELEASES, gitea_runner_asset, gitea_runner_platform, published_digest};

use kinhin_domain::{IsolationMode, RegistrationRequest};

use crate::STOP_AGENT;
use crate::quote::shell_quote;
use crate::runner_user::{Directories, PRELUDE, RunnerUser, SANDBOX};
use crate::template::render;

const SHARED: &str = include_str!("scripts/gitea/shared.sh");
const STRICT: &str = include_str!("scripts/gitea/strict.sh");
const ISOLATED: &str = include_str!("scripts/gitea/isolated.sh");
const ISOLATED_REGISTER: &str = include_str!("scripts/gitea/isolated-register.sh");
const ISOLATED_START: &str = include_str!("scripts/gitea/isolated-start.sh");

/// The registration script for a Linux container, where the image has the runner in `/opt/gitea-runner` and the script
/// runs as root. Each runner gets its own `run-N` directory there: `register` writes `.runner` into the working
/// directory, and the daemon reads it from there. The token travels in a file only its reader can open, because `ps`
/// shows arguments to everyone.
pub(crate) fn container_registration_script(request: &RegistrationRequest<'_>) -> String {
    let labels = request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec);
    if request.route.isolation.mode == IsolationMode::Strict {
        strict(request, &labels)
    } else if request.runner_count > 1 || request.route.runner_sandbox {
        isolated(request, &labels)
    } else {
        single(SHARED, request, &labels)
    }
}

/// One runner, whose job cannot read its credential. It serves one job, so there is never a second runner or a sandbox,
/// whatever the request says.
///
/// The server gives an ephemeral runner one job (Gitea 1.24, Forgejo 15). An older one ignores that, so the script also
/// starts the daemon with `--once`, hands it the registration through a pipe and leaves no copy on disk. It refuses to
/// start on such a server when the job could read the daemon's memory, because the image has a runner that kinhin did
/// not build ([`gitea_runner_install_script`]). The handover is the last step: the script's own shell holds the tokens,
/// so it must be gone before a job starts.
fn strict(request: &RegistrationRequest<'_>, labels: &[String]) -> String {
    let labels: Vec<String> = labels.iter().map(|label| canonical_label(label)).collect();
    single(STRICT, request, &labels)
}

/// `label` as the daemon writes it back: one without a schema runs on the host. The daemon rewrites `.runner`,
/// credential and all, when a label is in another form.
fn canonical_label(label: &str) -> String {
    if label.contains(':') {
        label.to_owned()
    } else {
        format!("{label}:host")
    }
}

fn single(template: &str, request: &RegistrationRequest<'_>, labels: &[String]) -> String {
    let script = render(
        template,
        &[
            ("stop_agent", STOP_AGENT),
            ("token", &shell_quote(request.token.expose())),
            ("url", &shell_quote(&request.forge.registration_url())),
            ("labels", &shell_quote(&labels.join(","))),
            ("name", &shell_quote(request.instance.as_str())),
        ],
    );
    script + "\n"
}

/// One guest user per runner. Every runner registers before the first one starts, since a started runner already runs
/// job code.
fn isolated(request: &RegistrationRequest<'_>, labels: &[String]) -> String {
    let count = request.runner_count;
    let url = shell_quote(&request.forge.registration_url());
    let token = shell_quote(request.token.expose());
    let labels = shell_quote(&labels.join(","));
    let mut registrations = String::new();
    let mut starts = String::new();
    for index in 1..=count.max(1) {
        let user = RunnerUser::new(index);
        let index = index.to_string();
        let directory = format!("/opt/gitea-runner/run-{index}");
        let directories = Directories {
            agent: &directory,
            template: None,
            work: None,
        };
        // The fleet looks for a single runner under the instance's own name.
        let name = if count == 1 {
            request.instance.to_string()
        } else {
            format!("{}-r{index}", request.instance)
        };
        registrations += &render(
            ISOLATED_REGISTER,
            &[
                ("index", &index),
                ("count", &count.to_string()),
                ("user", user.name()),
                (
                    "set_up_user",
                    &user.set_up_script(&directories, request.route.runner_user_sudo),
                ),
                (
                    "write_token",
                    &user.secret_file_script(&token, &format!("{directory}/.kinhin-token")),
                ),
                ("url", &url),
                ("labels", &labels),
                ("name", &shell_quote(&name)),
            ],
        );
        registrations.push('\n');
        starts += &render(
            ISOLATED_START,
            &[
                ("index", &index),
                ("user", user.name()),
                (
                    "start",
                    if request.route.runner_sandbox {
                        "kinhin_start"
                    } else {
                        "kinhin_as"
                    },
                ),
            ],
        );
        starts.push('\n');
    }
    let sandbox = if request.route.runner_sandbox {
        format!("\n{SANDBOX}")
    } else {
        String::new()
    };
    render(
        ISOLATED,
        &[
            ("stop_agent", STOP_AGENT),
            ("prelude", PRELUDE),
            ("sandbox", &sandbox),
            ("registrations", &registrations),
            ("starts", &starts),
        ],
    )
}
