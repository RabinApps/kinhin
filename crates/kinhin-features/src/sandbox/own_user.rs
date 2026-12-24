//! Whether a Mac lets a task run in the sandbox as the user themselves. `OwnUserSandboxPolicy.swift`.

use std::path::Path;

use kinhin_core::os::{FileKind, Os};
use kinhin_core::state_file::read_bounded;

/// The file that says so. Only root can write it, so that nothing that runs as the user can allow it to itself.
pub const OWN_USER_FILE: &str = "/Library/Application Support/Kinhin/own-user-sandbox";

/// Whether the administrator has allowed it in `file`: a file and a folder that only root can write, no links, with exactly
/// what `kinhin sandbox allow-own-user` writes. Anything else means no.
#[must_use]
pub fn is_own_user_allowed(os: &dyn Os, file: &Path) -> bool {
    let is_trusted = |path: &Path, kind: FileKind| {
        let info = os.symlink_metadata(path);
        info.is_ok_and(|info| info.kind == kind && info.owner == 0 && info.mode & 0o022 == 0)
    };
    let folder = file.parent().unwrap_or(file);
    is_trusted(folder, FileKind::Directory)
        && is_trusted(file, FileKind::Regular)
        && read_bounded(os, file, 64).is_ok_and(|content| content == b"allow\n")
}

#[cfg(test)]
mod tests {
    use kinhin_core::private_file::write_private_file;
    use kinhin_testkit::os::FaultyOs;
    use tempfile::TempDir;

    use super::*;

    #[test]
    fn only_the_file_that_root_wrote_allows_it() {
        let folder = TempDir::new().unwrap();
        let file = folder.path().join("own-user-sandbox");
        let write = |text: &str| write_private_file(&FaultyOs::new(), text.as_bytes(), &file).unwrap();
        let as_root = FaultyOs::new();
        as_root.report_owner(0);
        assert!(!is_own_user_allowed(&as_root, &file));
        write("allow\n");
        assert!(is_own_user_allowed(&as_root, &file));
        assert!(!is_own_user_allowed(&as_root, &folder.path().join("none/file")));
        for content in ["allow", "allow\nmore", "", &"x".repeat(100)] {
            write(content);
            assert!(!is_own_user_allowed(&as_root, &file));
        }
        write("allow\n");
        let as_user = FaultyOs::new();
        as_user.report_owner(501);
        assert!(!is_own_user_allowed(&as_user, &file));
    }

    #[cfg(unix)]
    #[test]
    fn a_link_or_a_file_that_others_can_write_does_not() {
        use std::fs;
        use std::os::unix::fs::{PermissionsExt, symlink};

        let folder = TempDir::new().unwrap();
        let (file, link) = (folder.path().join("file"), folder.path().join("link"));
        let os = FaultyOs::new();
        os.report_owner(0);
        write_private_file(&FaultyOs::new(), b"allow\n", &file).unwrap();
        symlink(&file, &link).unwrap();
        assert!(is_own_user_allowed(&os, &file) && !is_own_user_allowed(&os, &link));
        for (path, mode) in [(file.as_path(), 0o664), (folder.path(), 0o777)] {
            fs::set_permissions(path, fs::Permissions::from_mode(mode)).unwrap();
            assert!(!is_own_user_allowed(&os, &file));
            fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
        }
    }
}
