//! Files and directories that only their owner may read: configuration, state, logs and secrets.

use std::ffi::OsString;
use std::fs::File;
use std::io;
use std::path::{Path, PathBuf};

use crate::Error;
use crate::os::{FileKind, OpenHow, Os};

/// The mode of a private file.
pub const PRIVATE_FILE_MODE: u32 = 0o600;
/// The mode of a private directory.
pub const PRIVATE_DIRECTORY_MODE: u32 = 0o700;

/// Creates `path` and its missing parents, all for the owner only, unless it exists already. The mode of a directory
/// that exists is left alone.
///
/// # Errors
///
/// When a directory cannot be created, something else stands in its place, or `path` belongs to another user.
pub fn create_private_directory(os: &dyn Os, path: &Path) -> Result<(), Error> {
    create_directories(os, path, PRIVATE_DIRECTORY_MODE)?;
    require_trusted_owner(os, path)
}

/// Creates `path` and its missing parents with `mode`.
pub(crate) fn create_directories(os: &dyn Os, path: &Path, mode: u32) -> io::Result<()> {
    if is_directory(os, path) {
        return Ok(());
    }
    if let Some(parent) = path.parent().filter(|parent| !parent.as_os_str().is_empty()) {
        create_directories(os, parent, mode)?;
    }
    match os.create_dir(path, mode) {
        // Another process made it in the meantime.
        Err(_) if is_directory(os, path) => Ok(()),
        result => result,
    }
}

fn is_directory(os: &dyn Os, path: &Path) -> bool {
    os.metadata(path).is_ok_and(|info| info.kind == FileKind::Directory)
}

/// Whether kinhin may keep private files in a directory with this owner: it is the user running kinhin or root (a
/// location the system manages), or kinhin itself runs as root. Any other owner can rename or replace what is inside.
#[must_use]
pub fn is_trusted_owner(owner: u32, effective_user: u32) -> bool {
    effective_user == 0 || owner == effective_user || owner == 0
}

/// Checks that `path` is a directory with a trusted owner ([`is_trusted_owner`]). It follows a symbolic link, because
/// moving the support directory with one is ordinary.
///
/// # Errors
///
/// When `path` cannot be read, is not a directory or belongs to another user. The error does not name the path, which can
/// be that of a secret.
pub fn require_trusted_owner(os: &dyn Os, path: &Path) -> Result<(), Error> {
    let info = os.metadata(path)?;
    if info.kind != FileKind::Directory {
        return Err(Error::NotADirectory);
    }
    if !is_trusted_owner(info.owner, os.effective_user()) {
        return Err(Error::UntrustedOwner { uid: info.owner });
    }
    Ok(())
}

/// Writes `data` to `path` so that no one but the owner can read it at any moment: it goes to a new file next to `path`,
/// `.<name>.<UUID>.tmp`, which is then renamed over `path`. A symbolic link at `path` is replaced, not followed.
///
/// It does not wait for the disk, as the Swift version does not: a power cut can lose the write.
///
/// # Errors
///
/// When the directory is missing or belongs to another user, or the machine refuses a step. What was at `path` is then
/// unchanged.
pub fn write_private_file(os: &dyn Os, data: &[u8], path: &Path) -> Result<(), Error> {
    require_trusted_owner(os, directory_of(path))?;
    let temporary = temporary_sibling(os, path)?;
    let file = os.open(
        &temporary,
        OpenHow::CreateNew {
            mode: PRIVATE_FILE_MODE,
        },
    )?;
    // Exactly this mode, whatever the process umask is.
    let written = os
        .set_file_mode(&file, PRIVATE_FILE_MODE)
        .and_then(|()| write_all(os, &file, data));
    drop(file);
    written
        .and_then(|()| os.rename(&temporary, path))
        .map_err(|source| Error::NotWritten {
            source,
            leftover: os.remove_file(&temporary).err(),
        })
}

/// The directory that holds `path`.
pub(crate) fn directory_of(path: &Path) -> &Path {
    path.parent()
        .filter(|parent| !parent.as_os_str().is_empty())
        .unwrap_or(Path::new("."))
}

fn temporary_sibling(os: &dyn Os, path: &Path) -> Result<PathBuf, Error> {
    let name = path.file_name().ok_or(Error::NoFileName)?;
    let mut random = [0; 16];
    os.random(&mut random)?;
    let mut temporary = OsString::from(".");
    temporary.push(name);
    temporary.push(format!(".{}.tmp", random_uuid(random)));
    Ok(path.with_file_name(temporary))
}

/// A version 4 UUID in capitals, as Swift's `UUID().uuidString` writes it.
fn random_uuid(random: [u8; 16]) -> String {
    let bits = u128::from_be_bytes(random);
    let bits = (bits & !(0xF << 76)) | (0x4 << 76);
    let bits = (bits & !(0x3 << 62)) | (0x2 << 62);
    format!(
        "{:08X}-{:04X}-{:04X}-{:04X}-{:012X}",
        bits >> 96,
        (bits >> 80) & 0xFFFF,
        (bits >> 64) & 0xFFFF,
        (bits >> 48) & 0xFFFF,
        bits & 0xFFFF_FFFF_FFFF
    )
}

pub(crate) fn write_all(os: &dyn Os, file: &File, mut data: &[u8]) -> io::Result<()> {
    while !data.is_empty() {
        match os.write(file, data) {
            Ok(0) => return Err(io::ErrorKind::WriteZero.into()),
            Ok(written) => data = data.get(written..).unwrap_or_default(),
            Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
            Err(error) => return Err(error),
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_random_uuid_has_the_shape_swift_writes() {
        assert_eq!(random_uuid([0; 16]), "00000000-0000-4000-8000-000000000000");
        assert_eq!(random_uuid([0xFF; 16]), "FFFFFFFF-FFFF-4FFF-BFFF-FFFFFFFFFFFF");
        assert_eq!(
            random_uuid([
                0x01, 0x23, 0x45, 0x67, 0x89, 0xAB, 0xCD, 0xEF, 0x01, 0x23, 0x45, 0x67, 0x89, 0xAB, 0xCD, 0xEF
            ]),
            "01234567-89AB-4DEF-8123-456789ABCDEF"
        );
    }

    #[test]
    fn the_directory_of_a_bare_name_is_the_current_one() {
        assert_eq!(directory_of(Path::new("state.json")), Path::new("."));
        assert_eq!(directory_of(Path::new("state/fleet.json")), Path::new("state"));
        assert_eq!(directory_of(Path::new("/fleet.json")), Path::new("/"));
    }
}
