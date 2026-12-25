//! Keeping strict runners apart that share a macOS VM, and removing one of them while the others work.
//! `RunnerBootstrap+StrictGuestNetwork.swift` and `reapRunnerUserScript` in `RunnerBootstrap+StrictGuest.swift`.

use crate::quote::shell_quote;
use crate::runner_user::{PRELUDE, RunnerUser};
use crate::template::render;

const PART_NETWORK: &str = include_str!("../scripts/vm/part-network.sh");
/// Decides for each connection inside the VM. Runs there as root.
const GATEKEEPER: &str = include_str!("../scripts/vm/netgate.pl").trim_ascii_end();
const REMOVE_RUNNER: &str = include_str!("../scripts/vm/remove-runner.sh");
const REMOVE_RUNNER_USER: &str = include_str!("../scripts/vm/remove-runner-user.sh").trim_ascii_end();

/// The port on which runner 0 would listen while the rules are tried.
const PROBE_PORT: usize = 49_400;

/// Creates the users of `runners` strict runners that share a VM, without `sudo` and Docker, and then keeps each of them
/// from every socket of the others, over IPv4 and IPv6. Follows [`shared_guest_script`](super::shared_guest_script).
///
/// The rules are those of `pf`, which send what stays inside the VM through a gatekeeper that runs as root. A runner's
/// user can change neither. The script then tries, as every user, to reach its own listener and those of all the others.
/// It ends with an error unless that went as it should, and before any runner is registered. When the gatekeeper ends
/// later, nothing inside the VM gets through any more.
///
/// It also ends with an error in a Linux guest, where nothing tells who owns a listener, and in one without a tool it
/// needs, which it names.
#[must_use]
pub fn strict_guest_script(runners: usize) -> String {
    let users: Vec<_> = (1..=runners).map(RunnerUser::new).collect();
    let created = lines(users.iter().map(|user| user.create_script(false)));
    format!(
        "{PRELUDE}\nset -e\nKINHIN_NO_DOCKER_GROUP=1; export KINHIN_NO_DOCKER_GROUP\n{created}\n{}\nset +e\n",
        part_network(&users)
    )
}

fn part_network(users: &[RunnerUser]) -> String {
    let each = |line: &dyn Fn(&RunnerUser) -> String| lines(users.iter().map(line));
    let port = |user: &RunnerUser| PROBE_PORT + user.index();
    let known = each(&|user| {
        let name = user.name();
        format!("id -u {name} >/dev/null 2>&1 || kinhin_net_fail \"user {name} does not exist\"")
    });
    let listeners = each(&|user| {
        let (name, port) = (user.name(), port(user));
        format!("kinhin_listen {name} 0.0.0.0 {port}\nkinhin_listen {name} ::1 {port}")
    });
    let own = each(&|user| {
        let (name, index, port) = (user.name(), user.index(), port(user));
        format!(
            "  kinhin_connect {name} \"$kinhin_host\" {port} || kinhin_net_fail \"runner {index} lost its own loopback \
             service on $kinhin_host\""
        )
    });
    let pairs = users
        .iter()
        .flat_map(|user| users.iter().map(move |other| (user, other)));
    let siblings = pairs.filter(|(user, other)| user.index() != other.index());
    let siblings = siblings.map(|(user, other)| {
        format!(
            "  if kinhin_connect {} \"$kinhin_host\" {}; then kinhin_net_fail \"runner {} still reaches runner {} on \
             $kinhin_host\"; fi",
            user.name(),
            port(other),
            user.index(),
            other.index()
        )
    });
    let values = [
        ("users", &*known),
        ("gatekeeper", GATEKEEPER),
        ("uids", &each(&|user| format!("    <string>{}</string>", user.mac_id()))),
        ("listeners", &listeners),
        ("own", &own),
        ("siblings", &lines(siblings)),
    ];
    render(PART_NETWORK, &values)
}

fn lines(lines: impl Iterator<Item = String>) -> String {
    lines.collect::<Vec<_>>().join("\n")
}

/// Removes the user of runner `index`, counted from 1, and everything it left in a VM whose other runners go on: its
/// processes, its scheduled jobs, its shared memory and its files. No user is used twice, and the rules between the others
/// are not touched.
///
/// It ends with an error unless all of that is gone, so that the VM can be removed instead. A user that is gone already
/// is fine.
#[must_use]
pub fn remove_runner_script(index: usize) -> String {
    let user = RunnerUser::new(index);
    let values = [("user", user.name()), ("remove_user", &shell_quote(REMOVE_RUNNER_USER))];
    render(REMOVE_RUNNER, &values)
}
