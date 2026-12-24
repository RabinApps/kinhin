//! What Atlassian's runner may do besides what bubblewrap shows it. Bubblewrap mounts only what the runner needs, but it
//! can still run and read all of that. So Landlock lets it run only the allowed commands, the JDK, the shims and the
//! loader they need, write only below two folders, and read only what is named here.
//!
//! Not `/proc`: a guest could leave a link in a shared folder to `/proc/self/mem` or `/proc/self/environ` and have the
//! runner upload its own memory, secret and all.
//!
//! Only Linux has Landlock. These are the rules as the arguments of a program that applies them to itself.

use crate::Error;
use crate::text::{is_plain_path, shown};

/// The first argument of kinhin's command when it is to confine itself and become the runner's shell.
pub const CONFINE_ARGUMENT: &str = "__outside-runner-exec";

/// The rules. Each also lets the runner read what it names.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Confinement {
    /// What it may run.
    pub execute: Vec<String>,
    /// What it may write.
    pub write: Vec<String>,
    /// What it may read.
    pub read: Vec<String>,
    /// The TCP ports it may listen on and connect to.
    pub ports: Vec<u16>,
}

impl Confinement {
    /// Each rule after its own flag, so that none can be taken for the command.
    #[must_use]
    pub fn arguments(&self) -> Vec<String> {
        let paths = [
            ("--exec", &self.execute),
            ("--write", &self.write),
            ("--read", &self.read),
        ];
        let paths = paths.into_iter();
        let paths = paths.flat_map(|(flag, paths)| paths.iter().map(move |path| (flag, path.clone())));
        let ports = self.ports.iter().map(|port| ("--tcp", port.to_string()));
        paths
            .chain(ports)
            .flat_map(|(flag, value)| [flag.to_owned(), value])
            .collect()
    }

    /// The rules, and the command after `--`: an absolute path and its arguments.
    ///
    /// # Errors
    /// [`Error::Refused`] for anything else. Nothing may run then.
    pub fn parse(arguments: &[String]) -> Result<(Self, Vec<String>), Error> {
        let mut rules = Self::default();
        let mut rest = arguments;
        while let [flag, more @ ..] = rest {
            if flag == "--" {
                return command(more).map(|command| (rules, command));
            }
            let [value, more @ ..] = more else {
                return Err(refused(&format!("{} without a value", shown(flag, 80))));
            };
            match flag.as_str() {
                "--exec" => rules.execute.push(path(value)?),
                "--write" => rules.write.push(path(value)?),
                "--read" => rules.read.push(path(value)?),
                "--tcp" => rules.ports.push(port(value)?),
                _ => return Err(refused(&format!("the option {}", shown(flag, 80)))),
            }
            rest = more;
        }
        Err(no_command())
    }
}

fn command(arguments: &[String]) -> Result<Vec<String>, Error> {
    if !arguments.first().is_some_and(|program| program.starts_with('/')) {
        return Err(no_command());
    }
    if arguments.iter().any(|argument| argument.contains('\0')) {
        return Err(refused("a NUL in the command"));
    }
    Ok(arguments.to_vec())
}

fn path(value: &str) -> Result<String, Error> {
    if is_plain_path(value) {
        Ok(value.to_owned())
    } else {
        Err(refused("a path that is not absolute or has a control character"))
    }
}

fn port(value: &str) -> Result<u16, Error> {
    let port = value.parse().ok().filter(|port| *port > 0);
    port.ok_or_else(|| refused(&format!("the port {}", shown(value, 80))))
}

fn no_command() -> Error {
    refused("a command that is not an absolute path after --")
}

fn refused(what: &str) -> Error {
    Error::refused(format!("{what} for {CONFINE_ARGUMENT}"))
}
