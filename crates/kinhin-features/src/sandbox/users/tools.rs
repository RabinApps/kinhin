//! Whether the sandbox users can use the programs that a run needs. `SandboxUserTools.swift`.
//!
//! They cannot read the home of the person, so only what is installed for the whole system works. A program that any user can
//! change is refused: a run could change what the next one starts, outside of its sandbox.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::os::{FileInfo, FileKind, Os};

use super::super::Locate;

/// Where programs for the whole system are.
const FOLDERS: [&str; 7] = [
    "/opt/homebrew/bin",
    "/usr/local/bin",
    "/opt/local/bin",
    "/usr/bin",
    "/bin",
    "/usr/sbin",
    "/sbin",
];
/// Where a sandbox user, or the sandbox, cannot read.
const CLOSED: [&str; 6] = [
    "/Users/",
    "/Volumes/",
    "/tmp/",
    "/private/tmp/",
    "/var/folders/",
    "/private/var/folders/",
];
/// The package of `srt` has about a thousand files.
pub(super) const MOST_FILES: u32 = 20_000;
/// What to do about it.
pub(super) const ADVICE: &str = "The sandbox users need Node, ripgrep and srt installed system-wide (in /usr/local or \
                                 /opt/homebrew, not under your home)";

/// Finds programs for the whole system only.
pub(crate) fn locate_for_users(os: Arc<dyn Os>) -> Locate {
    Arc::new(move |name| {
        let mut programs = FOLDERS.iter().map(|folder| Path::new(folder).join(name));
        programs.find(|program| os.check_executable(program).is_ok())
    })
}

/// Looks at files as a sandbox user would meet them.
pub(super) struct Reach<'a> {
    pub(super) os: &'a dyn Os,
    /// Where a link leads in the end.
    pub(super) resolve: &'a dyn Fn(&Path) -> PathBuf,
    /// More files than this are too many to look at.
    pub(super) most_files: u32,
}

/// Whether everybody can change it. In a folder with the sticky bit everybody can only add to it.
fn is_open_to_all(info: &FileInfo) -> bool {
    let is_sticky = info.kind == FileKind::Directory && info.mode & 0o1000 != 0;
    info.mode & 0o002 != 0 && !is_sticky
}

impl Reach<'_> {
    /// Why a sandbox user cannot safely run `program`.
    pub(super) fn problem(&self, program: &Path) -> Option<String> {
        let real = (self.resolve)(program);
        [program, &real]
            .into_iter()
            .find_map(|path| self.problem_on_the_way(path))
    }

    fn problem_on_the_way(&self, path: &Path) -> Option<String> {
        let shown = path.display();
        if CLOSED.iter().any(|folder| path.starts_with(folder)) {
            return Some(format!("{shown} is in a folder the sandbox users cannot read"));
        }
        path.ancestors().find_map(|part| {
            let shown = part.display();
            let Ok(info) = self.os.metadata(part) else {
                return Some(format!("{shown} cannot be examined"));
            };
            let needed = if part == path { 0o004 } else { 0o001 };
            if info.mode & needed == 0 {
                return Some(format!("{shown} is not open to other users"));
            }
            is_open_to_all(&info).then(|| format!("{shown} can be written by the sandbox users"))
        })
    }

    /// The same for `script`, which starts more code of its package: outside of the sandbox too.
    pub(super) fn problem_with_package(&self, script: &Path) -> Option<String> {
        if let Some(why) = self.problem(script) {
            return Some(why);
        }
        let real = (self.resolve)(script);
        let has_manifest = |folder: &&Path| self.os.metadata(&folder.join("package.json")).is_ok();
        let package = real.ancestors().skip(1).find(has_manifest)?;
        let mut folders = vec![package.to_path_buf()];
        let mut seen: u32 = 0;
        while let Some(folder) = folders.pop() {
            let Ok(names) = self.os.read_dir(&folder) else {
                return Some(format!("{} cannot be examined", folder.display()));
            };
            for path in names.into_iter().map(|name| folder.join(name)) {
                seen = seen.saturating_add(1);
                if seen > self.most_files {
                    return Some(format!("{} holds too many files to check", package.display()));
                }
                // A link that leads nowhere is nothing that is started.
                let Ok(info) = self.os.metadata(&path) else { continue };
                if is_open_to_all(&info) {
                    return Some(format!("{} can be written by the sandbox users", path.display()));
                }
                let target = (self.resolve)(&path);
                if target == path {
                    folders.extend((info.kind == FileKind::Directory).then_some(path));
                } else if !target.starts_with(package) {
                    // What is in the package is looked at anyway.
                    if let Some(why) = self.problem(&target) {
                        return Some(why);
                    }
                }
            }
        }
        None
    }
}

#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    #[test]
    fn what_cannot_be_looked_at_is_not_used() {
        let folder = TempDir::new().unwrap();
        let os = FaultyOs::new();
        os.serve_below(folder.path());
        fs::create_dir(folder.path().join("srt")).unwrap();
        for name in ["package.json", "cli.js"] {
            fs::write(folder.path().join("srt").join(name), "").unwrap();
        }
        for (path, mode) in [
            ("", 0o755),
            ("srt", 0o755),
            ("srt/cli.js", 0o755),
            ("srt/package.json", 0o644),
        ] {
            os.set_mode(&folder.path().join(path), mode).unwrap();
        }
        let look = |most_files| {
            let reach = Reach {
                os: &os,
                resolve: &Path::to_path_buf,
                most_files,
            };
            reach.problem_with_package(Path::new("/srt/cli.js")).unwrap_or_default()
        };
        assert_eq!(look(2), "");
        assert_eq!(look(1), "/srt holds too many files to check");
        os.fail(Call::ReadDir, 1, std::io::ErrorKind::PermissionDenied);
        assert_eq!(look(2), "/srt cannot be examined");
        os.fail(Call::Metadata, 1, std::io::ErrorKind::PermissionDenied);
        assert_eq!(look(2), "/srt/cli.js cannot be examined");
    }
}
