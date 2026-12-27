//! What the helper reads and writes in the folder of its instance. A helper outlives the daemon that started it, so both
//! forms are those of the Swift engine.

use kinhin_domain::{ReferenceDate, StepEnvironmentKind};
use serde::{Deserialize, Serialize};

use crate::process_table::ProcessIdentity;

/// What the helper needs, in `spec.json`. No secret.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Spec {
    /// The instance.
    pub id: String,
    /// The image of every step, whatever the runner asks for.
    pub image: String,
    /// The CPUs of a step.
    pub cpu: u32,
    /// The memory of a step.
    #[serde(rename = "memoryMB")]
    pub memory_mb: u32,
    /// The disk of a step; without it as much as the fleet plans with.
    #[serde(rename = "diskGB", default, skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<u32>,
    /// `reserve.disk_gb`: a step ends when this machine has less free.
    #[serde(rename = "reserveDiskGB", default, skip_serializing_if = "Option::is_none")]
    pub reserve_disk_gb: Option<u32>,
    /// How many seconds the environment of a step may take to start.
    pub boot_timeout: u32,
    /// Where the runner package and its JDK are installed.
    pub program: String,
    /// What each step runs in. Without it a Tart VM, as in the first versions.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub environment: Option<StepEnvironmentKind>,
    /// The `tart` command; without it the one on `PATH`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tart_path: Option<String>,
    /// `tart_home`: where Tart keeps its VMs, when that is not the usual place. The Swift engine does not write it: its
    /// helper only has the variable `TART_HOME`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tart_home: Option<String>,
    /// The command line tool of the containers; without it the one on `PATH`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub container_path: Option<String>,
    /// The platform of the containers, such as `linux/arm64`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// The Docker runtime of the containers (`docker.runtime_sandbox`), such as `runsc`; without it Docker's own. The
    /// Swift engine does not write it: there the steps of such a runner ignore that setting.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub container_runtime: Option<String>,
}

impl Spec {
    /// What each step runs in.
    #[must_use]
    pub fn environment(&self) -> StepEnvironmentKind {
        self.environment.unwrap_or(StepEnvironmentKind::TartVm)
    }
}

/// What the helper writes about itself, in `state.json`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct State {
    /// The helper.
    pub helper: ProcessIdentity,
    /// When Atlassian's runner was started.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub runner_since: Option<ReferenceDate>,
    /// The runner ended by itself. The helper lives on for as long as it takes to clean up.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ended: Option<bool>,
}
