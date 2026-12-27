//! The sandbox that Atlassian's runner and its shims run in on a Mac: a Seatbelt profile. `OutsideRunnerSandbox.swift`.
//!
//! The guest writes to folders that the runner reads afterwards, so it can leave a link there to any file of this Mac and
//! have the runner upload it, or one for the runner to write through. Seatbelt decides by the file that a path ends at,
//! whatever links, letter case or `/System/Volumes/Data` led to it, so a short list of readable folders answers all of that
//! at once. Everything that is not named is denied: other files and even their size, the Keychain, Apple events, `launchd`,
//! other processes and this Mac's own services.
//!
//! TCP goes to one port only, that of the relay, which decides where a connection may go. The rule cannot also say "on this
//! Mac", because macOS 26 matches no `localhost` rule. So the runner can reach that port number on any host. The kernel
//! picks it anew for each runner, and the relay holds it on loopback.

use std::collections::BTreeSet;

use crate::Error;
use crate::layout::Layout;
use crate::program::{linked_environment, mac_java_home};
use crate::request::SHARE_NAMES;
use crate::text::is_plain_path;

/// Runs a program in a profile.
pub const LAUNCHER: &str = "/usr/bin/sandbox-exec";

/// What Atlassian's scripts call on a Mac, and the shells. No interpreter that could make system calls, and nothing from a
/// folder that the runner can write to.
const COMMANDS: [&str; 20] = [
    "/bin/bash",
    "/bin/cat",
    "/bin/chmod",
    "/bin/echo",
    "/bin/ls",
    "/bin/mkdir",
    "/bin/rm",
    "/bin/sh",
    "/bin/sleep",
    "/usr/bin/env",
    "/usr/bin/false",
    "/usr/bin/grep",
    "/usr/bin/id",
    "/usr/bin/nohup",
    "/usr/bin/sw_vers",
    "/usr/bin/touch",
    "/usr/bin/true",
    "/usr/bin/uname",
    "/usr/bin/xargs",
    "/usr/sbin/sysctl",
];

const SYSTEM_FOLDERS: [&str; 12] = [
    "/usr/lib",
    "/usr/share",
    "/usr/bin",
    "/usr/sbin",
    "/bin",
    "/sbin",
    "/System/Library",
    "/System/Cryptexes",
    "/System/Volumes/Preboot/Cryptexes",
    "/Library/Apple/System",
    "/private/var/db/timezone",
    "/private/var/select",
];

const SYSTEM_FILES: [&str; 8] = [
    "/dev/null",
    "/dev/random",
    "/dev/urandom",
    "/private/etc/localtime",
    "/private/etc/hosts",
    "/private/etc/resolv.conf",
    "/private/etc/services",
    "/private/etc/protocols",
];

/// The folders above everything, by both of their names.
const TOP: [&str; 7] = ["/", "/var", "/tmp", "/etc", "/private", "/private/var", "/private/etc"];
/// What the runner may load code from, besides the JDK and the shims.
const CODE: [&str; 5] = ["/usr/lib", "/usr/bin", "/usr/sbin", "/bin", "/System"];
/// Resolves names. The relay does not need it, but Java asks for its own name.
const RESOLVER: &str = "/private/var/run/mDNSResponder";

