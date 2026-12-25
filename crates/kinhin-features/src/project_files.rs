//! Writing into a project that somebody else may have made. Its folders can be links to anywhere, and a file is never left
//! half written.

use std::io::{self, Write};
use std::path::{Component, Path, PathBuf};

use kinhin_config::{HostProbe, Machine};
use kinhin_core::os::{FileKind, OpenHow, Os};

/// The modes of what is new: it goes into a repository, so everybody may read it.
const FOLDER_MODE: u32 = 0o755;
const FILE_MODE: u32 = 0o644;

/// `path` with every link in it followed, as far as it exists.
pub(crate) fn real(path: &Path) -> PathBuf {
    PathBuf::from(Machine.resolve_links(&path.to_string_lossy()))
}

/// `path`, which is a full one, with its `..` worked out as they are written, so without a look at links.
pub(crate) fn without_dots(path: &Path) -> PathBuf {
    let mut plain = PathBuf::new();
    // A path of Windows that begins with `\\?\` still has its `.` here.
    for part in path.components().filter(|part| *part != Component::CurDir) {
        match part {
            Component::ParentDir => {
                plain.pop();
            }
            part => plain.push(part),
        }
    }
    plain
}

/// Whether what is written to `path` lands below `root`, once the links that are there are followed. A link that leads
/// nowhere does not count as inside: nobody can tell where it will lead.
pub(crate) fn stays_inside(os: &dyn Os, root: &Path, path: &Path) -> bool {
    let is_there = |path: &&Path| os.symlink_metadata(path).is_ok();
    let existing = path.ancestors().find(is_there);
    existing.is_some_and(|existing| os.metadata(existing).is_ok() && real(existing).starts_with(real(root)))
}

/// Makes the folder at `path` and those around it.
pub(crate) fn make_folder(os: &dyn Os, path: &Path) -> io::Result<()> {
    let is_folder = |path: &Path| os.metadata(path).is_ok_and(|info| info.kind == FileKind::Directory);
    let missing: Vec<_> = path.ancestors().take_while(|folder| !is_folder(folder)).collect();
    missing.into_iter().rev().try_for_each(|folder| {
        let made = os.create_dir(folder, FOLDER_MODE);
        // Somebody else may have made it meanwhile.
        made.or_else(|error| if is_folder(folder) { Ok(()) } else { Err(error) })
    })
}

/// Puts `content` in the place of what is at `path`, all at once. A file keeps its access rights. A link is replaced, not
/// followed.
pub(crate) fn replace(os: &dyn Os, path: &Path, content: &[u8]) -> io::Result<()> {
    let mut random = [0; 8];
    os.random(&mut random)?;
    // A name that nobody has, so that nothing of the user is in the way.
    let mut temporary = path.as_os_str().to_owned();
    temporary.push(format!(".{:016x}.kinhin-new", u64::from_be_bytes(random)));
    let temporary = PathBuf::from(temporary);
    let old = os.symlink_metadata(path).ok();
    let mode = old
        .filter(|info| info.kind == FileKind::Regular)
        .map(|info| info.mode & 0o777);
    let new = OpenHow::CreateNew {
        mode: mode.unwrap_or(FILE_MODE),
    };
    let mut file = os.open(&temporary, new)?;
    let written = file.write_all(content).and_then(|()| os.sync(&file));
    drop(file);
    written
        // The mask of the process may have taken rights away that the old file has.
        .and_then(|()| mode.map_or(Ok(()), |mode| os.set_mode(&temporary, mode)))
        .and_then(|()| os.rename(&temporary, path))
        .inspect_err(|_| {
            os.remove_file(&temporary).ok();
        })
}

#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    fn names(folder: &Path) -> Vec<String> {
        let entries = fs::read_dir(folder).unwrap();
        let mut names: Vec<_> = entries
            .map(|entry| entry.unwrap().file_name().into_string().unwrap())
            .collect();
        names.sort();
        names
    }

    #[test]
    fn a_file_is_replaced_at_once_or_not_at_all() {
        let disk = TempDir::new().unwrap();
        let file = disk.path().join("a.yml");
        for call in [Call::Random, Call::Open, Call::Sync, Call::SetMode, Call::Rename] {
            fs::write(&file, "old").unwrap();
            let os = FaultyOs::new();
            os.fail(call, 1, io::ErrorKind::PermissionDenied);
            let error = replace(&os, &file, b"new").unwrap_err();
            assert_eq!(error.kind(), io::ErrorKind::PermissionDenied);
            assert_eq!(fs::read_to_string(&file).unwrap(), "old");
            assert_eq!(names(disk.path()), ["a.yml"]);
        }
        let os = FaultyOs::new();
        replace(&os, &file, b"new").unwrap();
        replace(&os, &disk.path().join("b.yml"), b"b").unwrap();
        assert_eq!(fs::read_to_string(&file).unwrap(), "new");
        assert_eq!(names(disk.path()), ["a.yml", "b.yml"]);
    }

    #[test]
    fn folders_are_made_as_deep_as_it_takes() {
        let disk = TempDir::new().unwrap();
        let folder = disk.path().join("a").join("b");
        let os = FaultyOs::new();
        os.fail(Call::CreateDir, 2, io::ErrorKind::PermissionDenied);
        make_folder(&os, &folder).unwrap_err();
        assert!(!folder.exists());
        let made = folder.clone();
        os.before(Call::CreateDir, 1, move || fs::create_dir(made).unwrap());
        make_folder(&os, &folder).unwrap();
        make_folder(&os, &folder).unwrap();
        assert!(folder.is_dir());
    }

    #[test]
    fn a_path_that_is_not_there_yet_is_inside_or_not() {
        let disk = TempDir::new().unwrap();
        let root = disk.path().join("project");
        fs::create_dir(&root).unwrap();
        let os = FaultyOs::new();
        assert!(stays_inside(&os, &root, &root.join("a").join("b")));
        assert!(!stays_inside(&os, &root, &disk.path().join("other")));
    }

    #[cfg(unix)]
    #[test]
    fn links_are_followed_to_see_where_they_lead() {
        use std::os::unix::fs::{PermissionsExt, symlink};

        let disk = TempDir::new().unwrap();
        let root = disk.path().join("project");
        fs::create_dir_all(root.join("shared")).unwrap();
        fs::write(disk.path().join("file"), "theirs").unwrap();
        for (name, target) in [
            ("in", root.join("shared")),
            ("out", disk.path().into()),
            ("no", "/no/such".into()),
        ] {
            symlink(target, root.join(name)).unwrap();
        }
        let os = FaultyOs::new();
        let inside = |path: &str| stays_inside(&os, &root, &root.join(path));
        assert_eq!(
            ["in/a", "in", "out/a", "out", "no", "no/a"].map(inside),
            [true, true, false, false, false, false]
        );
        // The link goes, and what it led to stays.
        let link = root.join("link");
        symlink(disk.path().join("file"), &link).unwrap();
        replace(&os, &link, b"ours").unwrap();
        assert!(!link.is_symlink());
        assert_eq!(fs::read_to_string(disk.path().join("file")).unwrap(), "theirs");
        fs::set_permissions(&link, fs::Permissions::from_mode(0o775)).unwrap();
        replace(&os, &link, b"again").unwrap();
        assert_eq!(fs::metadata(&link).unwrap().permissions().mode() & 0o777, 0o775);
    }
}
