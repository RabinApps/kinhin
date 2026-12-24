//! The process table of macOS, which only `ps` can read without unsafe code.

use std::io;
use std::process::Command;

use rustix::process::{Pid, getsid};

use super::Process;
use crate::host_mode::processes::Identity;

const PS: &str = "/bin/ps";

/// Every process there is.
pub(super) fn read() -> io::Result<Vec<Process>> {
    // The names of days and the time zone would change with the user's settings.
    let table = ask(PS, &["-A", "-o", "pid=,ppid=,stat=,lstart="]);
    table.map(|table| table.lines().filter_map(parse).collect())
}

fn ask(program: &str, arguments: &[&str]) -> io::Result<String> {
    let mut command = Command::new(program);
    command.args(arguments).env("LC_ALL", "C").env("TZ", "UTC0");
    command.output().and_then(|output| {
        // An empty table would say that every process is gone.
        let text = Some(output).filter(|output| output.status.success() && !output.stdout.is_empty());
        text.map(|output| String::from_utf8_lossy(&output.stdout).into_owned())
            .ok_or(io::Error::other("ps does not list the processes"))
    })
}

/// Reads `PID PARENT STATE Thu Dec 24 12:00:00 2026`.
fn parse(line: &str) -> Option<Process> {
    let mut words = line.split_whitespace();
    let mut number = || words.next()?.parse::<u32>().ok();
    let (pid, parent) = (number()?, number()?);
    let state = words.next()?;
    let started = words.collect::<Vec<_>>().join(" ");
    Some(Process {
        identity: Identity { pid, started },
        parent,
        session: session(pid),
        is_zombie: state.starts_with('Z'),
    })
}

/// The session of the process `pid`; 0, which is nobody's, when it has just ended.
fn session(pid: u32) -> u32 {
    let pid = i32::try_from(pid).ok().and_then(Pid::from_raw);
    let session = pid.and_then(|pid| getsid(Some(pid)).ok());
    session.map_or(0, |session| session.as_raw_nonzero().get().cast_unsigned())
}

/// The command line of the process `pid`.
pub(super) fn command(pid: u32) -> Option<String> {
    ask(PS, &["-p", &pid.to_string(), "-o", "command="]).ok()
}

/// Only Linux can do that.
pub(super) const fn adopt_orphans() {}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_line_is_one_process() {
        let started = "Thu Dec 24 12:00:00 2026";
        let process = parse(&format!("  4000000 7 Zs+  {started}  ")).unwrap();
        assert_eq!(
            (process.identity.pid, process.parent, process.session),
            (4_000_000, 7, 0)
        );
        assert_eq!(process.identity.started, started);
        assert!(process.is_zombie);
        for line in ["", "x 7 S", "42", "42 7"] {
            assert_eq!(parse(line), None, "{line}");
        }
    }

    #[test]
    fn a_table_that_cannot_be_read_is_not_an_empty_one() {
        for program in ["/usr/bin/true", "/usr/bin/false", "/no/such/ps"] {
            assert!(ask(program, &[]).is_err(), "{program}");
        }
    }

    /// Otherwise the same process would seem to be another one after the clocks change.
    #[test]
    fn start_times_do_not_depend_on_the_time_zone() {
        let started = |zone: &str| {
            let mut command = Command::new(PS);
            let pid = std::process::id().to_string();
            command.args(["-p", &pid, "-o", "lstart="]).env("LC_ALL", "C");
            String::from_utf8(command.env("TZ", zone).output().unwrap().stdout).unwrap()
        };
        let own = read()
            .unwrap()
            .into_iter()
            .find(|process| process.identity.pid == std::process::id());
        assert_eq!(
            own.unwrap().identity.started,
            started("UTC0").split_whitespace().collect::<Vec<_>>().join(" ")
        );
        assert_ne!(started("UTC0"), started("UTC-5"), "ps ignores TZ");
    }
}
