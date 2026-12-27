//! The files of one outside runner. The sandboxed runner may write [`work`](Layout::work) and
//! [`temporary`](Layout::temporary) only, and may not read the spec, the state or the logs. Everything that a guest or the
//! runner can write is on the instance's own disk, mounted at [`volume`](Layout::volume).
//!
//! The names are those of the Swift engine. The paths are text, because they go into arguments, rules and scripts.

use kinhin_domain::InstanceId;
use sha2::{Digest, Sha256};

use crate::Error;
use crate::text::is_plain_path;

/// Where the files of an instance are.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Layout {
    instance: InstanceId,
    root: String,
    link: String,
}

macro_rules! places {
    ($base:ident: $($(#[$text:meta])* $name:ident = $path:literal;)*) => {$(
        $(#[$text])*
        #[must_use]
        pub fn $name(&self) -> String {
            format!("{}/{}", self.$base, $path)
        }
    )*};
}

impl Layout {
    /// The files of `instance` in the folder `root`, a path without a link in it, with the link to it in
    /// `link_directory`. The link has no space in it, as Atlassian's runner splits its own command lines at spaces, and is
    /// short enough for the address of a socket.
    ///
    /// # Errors
    /// [`Error::Unavailable`] for a path that cannot be given to the tools.
    pub fn new(instance: InstanceId, root: &str, link_directory: &str) -> Result<Self, Error> {
        // A comma ends an option of `fuse2fs`, a colon a folder of Tart's, which the runner believes it talks to.
        if !is_plain_path(root) || root.contains([':', ',']) {
            let reason = "its folder's path has a character that cannot be shared";
            return Err(Error::unavailable(instance.as_str(), reason));
        }
        let digest = Sha256::digest(root.as_bytes());
        let digest = digest
            .iter()
            .take(8)
            .fold(0, |number, byte| number << 8 | u64::from(*byte));
        Ok(Self {
            instance,
            root: root.to_owned(),
            link: format!("{link_directory}/kinhin-or-{digest:016x}"),
        })
    }

    /// The instance.
    #[must_use]
    pub const fn instance(&self) -> &InstanceId {
        &self.instance
    }

    /// The folder of the instance. It exists exactly as long as the instance.
    #[must_use]
    pub fn root(&self) -> &str {
        &self.root
    }

    /// The link to it.
    #[must_use]
    pub fn link(&self) -> &str {
        &self.link
    }

    places! { root:
        /// What the helper was started with. No secret.
        spec = "spec.json";
        /// Which process is the helper, and since when its runner is up.
        state = "state.json";
        /// There once the instance was asked to stop. A helper that finds it ends before it does anything.
        stopped = "stopped";
        /// Held by the helper.
        lock = "lock";
        /// The helper's own log.
        helper_log = "helper.log";
        /// The configuration of the runner's log.
        logback = "logback.xml";
        /// Where the instance's disk is mounted.
        volume = "disk";
        /// That disk.
        image = "disk.sparseimage";
        /// The runner's folder of work.
        work = "disk/work";
        /// The runner's folder for temporary files.
        temporary = "disk/tmp";
        /// The copy of the runner's `tmp` that a guest gets.
        guest_temporary = "disk/guest-tmp";
        /// The runner's home: empty, and not writable by it.
        home = "home";
        /// The `tart` and `sshpass` that the runner finds.
        shims = "shims";
        /// What leads out of the runner's sandbox.
        control = "control";
        /// The FIFO that Java reads its secret from; gone once it has.
        secret_arguments = "control/arguments";
        /// The files for the sandbox's `/etc`, on Linux.
        sandbox_etc = "etc";
        /// The first process of the runner's sandbox, on Linux.
        sandbox_process = "sandbox.json";
        /// The profile of the runner's sandbox, on a Mac.
        profile = "runner.sb";
        /// On a Mac only the processes of this runner may read the first of these two and not the second.
        inside_marker = "inside-marker";
        /// See [`inside_marker`](Layout::inside_marker).
        outside_marker = "outside-marker";
        /// The FIFO that a systemd unit reads its input from. Not in `control`, which the sandbox can reach.
        start_input = "start-input";
    }

    places! { link:
        /// [`Layout::work`] through the link.
        linked_work = "disk/work";
        /// [`Layout::temporary`] through the link.
        linked_temporary = "disk/tmp";
        /// The broker's socket, through the link: the address of a socket is short.
        broker_socket = "control/broker";
        /// The socket of the network relay.
        relay_socket = "control/relay";
    }

    /// The runner's own log, outside its sandbox.
    #[must_use]
    pub fn runner_log(&self, runner: &str) -> String {
        format!("{}/{runner}/runner.log", self.root)
    }
}
