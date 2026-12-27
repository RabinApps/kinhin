//! The commands that kinhin runs itself for a runner that stays outside its guests. No user calls them.

use std::ffi::OsString;
#[cfg(target_os = "linux")]
use std::io::{self, Write as _};

#[cfg(target_os = "linux")]
use kinhin_daemon::outside::confinement::CONFINE_ARGUMENT;
#[cfg(target_os = "linux")]
use kinhin_daemon::outside::linux::confine::become_confined;
use kinhin_daemon::outside::shims::RELAY_ARGUMENT;
use kinhin_daemon::outside::systemd::HELPER_ARGUMENT;
use kinhin_daemon::outside::unix::processes::begin_session;
use kinhin_daemon::outside::unix::sockets::relay_command;
use tokio::runtime::Runtime;

use crate::Process;
use crate::failure::NEEDS_ATTENTION;

/// The word that asks for a command, and that command with its arguments.
type Named = (&'static str, fn(Vec<String>) -> OutsideCommand);

const HELPER: Named = (HELPER_ARGUMENT, OutsideCommand::Helper);
const RELAY: Named = (RELAY_ARGUMENT, OutsideCommand::Relay);
#[cfg(target_os = "linux")]
const CONFINED: Named = (CONFINE_ARGUMENT, OutsideCommand::Confined);

#[cfg(target_os = "linux")]
const COMMANDS: [Named; 3] = [HELPER, RELAY, CONFINED];
#[cfg(not(target_os = "linux"))]
const COMMANDS: [Named; 2] = [HELPER, RELAY];

/// One of them, with the arguments after its name.
#[derive(Debug, PartialEq, Eq)]
pub enum OutsideCommand {
    /// Looks after the runner of one instance until that ends: `__outside-runner <folder>`.
    Helper(Vec<String>),
    /// The `tart` and `sshpass` of that runner: `__outside-runner-relay <socket> <tool> …`.
    Relay(Vec<String>),
    /// Becomes the runner's program, held in by Landlock: `__outside-runner-exec [options] -- <program> …`.
    #[cfg(target_os = "linux")]
    Confined(Vec<String>),
}

impl OutsideCommand {
    /// The one that a command line with the name of this program first asks for, if it does.
    #[must_use]
    pub fn of(arguments: impl IntoIterator<Item = OsString>) -> Option<Self> {
        let mut words = arguments.into_iter().skip(1);
        let name = words.next()?;
        let (_, kind) = COMMANDS.into_iter().find(|(known, _)| name == *known)?;
        let words = words.map(|word| word.to_string_lossy().into_owned()).collect();
        Some(kind(words))
    }

    /// Runs it, and returns its exit status.
    #[must_use]
    pub fn run(self, process: Process) -> u8 {
        match self {
            // Before anything starts a thread: Landlock holds the one that asks for it.
            #[cfg(target_os = "linux")]
            Self::Confined(words) => {
                let (code, why) = become_confined(&words);
                // Nobody is left to tell when that fails.
                let _ = writeln!(io::stderr(), "kinhin: {why}");
                code
            }
            Self::Relay(words) => on_runtime(relay_command(&words)),
            Self::Helper(words) => {
                begin_session();
                on_runtime(crate::help_outside_runner(process, words))
            }
        }
    }
}

fn on_runtime(work: impl Future<Output = u8>) -> u8 {
    // Only a system that starts no thread any more has none.
    Runtime::new().map_or(NEEDS_ATTENTION, |runtime| {
        let code = runtime.block_on(work);
        // A thread can still wait for input that never comes.
        runtime.shutdown_background();
        code
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_name_picks_its_command() {
        let command = |words: &str| OutsideCommand::of(words.split(' ').map(OsString::from));
        assert_eq!(
            command("kinhin __outside-runner /a/b"),
            Some(OutsideCommand::Helper(vec!["/a/b".to_owned()]))
        );
        assert_eq!(
            command("kinhin __outside-runner-relay s tart list"),
            Some(OutsideCommand::Relay(["s", "tart", "list"].map(str::to_owned).to_vec()))
        );
        #[cfg(target_os = "linux")]
        assert_eq!(
            command("kinhin __outside-runner-exec"),
            Some(OutsideCommand::Confined(vec![]))
        );
        assert_eq!(command("kinhin status"), None);
        assert_eq!(command("kinhin"), None);
        // The name of the program is nobody's command.
        assert_eq!(command("__outside-runner"), None);
    }
}
