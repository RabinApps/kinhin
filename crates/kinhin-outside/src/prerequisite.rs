//! What a machine needs before it can hold a runner outside its containers. `missingDockerPrerequisite`.

use std::path::PathBuf;

/// Finds a program by its name.
pub type Find = dyn Fn(&str) -> Option<PathBuf> + Send + Sync;

/// The programs besides `docker`, each with its package on Debian and Ubuntu and what it is for.
const PROGRAMS: [(&str, &str, &str); 5] = [
    ("bwrap", "bubblewrap", "the Bitbucket runner's sandbox"),
    ("socat", "socat", "the Bitbucket runner's way out of its sandbox"),
    // Every Debian has it, but not every image of one. Swift does not look for it.
    ("mkfs.ext4", "e2fsprogs", "the steps' disk"),
    ("fuse2fs", "fuse2fs", "the steps' disk"),
    ("fusermount3", "fuse3", "the steps' disk"),
];

/// What a machine has, as the check asks for it.
pub struct Machine<'a> {
    /// Finds its programs.
    pub find: &'a Find,
    /// What `/etc/fuse.conf` says, if it can be read.
    pub fuse_settings: Option<String>,
    /// Whether its kernel has Landlock. Swift reads `/sys/kernel/security/lsm`, which is not there in every container.
    pub has_landlock: bool,
    /// Whether the Bitbucket runner and its JDK are installed.
    pub has_runner: bool,
}

/// What is missing to run the steps of a runner in Docker containers of this `machine`, with the command that helps; `None`
/// when all is there.
///
/// In the order a fresh Ubuntu lacks them: Docker, the runner's sandbox, the disk of the steps, the runner itself.
#[must_use]
pub fn missing(machine: &Machine<'_>) -> Option<String> {
    if (machine.find)("docker").is_none() {
        return Some("the docker CLI is not installed: kinhin setup repair docker".to_owned());
    }
    let mut programs = PROGRAMS.into_iter();
    if let Some((tool, package, purpose)) = programs.find(|(tool, ..)| (machine.find)(tool).is_none()) {
        return Some(format!(
            "{tool}, for {purpose}, is not installed: sudo apt-get install -y {package}"
        ));
    }
    if !machine.fuse_settings.as_deref().is_some_and(allows_other_users) {
        let text = "Docker cannot reach the steps' disk without user_allow_other in /etc/fuse.conf: echo \
                    user_allow_other | sudo tee -a /etc/fuse.conf";
        return Some(text.to_owned());
    }
    if !machine.has_landlock {
        let text = "this kernel does not run Landlock, which keeps the Bitbucket runner from running what it writes: \
                    use a kernel with landlock in /sys/kernel/security/lsm (Ubuntu 22.04 or later has it)";
        return Some(text.to_owned());
    }
    (!machine.has_runner)
        .then(|| "the Bitbucket runner is not installed on this host: kinhin setup repair host-agent".to_owned())
}

/// Whether `/etc/fuse.conf` has a `user_allow_other` line that is not a comment.
fn allows_other_users(settings: &str) -> bool {
    let mut settings = settings.lines().filter_map(|line| line.split('#').next());
    settings.any(|setting| setting.trim() == "user_allow_other")
}
