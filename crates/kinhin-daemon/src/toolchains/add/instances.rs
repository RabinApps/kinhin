//! Which instances run an image, and whether anything can be installed in them. `ToolchainAdd.instances`.

use std::io::ErrorKind;

use kinhin_config::Config;
use kinhin_core::state_file::{MAX_BYTES, read_bounded};
use kinhin_domain::{InstanceId, InstanceNaming, RuntimeId, VmPhase, VmRecord};

use super::NotUpdated;
use super::target::{Kind, Target};
use crate::Workshop;

/// The instances of an image.
#[derive(Debug, Default)]
pub(crate) struct Instances {
    pub(crate) running: Vec<(InstanceId, VmRecord)>,
    pub(crate) skipped: Vec<NotUpdated>,
}

impl Instances {
    pub(crate) fn of(target: &Target, records: Vec<VmRecord>, config: &Config, naming: &InstanceNaming) -> Self {
        let mut found = Self::default();
        let mut records = records;
        records.sort_by(|one, other| one.id.cmp(&other.id));
        for record in records {
            let reason = match other_image(target, &record, config) {
                Some(reason) => Some(reason),
                None if !runs(target, &record, config) => continue,
                None => not_ready(&record),
            };
            // The name becomes an argument of a command.
            let id = naming
                .existing_instance_id(&record.id)
                .map_err(|error| error.to_string());
            match reason.map_or(id, Err) {
                Ok(id) => found.running.push((id, record)),
                Err(reason) => found.skipped.push(NotUpdated { id: record.id, reason }),
            }
        }
        found
    }
}

/// The runtime of the instance. An old record has none, and is of a VM.
fn runtime(record: &VmRecord) -> Option<RuntimeId> {
    if record.runtime.is_none() {
        Some(RuntimeId::Tart)
    } else {
        record.runtime_id()
    }
}

/// Why the tools for the default image are not for this VM, although it is none of `images:`.
fn other_image(target: &Target, record: &VmRecord, config: &Config) -> Option<String> {
    let image = record.image.as_ref()?;
    let is_vm = target.kind == Kind::DefaultImage && runtime(record) == Some(RuntimeId::Tart);
    let is_of_project = is_vm && !config.tart_images().any(|known| known.name == *image);
    is_of_project.then(|| format!("runs the per-project image {image}; add the tools under that projects: entry"))
}

/// Whether the instance is one of the image.
fn runs(target: &Target, record: &VmRecord, config: &Config) -> bool {
    let is_on = |wanted| runtime(record) == Some(wanted);
    let image = record.image.as_deref();
    match &target.kind {
        Kind::DefaultImage => is_on(RuntimeId::Tart) && image.is_none_or(|image| image == target.image),
        Kind::Image => is_on(RuntimeId::Tart) && image == Some(&target.image),
        Kind::ContainerSection => is_on(RuntimeId::AppleContainer),
        Kind::ContainerPools(names) => {
            let container = config.container.as_ref();
            let pool = container.map(|container| container.pool_or_default(record.pool.as_deref()));
            let pool = pool.and_then(|pool| pool.name.as_ref());
            is_on(RuntimeId::AppleContainer) && pool.is_some_and(|pool| names.contains(pool))
        }
        Kind::Docker => is_on(RuntimeId::Docker),
    }
}

/// Why nothing can be installed in the instance now. One that runs a job is no exception: the job goes on, and the tools are
/// for the next one.
fn not_ready(record: &VmRecord) -> Option<String> {
    if record.outside_runner == Some(true) {
        return Some("gets a new VM from the image for its next step".to_owned());
    }
    match record.phase {
        VmPhase::Warm | VmPhase::Ready | VmPhase::Busy => None,
        VmPhase::Cloning | VmPhase::Booting | VmPhase::Registering => {
            Some("still starting; run the command again once it is ready".to_owned())
        }
        VmPhase::Deleting | VmPhase::Failed => Some(format!("{}; it is being removed", record.phase.as_str())),
    }
}

impl Workshop {
    /// The instances of the fleet, also of one that runs. Only the engine changes that file or moves it away.
    pub(crate) fn instance_records(&self) -> Result<Vec<VmRecord>, String> {
        let file = self.paths.state().join("fleet.json");
        let bytes = match read_bounded(&*self.os, &file, MAX_BYTES) {
            Ok(bytes) => bytes,
            Err(kinhin_core::Error::Os(error)) if error.kind() == ErrorKind::NotFound => return Ok(Vec::new()),
            Err(error) => return Err(unreadable(&error)),
        };
        serde_json::from_slice(&bytes).map_err(|error| unreadable(&error))
    }
}

fn unreadable(error: &dyn std::error::Error) -> String {
    format!("fleet.json, which lists the running instances, cannot be read: {error}")
}
