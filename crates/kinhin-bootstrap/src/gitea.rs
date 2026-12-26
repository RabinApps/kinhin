//! Gitea and Forgejo. Both use Gitea's runner, `gitea-runner`, whose command line has `register` and `daemon` only.

mod host;
pub(crate) mod install;
mod release;

pub(crate) use host::{host_labels, host_registration};
pub use install::gitea_runner_install_script;
pub use release::{GITEA_RUNNER_RELEASES, gitea_runner_asset, gitea_runner_platform, published_digest};

use kinhin_domain::{IsolationMode, RegistrationRequest};

use crate::STOP_AGENT;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::runner_user::{Directories, PRELUDE, RunnerUser, SANDBOX};
use crate::template::render;

const SHARED: &str = include_str!("scripts/gitea/shared.sh");
const REGISTER: &str = include_str!("scripts/gitea/register.sh");
const REGISTER_ONE_JOB: &str = include_str!("scripts/gitea/register-one-job.sh");
const STRICT: &str = include_str!("scripts/gitea/strict.sh");
const ISOLATED: &str = include_str!("scripts/gitea/isolated.sh");
const ISOLATED_REGISTER: &str = include_str!("scripts/gitea/isolated-register.sh");
const ISOLATED_COMMAND: &str = include_str!("scripts/gitea/isolated-register-command.sh");
const COPY_BINARY: &str = include_str!("scripts/gitea/copy-binary.sh");
const ISOLATED_START: &str = include_str!("scripts/gitea/isolated-start.sh");

/// What a strict runner in a VM says when the server gives its credential more than one job.
const NOT_ONE_JOB: &str = "kinhin: isolation: strict starts no runner here: this server did not register the runner as \
    ephemeral (needs Gitea 1.24+ or Forgejo 15+), so job code could use the runner's credentials to fetch more jobs; \
    upgrade the server or set isolation: shared";

/// The registration script. Each runner gets a `run-N` directory of its own: `register` writes `.runner` into the working
/// directory, and the daemon reads it from there. The token travels in a file only its reader can open, because `ps`
/// shows arguments to everyone.
///
/// A strict runner in a VM is the user of the VM, as its job is, so nothing hides its credential. The server must take it
/// for one job, or the script stops before there is a runner.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> String {
    let labels = request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec);
    let is_strict = request.route.isolation.mode == IsolationMode::Strict;
    if is_strict && guest == Guest::Container {
        strict(request, &labels)
    } else if request.runner_count > 1 || request.route.runner_sandbox {
        isolated(request, &labels, guest, is_strict)
    } else {
        single(SHARED, request, &labels, guest, is_strict)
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
    single(STRICT, request, &labels, Guest::Container, true)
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

fn single(
    template: &str,
    request: &RegistrationRequest<'_>,
    labels: &[String],
    guest: Guest,
    has_one_job: bool,
) -> String {
    let agent = guest.between_quotes("gitea-runner");
    let (url, labels) = (
        shell_quote(&request.forge.registration_url()),
        shell_quote(&labels.join(",")),
    );
    let name = shell_quote(request.instance.as_str());
    let register = register_script(
        &render(
            REGISTER,
            &[
                ("agent", &agent),
                ("ephemeral", ephemeral_flag(has_one_job)),
                ("url", &url),
                ("labels", &labels),
                ("name", &name),
            ],
        ),
        has_one_job,
    );
    let script = render(
        template,
        &[
            ("stop_agent", STOP_AGENT),
            ("agent", &agent),
            ("register", &register),
            ("token", &shell_quote(request.token.expose())),
            ("url", &url),
            ("labels", &labels),
            ("name", &name),
        ],
    );
    script + "\n"
}

const fn ephemeral_flag(has_one_job: bool) -> &'static str {
    if has_one_job { "--ephemeral " } else { "" }
}

/// `command`, which registers a runner. With `has_one_job` the script ends when the server ignored `--ephemeral`: the
/// runner's program says so and is content.
fn register_script(command: &str, has_one_job: bool) -> String {
    if has_one_job {
        let values = [("command", command), ("refused", &shell_quote(NOT_ONE_JOB))];
        render(REGISTER_ONE_JOB, &values)
    } else {
        format!("{command} >/dev/null")
    }
}

/// One guest user per runner. Every runner registers before the first one starts, since a started runner already runs
/// job code.
fn isolated(request: &RegistrationRequest<'_>, labels: &[String], guest: Guest, has_one_job: bool) -> String {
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
        let register = render(
            ISOLATED_COMMAND,
            &[
                ("index", &index),
                ("user", user.name()),
                ("ephemeral", ephemeral_flag(has_one_job)),
                // What it says tells whether the server heeded that.
                ("output", if has_one_job { "2>&1" } else { ">/dev/null" }),
                ("url", &url),
                ("labels", &labels),
                ("name", &shell_quote(&name)),
            ],
        );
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
                ("register", &register_script(&register, has_one_job)),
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
    // The runner users cannot enter the home directory that a VM has the program in.
    let copy_binary = if guest == Guest::Vm { COPY_BINARY } else { "" };
    render(
        ISOLATED,
        &[
            ("copy_binary", copy_binary),
            ("stop_agent", STOP_AGENT),
            ("prelude", PRELUDE),
            ("sandbox", &sandbox),
            ("registrations", &registrations),
            ("starts", &starts),
        ],
    )
}
