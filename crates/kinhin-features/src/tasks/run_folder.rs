//! Removes the folder of a run. `RunDirectory.swift`.

use std::io;
use std::path::Path;

use kinhin_core::os::{FileKind, Os};

/// Which volume holds a path, without following a link at its end.
pub(super) type VolumeOf = fn(&Path) -> io::Result<u64>;

/// The volume on this machine.
#[cfg(unix)]
pub(super) fn volume_of(path: &Path) -> io::Result<u64> {
    use std::os::unix::fs::MetadataExt;

    std::fs::symlink_metadata(path).map(|info| info.dev())
}

/// Tasks do not run on Windows itself, so nothing is mounted in the folder of a run there.
#[cfg(windows)]
#[allow(clippy::unnecessary_wraps, reason = "asking can fail on the other systems")]
pub(super) fn volume_of(_: &Path) -> io::Result<u64> {
    Ok(0)
}

/// Removes `folder` and all in it. Nothing happens when there is none.
///
/// It refuses when a volume is mounted in there: what is on that volume is not of the run. A folder that the task closed
/// is opened first.
pub(super) fn remove(os: &dyn Os, folder: &Path, volume_of: VolumeOf) -> io::Result<()> {
    if os.symlink_metadata(folder).is_err() {
        return Ok(());
    }
    // Followed: the folder it is in can be a link to another volume.
    let volume = volume_of(&folder.parent().unwrap_or(folder).join("."))?;
    let mut folders = vec![folder.to_path_buf()];
    while let Some(path) = folders.pop() {
        if volume_of(&path)? != volume {
            let text = format!(
                "{} cannot be removed: a volume is mounted at {}",
                folder.display(),
                path.display()
            );
            return Err(io::Error::other(text));
        }
        // What is in the way of this is in the way of the removal too, which tells.
        let mode = os.symlink_metadata(&path).map_or(0, |info| info.mode);
        let _ = os.set_mode(&path, mode | 0o700);
        for name in os.read_dir(&path).unwrap_or_default() {
            let inner = path.join(name);
            let info = os.symlink_metadata(&inner);
            if info.is_ok_and(|info| info.kind == FileKind::Directory) {
                folders.push(inner);
            }
        }
    }
    os.remove_dir_all(folder)
}

#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    #[test]
    fn a_folder_goes_with_all_in_it() {
        let (folder, os) = (TempDir::new().unwrap(), FaultyOs::new());
        let run = folder.path().join("run");
        fs::create_dir_all(run.join("a/b")).unwrap();
        fs::write(run.join("a/b/file"), "").unwrap();
        remove(&os, &run, volume_of).unwrap();
        assert!(!run.exists());
        remove(&os, &run, volume_of).unwrap();
        fs::create_dir(&run).unwrap();
        os.fail(Call::RemoveDirAll, 1, io::ErrorKind::PermissionDenied);
        assert!(remove(&os, &run, volume_of).is_err());
    }

    #[test]
    fn nothing_is_removed_while_a_volume_is_mounted_in_it() {
        let folder = TempDir::new().unwrap();
        fs::create_dir_all(folder.path().join("run/disk")).unwrap();
        let run = folder.path().join("run");
        let with_disk = |path: &Path| Ok(u64::from(path.ends_with("disk")));
        let error = remove(&FaultyOs::new(), &run, with_disk).unwrap_err();
        assert!(error.to_string().contains("a volume is mounted at"));
        assert!(run.join("disk").exists());
        // Nobody knows what is there.
        let unknown = |path: &Path| (!path.ends_with("disk")).then_some(0).ok_or(io::Error::other("gone"));
        assert!(remove(&FaultyOs::new(), &run, unknown).is_err());
        assert!(remove(&FaultyOs::new(), &run, |_| Err(io::Error::other("gone"))).is_err());
        assert!(run.join("disk").exists());
    }

    #[cfg(unix)]
    #[test]
    fn a_closed_folder_goes_too_and_a_link_is_not_followed() {
        use std::os::unix::fs::{PermissionsExt, symlink};

        let folder = TempDir::new().unwrap();
        let run = folder.path().join("run");
        let (closed, kept) = (run.join("closed"), folder.path().join("kept"));
        fs::create_dir_all(&closed).unwrap();
        fs::create_dir(&kept).unwrap();
        fs::write(closed.join("file"), "").unwrap();
        symlink(&kept, run.join("link")).unwrap();
        fs::set_permissions(&closed, fs::Permissions::from_mode(0o000)).unwrap();
        remove(&FaultyOs::new(), &run, volume_of).unwrap();
        assert!(!run.exists() && kept.exists());
    }
}
