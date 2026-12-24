//! The mounts of one sandbox, in order, and what Landlock must let it read and run.

use super::{COMMANDS, Entry, HostFiles, SOCAT};
use crate::Error;

/// Folders and links of libraries and the loader. Each one that the machine has is bound, or made the same link.
const LIBRARIES: [&str; 7] = [
    "/lib",
    "/lib32",
    "/lib64",
    "/libx32",
    "/usr/lib",
    "/usr/lib32",
    "/usr/lib64",
];
const CERTIFICATES: [&str; 2] = ["/etc/ssl/certs", "/usr/share/ca-certificates"];
const LOADER_CACHE: &str = "/etc/ld.so.cache";
const LOCAL_TIME: &str = "/etc/localtime";
const TIME_ZONES: &str = "/usr/share/zoneinfo";

pub(super) struct Mounts<'a> {
    files: &'a dyn HostFiles,
    pub(super) arguments: Vec<String>,
    /// Every path that bubblewrap gets.
    pub(super) paths: Vec<String>,
    pub(super) readable: Vec<String>,
    /// The allowed commands, where the sandbox has them.
    pub(super) executables: Vec<String>,
    /// The same commands, where the machine has them.
    pub(super) programs: Vec<String>,
}

impl<'a> Mounts<'a> {
    pub(super) const fn new(files: &'a dyn HostFiles) -> Self {
        Self {
            files,
            arguments: Vec::new(),
            paths: Vec::new(),
            readable: Vec::new(),
            executables: Vec::new(),
            programs: Vec::new(),
        }
    }

    fn add(&mut self, flag: &str, from: &str, to: &str) {
        self.arguments.extend([flag, from, to].map(str::to_owned));
        self.paths.push(to.to_owned());
    }

    pub(super) fn read_only(&mut self, from: &str, to: &str) {
        self.add("--ro-bind", from, to);
        self.paths.push(from.to_owned());
    }

    pub(super) fn writable(&mut self, path: &str) {
        self.add("--bind", path, path);
    }

    /// Puts a link at `path` that says `target`, which can be a relative one.
    pub(super) fn link(&mut self, target: &str, path: &str) {
        self.add("--symlink", target, path);
    }

    /// A folder of the system that the runner may read, if the machine has it.
    fn folder(&mut self, path: &str) {
        if self.files.entry(path) == Entry::Directory {
            self.read_only(path, path);
            self.readable.push(path.to_owned());
        }
    }

    /// The libraries and the loader, its cache, the time zone and the certificates.
    pub(super) fn system(&mut self) {
        for path in LIBRARIES {
            match self.files.entry(path) {
                Entry::Link(target) => self.link(&target, path),
                Entry::Missing | Entry::Directory | Entry::File => self.folder(path),
            }
        }
        // Java names the time zone by where this link leads.
        if let Entry::Link(target) = self.files.entry(LOCAL_TIME) {
            self.link(&target, LOCAL_TIME);
            self.folder(TIME_ZONES);
        }
        for path in [LOADER_CACHE, LOCAL_TIME] {
            if self.files.entry(path) == Entry::File {
                self.read_only(path, path);
            }
        }
        for path in CERTIFICATES {
            self.folder(path);
        }
    }

    /// `/usr/bin` and `/bin` with each allowed command that the machine has, as the file it is, and `socat` when asked.
    pub(super) fn commands(&mut self, socat: Option<&str>) -> Result<(), Error> {
        self.arguments
            .extend(["--tmpfs", "/usr/bin", "--tmpfs", "/bin"].map(str::to_owned));
        for command in COMMANDS {
            match self.find(command) {
                Some(program) => self.command(program, command),
                None if ["/bin/sh", "/bin/bash"].contains(&command) => return Err(without(command)),
                None => {}
            }
        }
        if let Some(socat) = socat {
            let program = self.files.real_file(socat).ok_or_else(|| without("socat"))?;
            self.command(program, SOCAT);
        }
        Ok(())
    }

    fn command(&mut self, program: String, command: &str) {
        self.read_only(&program, command);
        self.executables.push(command.to_owned());
        self.programs.push(program);
    }

    /// The command where it is, else in the other of `/bin` and `/usr/bin`: a distribution that keeps them apart has some
    /// of them there.
    fn find(&self, command: &str) -> Option<String> {
        let other = match command.strip_prefix("/usr") {
            Some(other) => other.to_owned(),
            None => format!("/usr{command}"),
        };
        self.files.real_file(command).or_else(|| self.files.real_file(&other))
    }
}

fn without(command: &str) -> Error {
    Error::refused(format!("a sandbox for the runner without {command}"))
}
