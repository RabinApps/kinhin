//! What Atlassian's scripts ask of `tart` and `sshpass`, and nothing else. Read strictly: an unknown command, option or
//! value is refused, so a new version of the runner fails instead of doing something nobody looked at.
//!
//! The image, the size and the waiting times it names are checked for their form and then dropped: kinhin's own count.

use std::collections::BTreeSet;
use std::net::Ipv4Addr;

use crate::Error;
use crate::frame::Call;
use crate::text::shown;

/// The folders of a step that a guest may have, in order.
pub const SHARE_NAMES: [&str; 5] = ["artifact", "build", "cache", "ssh", "tmp"];

/// The most a request may hold, arguments and all.
pub const MAXIMUM_BYTES: usize = 256 * 1024;

/// A folder that the runner wants to share with a guest.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Share {
    /// One of [`SHARE_NAMES`].
    pub name: String,
    /// As the runner wrote it. Whether it is the folder it should be is decided where the folders are.
    pub path: String,
}

/// One call of the runner.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Request {
    /// Begins a step: the script deletes what it lists.
    List,
    /// Fetch the image.
    Pull,
    /// Make a VM.
    Clone(String),
    /// Give it a size.
    Set(String),
    /// Start it.
    Run {
        /// The VM.
        name: String,
        /// Its folders.
        shares: Vec<Share>,
    },
    /// Say where it is.
    Ip(String),
    /// Stop it.
    Stop(String),
    /// Delete them.
    Delete(Vec<String>),
    /// Run a command in it.
    Ssh {
        /// Where the runner believes it is.
        address: Ipv4Addr,
        /// The command, for a shell in the guest.
        command: String,
    },
}

impl Request {
    /// Reads what a shim passed on.
    ///
    /// # Errors
    /// [`Error::Refused`] for everything that Atlassian's scripts do not ask.
    pub fn parse(call: &Call) -> Result<Self, Error> {
        let Call { tool, arguments } = call;
        let length: usize = arguments.iter().map(String::len).sum();
        if length > MAXIMUM_BYTES || arguments.iter().any(|argument| argument.contains('\0')) {
            return Err(Error::refused("a request this long or with a NUL"));
        }
        let arguments: Vec<_> = arguments.iter().map(String::as_str).collect();
        match tool.as_str() {
            "tart" => tart(&arguments),
            "sshpass" => sshpass(&arguments),
            _ => Err(Error::refused(format!("the tool '{}'", shown(tool, 40)))),
        }
    }
}

fn tart(arguments: &[&str]) -> Result<Request, Error> {
    match arguments {
        ["list", "--source", "local", "-q"] => Ok(Request::List),
        ["pull", image] => check_image(image).map(|()| Request::Pull),
        ["clone", image, name] => check_image(image).and_then(|()| vm(name)).map(Request::Clone),
        ["set", name, "--cpu", cpus, "--memory", memory] if is_number(cpus) && is_number(memory) => {
            vm(name).map(Request::Set)
        }
        ["run", name, "--no-audio", "--no-graphics", shares @ ..] => run(name, shares),
        ["ip", name, "--wait", seconds] if is_number(seconds) => vm(name).map(Request::Ip),
        ["stop", name] => vm(name).map(Request::Stop),
        ["delete", first, rest @ ..] => {
            let names = [first].into_iter().chain(rest);
            names
                .map(|name| vm(name))
                .collect::<Result<_, _>>()
                .map(Request::Delete)
        }
        _ => Err(Error::refused(format!("tart {}", shown(&arguments.join(" "), 200)))),
    }
}

fn run(name: &str, shares: &[&str]) -> Result<Request, Error> {
    let shares = shares.iter().map(|argument| share(argument));
    let shares = shares.collect::<Result<Vec<_>, _>>()?;
    let names: BTreeSet<_> = shares.iter().map(|share| share.name.as_str()).collect();
    if names.len() < shares.len() {
        return Err(Error::refused("tart run with one folder twice"));
    }
    vm(name).map(|name| Request::Run { name, shares })
}

fn sshpass(arguments: &[&str]) -> Result<Request, Error> {
    let ["-p", "admin", "ssh", target, command] = arguments else {
        return Err(Error::refused("this use of sshpass"));
    };
    // The standard library reads neither leading zeros nor short forms, so this is what a person would read.
    let address = target.strip_prefix("admin@").and_then(|address| address.parse().ok());
    let address = address.ok_or_else(|| Error::refused("ssh to this address"))?;
    Ok(Request::Ssh {
        address,
        command: (*command).to_owned(),
    })
}

/// `--dir=<path or name in the guest>:<path on this machine>`. A third part would be Tart's own options.
fn share(argument: &str) -> Result<Share, Error> {
    let refused = || Error::refused(format!("the shared folder '{}'", shown(argument, 200)));
    let folder = argument.strip_prefix("--dir=").ok_or_else(refused)?;
    let (guest, path) = folder.split_once(':').ok_or_else(refused)?;
    let name = guest.trim_end_matches('/').rsplit('/').next().unwrap_or_default();
    if path.contains(':') || !SHARE_NAMES.contains(&name) {
        return Err(refused());
    }
    Ok(Share {
        name: name.to_owned(),
        path: path.to_owned(),
    })
}

/// Only ever compared and printed back: the guest has the instance's own name.
fn vm(name: &str) -> Result<String, Error> {
    let is_first = |byte: u8| byte.is_ascii_alphanumeric() || byte == b'{';
    if is_word(name, is_first, b"._{}-") {
        Ok(name.to_owned())
    } else {
        Err(Error::refused(format!("the VM name '{}'", shown(name, 80))))
    }
}

fn check_image(name: &str) -> Result<(), Error> {
    if is_word(name, |byte| byte.is_ascii_alphanumeric(), b"._:/@-") {
        Ok(())
    } else {
        Err(Error::refused(format!("the image name '{}'", shown(name, 80))))
    }
}

/// Up to 255 letters, digits and `more`, of which the first is `is_first`. So it is never an option.
fn is_word(text: &str, is_first: impl Fn(u8) -> bool, more: &[u8]) -> bool {
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || more.contains(&byte);
    text.len() <= 255 && text.bytes().next().is_some_and(is_first) && text.bytes().all(is_plain)
}

fn is_number(text: &str) -> bool {
    (1..=9).contains(&text.len()) && text.bytes().all(|byte| byte.is_ascii_digit())
}
