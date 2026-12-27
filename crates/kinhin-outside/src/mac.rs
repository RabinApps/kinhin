//! What a Mac does its own way: the sandbox, the disks and the list of processes. It all works through programs of macOS,
//! so all but that list compiles on every Unix, where the tests give it others.

pub mod cage;
#[cfg(not(target_os = "linux"))]
pub(crate) mod empty;
#[cfg(not(target_os = "linux"))]
pub mod processes;
pub mod volume;

use std::path::Path;

use crate::prerequisite::MacRunner;
use crate::program::{RUNNER, mac_java_home};

/// What of the Bitbucket runner is in the folder `program`, where kinhin installs it. Blocks.
#[must_use]
pub fn installed(program: &Path) -> MacRunner {
    let java = mac_java_home(&program.to_string_lossy());
    match (
        program.join(RUNNER).exists(),
        Path::new(&java).join("bin/java").exists(),
    ) {
        (true, true) => MacRunner::Ready,
        (true, false) => MacRunner::WithoutJdk,
        (false, _) => MacRunner::Missing,
    }
}
