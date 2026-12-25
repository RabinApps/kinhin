//! What a Tart VM needs before the registration script of a forge, which runs over SSH as the user of the image.

use crate::quote::shell_quote;
use crate::template::render;

mod strict;

pub use strict::{remove_runner_script, strict_guest_script};

/// Gives the runners, and so their jobs, the `PATH` of a login. SSH starts a shell on macOS with the directories of the
/// system only, where neither Homebrew nor a toolchain is. Comes first.
pub const LOGIN_PATH: &str = include_str!("scripts/vm/login-path.sh");

const LOCK_ADMIN: &str = include_str!("scripts/vm/lock-admin.sh");
const REPLACE_PASSWORD: &str = include_str!("scripts/vm/replace-password.sh").trim_ascii_end();
const STOP_GUEST_AGENT: &str = include_str!("scripts/vm/stop-guest-agent.sh");

/// Keeps the users of several runners in one VM from its own user, who may use `sudo` without a password. A single
/// runner is that user, so there it guards nothing.
///
/// The images give that user a password everybody knows, so it gets a random one that nothing keeps. On macOS Tart's
/// guest agent goes too, since it runs what any user of the VM asks for as that user: from then on `tart exec` fails and
/// only SSH reaches the VM. The script ends with an error when one of the two did not work.
///
/// This does not part the runners on the network of the VM. For strict ones [`strict_guest_script`] follows, which does.
#[must_use]
pub fn shared_guest_script() -> String {
    let lock = render(LOCK_ADMIN, &[("replace_password", &shell_quote(REPLACE_PASSWORD))]);
    lock + "\n" + STOP_GUEST_AGENT
}
