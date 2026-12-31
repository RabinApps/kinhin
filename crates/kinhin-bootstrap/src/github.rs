//! GitHub. Its runner registers with `config.sh` and runs with `run.sh`, both in a directory of its own.

mod host;
pub(crate) mod install;
pub(crate) mod jit;
mod release;

pub(crate) use host::host_registration;
pub use install::github_runner_install_script;
pub use jit::{runner_process_from_output, runner_process_script};
pub use release::{GITHUB_API, GITHUB_RELEASES, github_runner_asset, github_runner_digest, github_runner_platform};

use kinhin_domain::RegistrationRequest;

use crate::STOP_AGENT;
use crate::guest::Guest;
use crate::quote::shell_quote;
use crate::runner_user::{Directories, PRELUDE, RunnerUser, SANDBOX, Template};
use crate::template::render;

const SHARED: &str = include_str!("scripts/github/shared.sh");
/// In a VM the runner is an ordinary user, and its directory is the one from the image.
const VM: &str = include_str!("scripts/github/vm.sh");
const ISOLATED: &str = include_str!("scripts/github/isolated.sh");
const ISOLATED_AS_ROOT: &str = include_str!("scripts/github/isolated-as-root.sh");
const ISOLATED_REGISTER: &str = include_str!("scripts/github/isolated-register.sh");
const ISOLATED_START: &str = include_str!("scripts/github/isolated-start.sh");

/// Where a container image has the runner, and what the directories of runner users begin with.
const AGENT: &str = "/opt/actions-runner";

/// The registration script.
///
/// The token travels in the environment of `config.sh`, which takes `ACTIONS_RUNNER_INPUT_TOKEN` in place of `--token`:
/// `ps` shows arguments to everyone.
pub(crate) fn registration_script(request: &RegistrationRequest<'_>, guest: Guest) -> String {
    let labels = request
        .labels
        .map_or_else(|| request.forge.labels(), <[String]>::to_vec);
    let values = Values {
        url: shell_quote(&request.forge.registration_url()),
        token: shell_quote(request.token.expose()),
        labels: shell_quote(&labels.join(",")),
        ephemeral: if request.route.ephemeral { "--ephemeral " } else { "" },
    };
    if request.runner_count > 1 || request.route.runner_sandbox {
        isolated(request, &values, guest)
    } else {
        single(request, &values, guest)
    }
}

/// What all runners of an instance have in common.
struct Values {
    url: String,
    token: String,
    labels: String,
    ephemeral: &'static str,
}

fn single(request: &RegistrationRequest<'_>, values: &Values, guest: Guest) -> String {
    let (template, end) = match guest {
        Guest::Container => (SHARED, "\n"),
        Guest::Vm => (VM, ""),
    };
    let script = render(
        template,
        &[
            ("stop_agent", STOP_AGENT),
            ("token", &values.token),
            ("url", &values.url),
            ("labels", &values.labels),
            ("name", &shell_quote(request.instance.as_str())),
            ("ephemeral", values.ephemeral),
        ],
    );
    script + end
}

/// One guest user per runner. Every runner registers before the first one starts, since a started runner already runs
/// job code. One that cannot register is left out, and the script fails only when none can.
fn isolated(request: &RegistrationRequest<'_>, values: &Values, guest: Guest) -> String {
    let count = request.runner_count.max(1);
    let is_sandboxed = request.route.runner_sandbox;
    let template = guest.path("actions-runner");
    let mut users = String::new();
    let mut registrations = String::new();
    let mut starts = String::new();
    for index in 1..=count {
        let user = RunnerUser::new(index);
        let directory = format!("{AGENT}-{index}");
        let work = match guest {
            Guest::Container => format!("/opt/work-{index}"),
            Guest::Vm => format!("_work-{index}"),
        };
        let directories = Directories {
            agent: &directory,
            template: Some(Template {
                path: &template,
                program: "config.sh",
                fallback: None,
            }),
            // In a VM it is in the directory of the runner.
            work: (guest == Guest::Container).then_some(&*work),
        };
        users += &user.set_up_script(&directories, request.route.runner_user_sudo);
        users.push_str("\n\n");
        // The fleet looks for a single runner under the instance's own name.
        let name = if count == 1 {
            request.instance.to_string()
        } else {
            format!("{}-r{index}", request.instance)
        };
        let index = index.to_string();
        registrations += &render(
            ISOLATED_REGISTER,
            &[
                ("index", &index),
                ("count", &count.to_string()),
                ("user", user.name()),
                (
                    "write_token",
                    &user.secret_file_script(&values.token, &format!("{directory}/.kinhin-token")),
                ),
                ("url", &values.url),
                ("labels", &values.labels),
                ("name", &shell_quote(&name)),
                ("ephemeral", values.ephemeral),
                ("work", &work),
                (
                    "skipped",
                    &shell_quote(&format!("kinhin: skipping runner {name}: config.sh failed with exit ")),
                ),
            ],
        );
        registrations.push('\n');
        let start = if is_sandboxed { "kinhin_start" } else { "kinhin_as" };
        starts += &render(
            ISOLATED_START,
            &[("index", &index), ("user", user.name()), ("start", start)],
        );
        starts.push('\n');
    }
    let slots: Vec<_> = (1..=count).map(|index| format!("$runner_slot_{index}")).collect();
    let as_root = match guest {
        Guest::Container => render(ISOLATED_AS_ROOT, &[("stop_agent", STOP_AGENT)]) + "\n",
        Guest::Vm => String::new(),
    };
    render(
        ISOLATED,
        &[
            ("as_root", &as_root),
            ("prelude", PRELUDE),
            ("sandbox", if is_sandboxed { SANDBOX } else { "" }),
            ("users", &users),
            ("registrations", &registrations),
            ("slots", &slots.concat()),
            ("starts", &starts),
        ],
    )
}
