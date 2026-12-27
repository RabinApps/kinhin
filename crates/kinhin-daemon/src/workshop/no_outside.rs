//! `outside.rs` on the systems where Docker's containers share one virtual machine: there are no such runners.

use kinhin_config::Docker;
use kinhin_domain::RuntimeId;
use kinhin_runtimes::DockerRuntime;

use super::ThisMachine;

impl ThisMachine {
    /// `runtime` as it is.
    #[expect(clippy::unused_self, reason = "it looks like the one of Linux")]
    pub(super) const fn with_outside(&self, runtime: DockerRuntime, _: &Docker, _: u32) -> DockerRuntime {
        runtime
    }

    /// Nothing is missing for what is never started.
    #[expect(clippy::unused_async, reason = "it looks like the one of Linux")]
    pub(super) async fn outside_prerequisite(&self, _: RuntimeId) -> Option<String> {
        None
    }
}
