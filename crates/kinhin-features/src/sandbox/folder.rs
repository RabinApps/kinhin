//! The folder of one sandboxed run. `SandboxTaskDirectory.swift`.

use sha2::{Digest, Sha256};

/// The private folder of a run. It writes in `work`, `home`, `tmp` and, for Xcode, `dd`. The rest it cannot change: the
/// settings, the scripts, the secrets, the programs that stand in for others and git's empty template.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RunFolder {
    root: String,
    sockets: String,
}

impl RunFolder {
    /// The folder at `root`, with its sockets in a folder in `sockets`.
    ///
    /// The path of a socket holds about 100 characters, and a home folder can use most of them. The name follows from
    /// `root`, so that whoever cleans up after a dead process finds it too.
    #[must_use]
    pub fn new(root: &str, sockets: &str) -> Self {
        let digest = Sha256::digest(root.as_bytes());
        let start = digest.iter().take(8);
        let name = start.fold(String::new(), |text, byte| format!("{text}{byte:02x}"));
        Self {
            root: root.to_owned(),
            sockets: format!("{sockets}/kinhin-{name}"),
        }
    }

    fn at(&self, name: &str) -> String {
        format!("{}/{name}", self.root)
    }

    /// The folder itself.
    #[must_use]
    pub fn root(&self) -> &str {
        &self.root
    }

    /// Where the command starts.
    #[must_use]
    pub fn work(&self) -> String {
        self.at("work")
    }

    /// Its `HOME`.
    #[must_use]
    pub fn home(&self) -> String {
        self.at("home")
    }

    /// Its `TMPDIR`.
    #[must_use]
    pub fn temporary(&self) -> String {
        self.at("tmp")
    }

    /// Where Xcode builds.
    #[must_use]
    pub fn derived_data(&self) -> String {
        self.at("dd")
    }

    /// Programs that stand in for others.
    #[must_use]
    pub fn shims(&self) -> String {
        self.at("bin")
    }

    /// Empty. `git clone` and `git init` copy the hooks of their template, which `srt` does not allow.
    #[must_use]
    pub fn git_template(&self) -> String {
        self.at("git-template")
    }

    /// One file for each secret.
    #[must_use]
    pub fn secrets(&self) -> String {
        self.at("secrets")
    }

    /// The settings of `srt`.
    #[must_use]
    pub fn settings(&self) -> String {
        self.at("srt.json")
    }

    /// What runs in the sandbox.
    #[must_use]
    pub fn script(&self) -> String {
        self.at("run.sh")
    }

    /// What finds out in the sandbox whether it holds.
    #[must_use]
    pub fn check(&self) -> String {
        self.at("check.sh")
    }

    /// What runs the script on a Mac, and ends its processes.
    #[must_use]
    pub fn supervisor(&self) -> String {
        self.at("supervise.sh")
    }

    /// Starts `srt` on a Mac.
    #[must_use]
    pub fn launcher(&self) -> String {
        self.at("launch.mjs")
    }

    /// A file that only this run can read, of all that run in a sandbox. On a Mac that tells which processes are of the run.
    #[must_use]
    pub fn inside_marker(&self) -> String {
        self.at("marker")
    }

    /// A file beside the folder that no run can read.
    #[must_use]
    pub fn outside_marker(&self) -> String {
        let (parent, _) = self.root.rsplit_once(['/', '\\']).unwrap_or_default();
        format!("{parent}/.outside-marker")
    }

    /// Where `srt` keeps the sockets of its proxy, on Linux.
    #[must_use]
    pub fn sockets(&self) -> &str {
        &self.sockets
    }

    /// What a run reads and cannot change. Bubblewrap mounts a readable folder over the writable ones in it, so the whole
    /// folder cannot be named there.
    pub(super) fn read_only(&self) -> [String; 6] {
        [
            self.script(),
            self.check(),
            self.secrets(),
            self.shims(),
            self.git_template(),
            self.sockets.clone(),
        ]
    }
}
