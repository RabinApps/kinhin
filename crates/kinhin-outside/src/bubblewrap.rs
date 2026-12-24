//! The sandbox that Atlassian's runner and its shims run in on a Linux host: bubblewrap, then Landlock.
//!
//! Bubblewrap gives the runner namespaces of its own and a root that is an empty tmpfs, with nothing but what Java and
//! Atlassian's scripts need bound in, read-only: the libraries and the loader, a few files of `/etc` that are written for
//! it, the runner package, the shims, an empty home and the `kinhin` it starts through. `/usr/bin` and `/bin` hold the
//! allowed commands only, each a file of its own. It may write `work` and `tmp` alone. Its network is a namespace with
//! loopback only, where `socat` turns the relay's port into the Unix socket of the relay, which decides where a
//! connection may go.
//!
//! The helper hands `work`, the runner's folder and the five shares to the step, so none of them may turn into a link
//! after it has looked: each is bound onto itself, and a mount point cannot be renamed, removed or replaced. A hard link
//! cannot cross a mount.

mod mounts;

use std::collections::BTreeSet;

use mounts::Mounts;

use crate::Error;
use crate::confinement::{CONFINE_ARGUMENT, Confinement};
use crate::layout::Layout;
use crate::program::{USER, environment};
use crate::request::SHARE_NAMES;
use crate::text::{is_plain_path, shell_word};

/// What Atlassian's scripts call, and the shells. No interpreter that could make system calls. `ps` too: the runner asks
/// it, with flags only macOS knows, and logs that it failed.
pub const COMMANDS: [&str; 19] = [
    "/bin/bash",
    "/bin/cat",
    "/bin/chmod",
    "/bin/echo",
    "/bin/ls",
    "/bin/mkdir",
    "/bin/ps",
    "/bin/rm",
    "/bin/sh",
    "/bin/sleep",
    "/usr/bin/env",
    "/usr/bin/false",
    "/usr/bin/grep",
    "/usr/bin/id",
    "/usr/bin/nohup",
    "/usr/bin/touch",
    "/usr/bin/true",
    "/usr/bin/uname",
    "/usr/bin/xargs",
];
/// Where `socat` is in the sandbox.
pub const SOCAT: &str = "/usr/bin/socat";
/// What the sandbox calls itself.
pub const HOSTNAME: &str = "kinhin-runner";

/// Everything of its own, no way to a terminal, no privilege, no variable of ours, and an end with the helper.
const NAMESPACES: [&str; 13] = [
    "--unshare-user",
    "--unshare-pid",
    "--unshare-net",
    "--unshare-ipc",
    "--unshare-uts",
    "--unshare-cgroup-try",
    "--die-with-parent",
    "--new-session",
    "--cap-drop",
    "ALL",
    "--clearenv",
    "--hostname",
    HOSTNAME,
];

/// What a path of this machine is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Entry {
    /// Nothing.
    Missing,
    /// A folder.
    Directory,
    /// A file.
    File,
    /// A link, and what it says.
    Link(String),
}

/// The files of this machine, as the sandbox needs to know them.
pub trait HostFiles: Send + Sync {
    /// What `path` itself is.
    fn entry(&self, path: &str) -> Entry;
    /// The file that `path` ends at, every link followed; `None` when there is none.
    fn real_file(&self, path: &str) -> Option<String>;
    /// The loader that a program names.
    fn interpreter(&self, path: &str) -> Option<String>;
}

/// Programs of this machine, with every link followed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Tools {
    /// Makes the sandbox.
    pub bubblewrap: String,
    /// Leads the port of the relay to its socket.
    pub socat: String,
    /// The `kinhin` that confines itself in the sandbox and becomes the shell.
    pub cli: String,
}

/// The sandbox of one runner.
pub struct Sandbox<'a> {
    /// The files of the instance.
    pub layout: &'a Layout,
    /// The runner package with its JDK, with every link followed.
    pub program: &'a str,
    /// The folder of the runner below `work`.
    pub runner_folder: &'a str,
    /// The programs.
    pub tools: &'a Tools,
    /// The machine.
    pub files: &'a dyn HostFiles,
}

