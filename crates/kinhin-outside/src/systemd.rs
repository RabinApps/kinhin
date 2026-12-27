//! The systemd unit of a helper. The daemon's own unit ends every process in its control group when it restarts, so the
//! helper gets a transient unit of the user's systemd.
//!
//! The credential goes over a FIFO that the unit opens as its standard input. It never touches a disk, and only the path
//! of the FIFO is in the unit, its command line and the journal. `--pipe` would pass the input too, but keeps
//! `systemd-run` waiting in the daemon's control group for as long as the helper lives.

use std::collections::BTreeMap;

use kinhin_domain::InstanceId;

use crate::layout::Layout;

/// The first argument of kinhin's command when it is to be the helper of an instance.
pub const HELPER_ARGUMENT: &str = "__outside-runner";

/// The variables of this process that a helper gets. A token for the forge can be among the others.
const KEPT: [&str; 12] = [
    "PATH",
    "HOME",
    "USER",
    "LOGNAME",
    "TMPDIR",
    "LANG",
    "XDG_RUNTIME_DIR",
    "KINHIN_SUPPORT_DIR",
    "TART_HOME",
    // Where Docker is, as this process found it. The Swift engine leaves them out, so its helper finds no rootless Docker.
    "DOCKER_CONFIG",
    "DOCKER_CONTEXT",
    "DOCKER_HOST",
];

/// The service of an instance; `None` when its name is too long for one. An id has only characters that a unit name may
/// have.
#[must_use]
pub fn unit_name(id: &InstanceId) -> Option<String> {
    let name = format!("kinhin-outside-{id}.service");
    (name.len() <= 255).then_some(name)
}

/// What of `environment` a helper gets, and the switch of a trial.
pub fn helper_environment(
    environment: impl IntoIterator<Item = (String, String)>,
    trial_switches: &[&str],
) -> BTreeMap<String, String> {
    let is_kept = |name: &str| KEPT.contains(&name) || trial_switches.contains(&name);
    environment.into_iter().filter(|(name, _)| is_kept(name)).collect()
}

/// The arguments of `systemd-run`. The helper's output is dropped and its errors go to its log, so the journal gets
/// neither.
#[must_use]
pub fn run_arguments(unit: &str, layout: &Layout, cli: &str, environment: &BTreeMap<String, String>) -> Vec<String> {
    let mut arguments = [
        "--user",
        "--collect",
        "--quiet",
        "--unit",
        unit,
        "--property=KillMode=control-group",
    ]
    .map(str::to_owned)
    .to_vec();
    arguments.extend([
        format!("--property=StandardInput=file:{}", layout.start_input()),
        "--property=StandardOutput=null".to_owned(),
        format!("--property=StandardError=append:{}", layout.helper_log()),
        format!("--working-directory={}", layout.root()),
    ]);
    arguments.extend(
        environment
            .iter()
            .map(|(name, value)| format!("--setenv={name}={value}")),
    );
    // systemd expands `$` in the arguments after the program, and reads `$$` as one.
    let directory = layout.root().replace('$', "$$");
    arguments.extend(["--".to_owned(), cli.to_owned(), HELPER_ARGUMENT.to_owned(), directory]);
    arguments
}
