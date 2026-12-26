//! `hyperv:`: runners in Windows VMs of Hyper-V, on a Windows host. The Swift product has no such section.

use crate::error::Result;
use crate::value::at_least;
use crate::written;

/// `hyperv:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct HyperV {
    /// `hyperv.image`: the base disk of the VMs, the full path of a `.vhdx` file with an installed Windows.
    pub image: String,
    /// `hyperv.user`: the administrator in that Windows. The password is with the stored tokens, never in the file.
    pub user: String,
    /// `hyperv.switch`: the virtual switch that connects the VMs.
    pub switch: String,
    /// `hyperv.cpus`: the CPUs of each VM.
    pub cpus: i64,
    /// `hyperv.memory_gb`: the memory of each VM in GB.
    pub memory_gb: i64,
    /// `hyperv.max_slots`: the most VMs at once.
    pub max_slots: i64,
    /// `hyperv.min_idle`: idle runners to keep.
    pub min_idle: i64,
    /// `hyperv.fleet_labels`: the runners also have the labels of the fleet that fit Windows.
    pub fleet_labels: bool,
    /// `hyperv.enabled`: it takes jobs.
    pub enabled: bool,
}

impl HyperV {
    /// `hyperv:` with only an image, which has the usual rest.
    #[must_use]
    pub fn new(image: String) -> Self {
        Self {
            image,
            // The one that `kinhin image prepare --hyperv` makes. Windows keeps its own Administrator locked on a PC.
            user: "kinhin".to_owned(),
            // The one that Windows 10 and 11 make. Windows Server has none.
            switch: "Default Switch".to_owned(),
            cpus: 4,
            memory_gb: 8,
            max_slots: 2,
            min_idle: 0,
            fleet_labels: true,
            enabled: true,
        }
    }
}

/// Reads `hyperv:`.
pub(crate) fn read(written: &written::HyperV) -> Result<HyperV> {
    let usual = HyperV::new(image(written.image.as_deref().unwrap_or_default())?);
    // Less than 2 GB starts no Windows.
    let memory_gb = at_least(written.memory_gb, 2, "hyperv.memory_gb", "")?.unwrap_or(usual.memory_gb);
    let max_slots = at_least(written.max_slots, 1, "hyperv.max_slots", "")?.unwrap_or(usual.max_slots);
    let min_idle = at_least(written.min_idle, 0, "hyperv.min_idle", "")?.unwrap_or(usual.min_idle);
    if min_idle > max_slots {
        invalid!("hyperv.min_idle ({min_idle}) must be <= hyperv.max_slots ({max_slots})");
    }
    Ok(HyperV {
        user: name(written.user.as_deref(), "hyperv.user")?.unwrap_or(usual.user),
        switch: name(written.switch.as_deref(), "hyperv.switch")?.unwrap_or(usual.switch),
        cpus: at_least(written.cpus, 1, "hyperv.cpus", "")?.unwrap_or(usual.cpus),
        memory_gb,
        max_slots,
        min_idle,
        fleet_labels: written.fleet_labels.unwrap_or(usual.fleet_labels),
        enabled: written.enabled.unwrap_or(usual.enabled),
        image: usual.image,
    })
}

/// The path of a disk. The same on every system that checks the file, so not by the rules of this one.
fn image(raw: &str) -> Result<String> {
    let path = raw.trim();
    let is_full = match path.as_bytes() {
        [drive, b':', b'\\' | b'/', ..] => drive.is_ascii_alphabetic(),
        _ => false,
    };
    if !is_full || !path.to_lowercase().ends_with(".vhdx") {
        invalid!(
            "hyperv.image must be the full path of a .vhdx file with an installed Windows, such as \
             C:\\VMs\\windows.vhdx, got \"{raw}\""
        );
    }
    Ok(path.to_owned())
}

fn name(raw: Option<&str>, key: &str) -> Result<Option<String>> {
    let name = raw.map(str::trim);
    if name.is_some_and(str::is_empty) {
        invalid!("{key} must not be empty");
    }
    Ok(name.map(str::to_owned))
}
