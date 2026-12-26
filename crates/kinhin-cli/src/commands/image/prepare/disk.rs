//! `image prepare --hyperv`. The Swift product has no Hyper-V VMs.

use std::fs;
use std::path::{Path, PathBuf, absolute};

use kinhin_daemon::{DiskError, NewDisk, Workshop};
use kinhin_domain::RuntimeError;
use tokio_util::sync::CancellationToken;

use super::super::Halt;
use super::existing;
use crate::arguments::Prepare;
use crate::failure::{Failure, USAGE};
use crate::output::Output;

/// Makes the base disk of Hyper-V VMs from an installer of Windows.
pub(super) async fn prepare(
    workshop: &Workshop,
    order: Prepare,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    // The command line has both.
    let (target, installer) = (
        order.target.unwrap_or_default(),
        order.disk.windows_iso.unwrap_or_default(),
    );
    if !target.to_lowercase().ends_with(".vhdx") {
        let text = format!("--target must be the path of a new .vhdx file, got \"{target}\"");
        return Err(Failure::new(text, USAGE).into());
    }
    let script = order.provision_script.as_deref().map(|path| {
        fs::read_to_string(path)
            .map_err(|error| Failure::new(format!("--provision-script {path} cannot be read: {error}"), USAGE))
    });
    let disk = NewDisk {
        installer: full(existing("--windows-iso", &installer)?),
        edition: order.disk.edition,
        disk_gb: order.disk.disk_gb,
        script: script.transpose()?,
    };
    let target = full(Path::new(&target)).to_string_lossy().into_owned();
    output.note(
        "making the disk takes about half an hour. Windows needs a license, also in a VM: check that yours allows this",
    );
    let made = workshop.make_hyperv_disk(target, &disk, cancel).await;
    let section = made.map_err(|error| match error {
        DiskError::Runtime(RuntimeError::Cancelled) => Halt::Cancelled,
        error => Halt::Failed(error.into()),
    })?;
    output.print(&format!("base disk ready: {}", section.image));
    output.print("to use it, put this into your config:");
    output.print("  hyperv:");
    output.print(&format!("    image: '{}'", section.image.replace('\'', "''")));
    output.print(&format!("    user: '{}'", section.user.replace('\'', "''")));
    Ok(0)
}

/// Hyper-V takes no path that depends on the current directory.
fn full(path: &Path) -> PathBuf {
    // It only fails for an empty path, and neither is one.
    absolute(path).unwrap_or_default()
}
