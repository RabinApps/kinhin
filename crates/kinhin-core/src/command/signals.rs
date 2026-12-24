//! Stopping a command, on each system.

pub(super) use platform::{Signals, exit_code, lead_a_group};

#[cfg(unix)]
mod platform {
    use std::os::unix::process::ExitStatusExt;
    use std::process::ExitStatus;

    use rustix::process::{Pid, Signal, kill_process, kill_process_group};
    use tokio::process::{Child, Command};

    use super::super::Reach;

    /// Where the signals for a command go.
    pub(in super::super) struct Signals {
        /// The command. It leads a group of its own, so this is the group's number too.
        leader: Option<Pid>,
        reach: Reach,
    }

    impl Signals {
        pub(in super::super) fn new(child: &Child, reach: Reach) -> Self {
            let id = child.id().and_then(|id| i32::try_from(id).ok());
            Self {
                leader: id.and_then(Pid::from_raw),
                reach,
            }
        }

        /// Asks a command that has not been waited for to end, or, when it did not listen, ends it.
        pub(in super::super) fn stop(&self, _child: &mut Child, was_asked: bool) {
            let signal = if was_asked { Signal::KILL } else { Signal::TERM };
            let send = match self.reach {
                Reach::Process => kill_process,
                Reach::Group => kill_process_group,
            };
            // It fails when the command has just ended.
            let _ = self.leader.map(|leader| send(leader, signal));
        }

        /// Ends what the command left behind in its group. The group's number stays taken while it has members.
        pub(in super::super) fn kill_rest(&self) {
            let group = self.leader.filter(|_| self.reach == Reach::Group);
            // It fails when nothing was left.
            let _ = group.map(|group| kill_process_group(group, Signal::KILL));
        }
    }

    /// The status it exited with, or the number of the signal that ended it.
    pub(in super::super) fn exit_code(status: ExitStatus) -> i32 {
        status.code().or(status.signal()).unwrap_or_default()
    }

    /// Makes the command the leader of its own group, so that a Ctrl-C in our terminal does not reach it.
    pub(in super::super) fn lead_a_group(command: &mut Command) {
        command.process_group(0);
    }
}

#[cfg(windows)]
mod platform {
    use std::process::ExitStatus;

    use tokio::process::{Child, Command};

    use super::super::Reach;

    /// Windows has no signals: a command cannot be asked, only ended, and only by itself.
    pub(in super::super) struct Signals;

    impl Signals {
        pub(in super::super) fn new(_child: &Child, _reach: Reach) -> Self {
            Self
        }

        #[allow(clippy::unused_self, reason = "the same interface as on Unix")]
        pub(in super::super) fn stop(&self, child: &mut Child, _was_asked: bool) {
            // It fails when the command has just ended.
            let _ = child.start_kill();
        }

        #[allow(clippy::unused_self, reason = "the same interface as on Unix")]
        pub(in super::super) fn kill_rest(&self) {}
    }

    pub(in super::super) fn exit_code(status: ExitStatus) -> i32 {
        status.code().unwrap_or_default()
    }

    pub(in super::super) fn lead_a_group(_command: &mut Command) {}
}
