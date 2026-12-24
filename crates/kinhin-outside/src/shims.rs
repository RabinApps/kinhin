//! The `tart` and `sshpass` that Atlassian's scripts find first on their `PATH`. Each hands its arguments to the helper.

use crate::layout::Layout;
use crate::text::shell_word;

/// The first argument of kinhin's command when a shim calls it.
pub const RELAY_ARGUMENT: &str = "__outside-runner-relay";
/// The programs that are replaced.
pub const TOOLS: [&str; 2] = ["tart", "sshpass"];
/// The copy of kinhin's command among them. A copy, because an update replaces kinhin while the runner goes on.
pub const RELAY: &str = "relay";

/// The text of the shim for `tool`.
#[must_use]
pub fn script(tool: &str, layout: &Layout) -> String {
    let relay = shell_word(&format!("{}/shims/{RELAY}", layout.link()));
    let socket = shell_word(&layout.broker_socket());
    format!("#!/bin/bash\nexec {relay} {RELAY_ARGUMENT} {socket} {tool} \"$@\"\n")
}
