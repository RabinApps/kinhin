//! `outside.rs` on Windows: no runner can be held in there outside its guest.

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};

use kinhin_config::{Config, Docker};
use kinhin_domain::RuntimeId;
use kinhin_runtimes::{AppleContainerRuntime, DockerRuntime, TartRuntime};

use super::ThisMachine;

#[expect(clippy::unused_self, reason = "it looks like the one of the other systems")]
impl ThisMachine {
    /// `runtime` as it is.
    pub(super) const fn docker_with_outside(&self, runtime: DockerRuntime, _: &Docker, _: u32) -> DockerRuntime {
        runtime
    }

    /// `runtime` as it is.
    pub(super) fn tart_with_outside(&self, runtime: TartRuntime, _: &Config, _: Option<PathBuf>) -> TartRuntime {
        runtime
    }

    /// `runtime` as it is.
    pub(super) const fn apple_with_outside(
        &self,
        runtime: AppleContainerRuntime,
        _: Option<&Config>,
    ) -> AppleContainerRuntime {
        runtime
    }

    /// Nothing is missing for what is never started.
    #[expect(clippy::unused_async, reason = "it looks like the one of the other systems")]
    pub(super) async fn outside_prerequisites(&self, _: &BTreeSet<RuntimeId>, _: Option<&Path>) -> BTreeSet<String> {
        BTreeSet::new()
    }
}