impl Sandbox<'_> {
    /// The arguments of bubblewrap for the runner: `socat` for `relay_port` in the background, then Java with `java`.
    ///
    /// # Errors
    /// [`Error::Refused`] when the machine lacks a program, or a path cannot be given to bubblewrap.
    pub fn runner_arguments(&self, java: Vec<String>, relay_port: u16) -> Result<Vec<String>, Error> {
        // Through the link: socat would take a comma or a colon in the path for one of its own.
        let relay = shell_word(&format!("UNIX-CONNECT:{}", self.layout.relay_socket()));
        let program = shell_word(&format!("{}/bin/java", self.java_home()));
        let script =
            format!("{SOCAT} TCP-LISTEN:{relay_port},bind=127.0.0.1,fork,reuseaddr {relay} & exec {program} \"$@\"");
        let command = ["/bin/sh".to_owned(), "-c".to_owned(), script, "sh".to_owned()];
        self.arguments(command.into_iter().chain(java), Some(relay_port))
    }

    /// The arguments of bubblewrap for a bash `script` in the same sandbox, without the relay.
    ///
    /// # Errors
    /// As [`Sandbox::runner_arguments`].
    pub fn script_arguments(&self, script: &str, arguments: Vec<String>) -> Result<Vec<String>, Error> {
        let command = ["/bin/bash", "-c", script, "bash"].map(str::to_owned);
        self.arguments(command.into_iter().chain(arguments), None)
    }

    fn java_home(&self) -> String {
        format!("{}/jdk", self.program)
    }

    /// The folders it may write, in the order they are mounted: `work` first, then each folder below it onto itself.
    fn writable(&self) -> Vec<String> {
        let runner = format!("{}/{}", self.layout.work(), self.runner_folder);
        let shares = SHARE_NAMES.map(|name| format!("{runner}/{name}"));
        let folders = [self.layout.work(), runner].into_iter().chain(shares);
        folders.chain([self.layout.temporary()]).collect()
    }

    fn arguments(&self, command: impl Iterator<Item = String>, port: Option<u16>) -> Result<Vec<String>, Error> {
        let (layout, cli) = (self.layout, &self.tools.cli);
        let mut mounts = Mounts::new(self.files);
        mounts.system();
        mounts.commands(port.map(|_| self.tools.socat.as_str()))?;
        for (name, _) in etc_files(0, 0, "") {
            mounts.read_only(&format!("{}/{name}", layout.sandbox_etc()), &format!("/etc/{name}"));
        }
        let own = [
            self.program.to_owned(),
            layout.shims(),
            layout.home(),
            layout.logback(),
            cli.clone(),
            // A socket and a FIFO open on a read-only mount too.
            layout.control(),
        ];
        for path in &own {
            mounts.read_only(path, path);
        }
        for path in &self.writable() {
            mounts.writable(path);
        }
        mounts.link(layout.root(), layout.link());

        let java = self.java_home();
        let started = mounts.programs.iter().cloned().chain([format!("{java}/bin/java")]);
        let loaders: BTreeSet<_> = started.filter_map(|path| self.files.interpreter(&path)).collect();
        let mut execute = mounts.executables.clone();
        execute.extend(loaders);
        execute.extend([java, layout.shims()]);
        let mut read = mounts.readable.clone();
        read.extend(["/etc", "/usr/bin", "/bin", "/dev"].map(str::to_owned));
        read.extend(own);
        let rules = Confinement {
            execute,
            write: vec![layout.work(), layout.temporary(), "/dev/null".to_owned()],
            read,
            ports: port.into_iter().collect(),
        };
        let named = rules.execute.iter().chain(&rules.write).chain(&rules.read);
        if !mounts.paths.iter().chain(named).all(|path| is_plain_path(path)) {
            return Err(Error::refused("a folder whose path cannot be given to bubblewrap"));
        }

        let mut all: Vec<_> = NAMESPACES.map(str::to_owned).to_vec();
        let variables = environment(layout).into_iter();
        all.extend(variables.flat_map(|(name, value)| ["--setenv".to_owned(), name.to_owned(), value]));
        all.extend(["--tmpfs", "/", "--proc", "/proc", "--dev", "/dev"].map(str::to_owned));
        all.extend(mounts.arguments);
        // Once everything is in it.
        all.extend(
            ["/usr/bin", "/bin", "/"]
                .into_iter()
                .flat_map(|path| ["--remount-ro", path])
                .map(str::to_owned),
        );
        all.extend(["--chdir".to_owned(), layout.home(), "--".to_owned(), cli.clone()]);
        all.push(CONFINE_ARGUMENT.to_owned());
        all.extend(rules.arguments());
        all.push("--".to_owned());
        all.extend(command);
        Ok(all)
    }
}

/// The files that the sandbox gets in `/etc` instead of those of the machine: this user alone, and loopback named.
#[must_use]
pub fn etc_files(user: u32, group: u32, home: &str) -> [(&'static str, String); 4] {
    [
        ("group", format!("{USER}:x:{group}:\n")),
        (
            "hosts",
            format!("127.0.0.1\tlocalhost {HOSTNAME}\n::1\tlocalhost ip6-localhost ip6-loopback\n"),
        ),
        (
            "nsswitch.conf",
            "passwd: files\ngroup: files\nhosts: files\n".to_owned(),
        ),
        ("passwd", format!("{USER}:x:{user}:{group}::{home}:/bin/sh\n")),
    ]
}
