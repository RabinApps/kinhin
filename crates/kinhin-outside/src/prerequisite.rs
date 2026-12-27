//! What a machine needs before it can hold a runner outside its guests. `OutsideRunning.swift`.

use std::path::PathBuf;

use kinhin_domain::StepEnvironmentKind;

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

/// The Bitbucket runner on a Mac.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MacRunner {
    /// It is installed at this place, with its JDK.
    Ready,
    /// It is not installed.
    Missing,
    /// It is there without its JDK. The repair leaves one alone that is there.
    WithoutJdk,
}

/// What is missing to run the steps of the runner in `program`, which is `runner`, in guests of the kind `steps` on this Mac,
/// with the command that helps; `None` when all is there.
#[must_use]
pub fn missing_on_mac(steps: StepEnvironmentKind, find: &Find, runner: MacRunner, program: &str) -> Option<String> {
    const TART: &str = "is not installed: kinhin setup repair tart";
    let lacks = |tool: &str| find(tool).is_none();
    match steps {
        StepEnvironmentKind::TartVm if lacks("tart") => return Some(format!("tart {TART}")),
        // Without it no strict VM starts.
        StepEnvironmentKind::TartVm if lacks("softnet") => return Some(format!("Softnet {TART}")),
        StepEnvironmentKind::AppleContainer if lacks("container") => {
            let text = "the Apple container CLI is not installed: brew install container && container system start \
                        --enable-kernel-install";
            return Some(text.to_owned());
        }
        StepEnvironmentKind::Docker => {
            let text = "strict Bitbucket steps run in Docker containers only on a Linux host: on a Mac every container \
                        shares one VM";
            return Some(text.to_owned());
        }
        StepEnvironmentKind::TartVm | StepEnvironmentKind::AppleContainer => {}
    }
    match runner {
        MacRunner::Ready => None,
        MacRunner::Missing => {
            Some("the Bitbucket runner is not installed on this Mac: kinhin setup repair host-agent".to_owned())
        }
        MacRunner::WithoutJdk => Some(format!(
            "the Bitbucket runner's JDK is missing: delete {program}, then kinhin setup repair host-agent"
        )),
    }
}

/// Whether `/etc/fuse.conf` has a `user_allow_other` line that is not a comment.
fn allows_other_users(settings: &str) -> bool {
    let mut settings = settings.lines().filter_map(|line| line.split('#').next());
    settings.any(|setting| setting.trim() == "user_allow_other")
}