/// The profile of the runner whose folder below `work` is `runner_folder`. `program` is the runner package with its JDK, with
/// every link followed, and `relay_port` the only port that it reaches.
///
/// # Errors
/// [`Error::Refused`] for a path that cannot stand in a profile.
pub fn profile(layout: &Layout, program: &str, runner_folder: &str, relay_port: u16) -> Result<String, Error> {
    let own = [
        layout.work(),
        layout.temporary(),
        layout.home(),
        layout.shims(),
        program.to_owned(),
    ];
    let own_files = [layout.logback(), layout.secret_arguments(), layout.inside_marker()];
    let runner = format!("{}/{runner_folder}", layout.work());
    let shares = SHARE_NAMES.map(|name| format!("{runner}/{name}"));
    let broker = format!("{}/broker", layout.control());
    let java = mac_java_home(program);
    let folders = SYSTEM_FOLDERS.iter().copied().chain(own.iter().map(String::as_str));
    let files = SYSTEM_FILES.iter().copied().chain(own_files.iter().map(String::as_str));
    // `getcwd` and every path lookup in Java ask about the folders above. Without `/dev` it would not find `/dev/random`
    // and make its own, poor, random numbers.
    let named = folders.clone().chain(files.clone()).chain([layout.link()]);
    let above: BTreeSet<_> = named.flat_map(parents).chain(TOP).chain([layout.link()]).collect();

    // What a path of the system adds is plain.
    if !folders.clone().chain([runner.as_str()]).all(is_plain_path) {
        return Err(Error::refused(
            "a folder whose path cannot be written into a sandbox profile",
        ));
    }
    let commands = literals(COMMANDS);
    let java = literals([format!("{java}/bin/java"), format!("{java}/lib/jspawnhelper")]);
    let shims = subpaths([layout.shims()]);
    let above = literals(above);
    let folders = subpaths(folders);
    let files = literals(files);
    let code = subpaths(CODE);
    let own_code = subpaths([program.to_owned(), layout.shims()]);
    let writable = subpaths([layout.work(), layout.temporary()]);
    let fixed = literals([layout.work(), runner]);
    let shares = literals(shares);
    let sockets = literals([RESOLVER.to_owned(), broker]);
    Ok(format!(
        r#"(version 1)
(deny default)
(allow process-fork)
(allow process-exec
  {commands}
  {java}
  {shims})
(allow process-info* (target same-sandbox))
(allow signal (target same-sandbox))
(allow sysctl-read)
(allow file-read-metadata {above})
(allow file-read* (literal "/")
  {folders}
  {files})
(allow file-map-executable
  {code} {own_code})
(allow file-write* {writable} (literal "/dev/null"))
; The helper hands these folders to a step's guest: none of them may turn into a link after it has looked.
(deny file-write* {fixed})
(deny file-write-create (require-all (vnode-type SYMLINK) (require-any {shares})))
(deny file-link)
(deny file-write-setugid)
(allow network-outbound (remote tcp "*:{relay_port}"))
(allow network-outbound {sockets})
"#
    ))
}

/// The arguments of [`LAUNCHER`] that run Java with `java` in the profile of `layout`.
#[must_use]
pub fn launcher_arguments(layout: &Layout, program: &str, java: Vec<String>) -> Vec<String> {
    let program = format!("{}/bin/java", mac_java_home(program));
    let mut arguments = vec!["-f".to_owned(), layout.profile(), program];
    arguments.extend(java);
    arguments
}

/// The variables of the runner, which runs as `user`. Nothing of ours gets in.
#[must_use]
pub fn environment(layout: &Layout, user: &str) -> Vec<(&'static str, String)> {
    linked_environment(layout, user, "en_US.UTF-8", ":/usr/sbin:/sbin").to_vec()
}

/// Every folder that `path` is in, but not `/`.
fn parents(path: &str) -> impl Iterator<Item = &str> {
    let ends = path.char_indices().skip(1).filter(|(_, character)| *character == '/');
    ends.filter_map(move |(end, _)| path.get(..end))
}

fn literals<T: AsRef<str>>(paths: impl IntoIterator<Item = T>) -> String {
    filters("literal", paths)
}

fn subpaths<T: AsRef<str>>(paths: impl IntoIterator<Item = T>) -> String {
    filters("subpath", paths)
}

fn filters<T: AsRef<str>>(kind: &str, paths: impl IntoIterator<Item = T>) -> String {
    let filters = paths.into_iter().map(|path| {
        let path = path.as_ref().replace('\\', r"\\").replace('"', r#"\""#);
        format!(r#"({kind} "{path}")"#)
    });
    filters.collect::<Vec<_>>().join(" ")
}
