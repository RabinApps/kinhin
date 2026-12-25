//! The file that somebody named, and the folder of its project. What the command and the sheet of the app do before a run in
//! Swift, with bounds.

use std::path::{Path, PathBuf};

use kinhin_config::{HostProbe, Machine};
use kinhin_core::os::{FileKind, Os};
use kinhin_core::state_file::read_bounded;

use super::error::name_of;
use super::{WorkflowDocument, WorkflowError};

/// The largest file that is read, in bytes. GitHub takes half of it.
pub(super) const LARGEST: u64 = 1024 * 1024;
/// Where workflows are in a project.
pub(super) const FOLDER: [&str; 2] = [".github", "workflows"];
/// The most files and folders that are copied into a container.
const MOST_ENTRIES: usize = 1_000_000;
/// The most bytes that are.
const MOST_BYTES: u64 = 16 * 1024 * 1024 * 1024;

/// A workflow and the folder that its jobs get a copy of.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorkflowSource {
    /// The workflow.
    pub document: WorkflowDocument,
    /// The folder with a `.git` that the file is in, or the one that it is directly in.
    pub folder: PathBuf,
}

/// Reads workflows.
pub struct Reader<'a> {
    /// The machine.
    pub os: &'a dyn Os,
    /// The user's home folder. Nobody means to copy all of that.
    pub home: &'a Path,
    /// Takes only a file and a folder that belong to the user of this process, for somebody who asks from outside it.
    pub only_own: bool,
}

/// The only workflow of the project in `folder`.
///
/// # Errors
///
/// When there is none, or more than one.
pub fn locate(os: &dyn Os, folder: &Path) -> Result<PathBuf, WorkflowError> {
    let folder = FOLDER.iter().fold(folder.to_owned(), |folder, name| folder.join(name));
    // A folder that cannot be read has none either.
    let names = os.read_dir(&folder).unwrap_or_default();
    let mut found: Vec<_> = names.iter().map(|name| folder.join(name)).collect();
    found.retain(|path| is_workflow(path));
    found.sort();
    match (found.pop(), found.is_empty()) {
        (Some(only), true) => Ok(only),
        (Some(last), false) => {
            found.push(last);
            Err(WorkflowError::Ambiguous(
                found.iter().map(|path| name_of(path)).collect(),
            ))
        }
        (None, _) => Err(WorkflowError::NoneFound(folder.display().to_string())),
    }
}

/// Whether the file at `path` has the name of a workflow.
#[must_use]
pub fn is_workflow(path: &Path) -> bool {
    let extension = path.extension().unwrap_or_default().to_ascii_lowercase();
    extension == "yml" || extension == "yaml"
}

impl Reader<'_> {
    /// Reads the workflow at `path`. A link counts as the file that it leads to, so the folder is always the one that the
    /// file is really in.
    ///
    /// # Errors
    ///
    /// When it is no workflow, or none that may run.
    pub fn read(&self, path: &Path) -> Result<WorkflowSource, WorkflowError> {
        if !path.is_absolute() {
            return Err(WorkflowError::RelativePath(path.display().to_string()));
        }
        let real = real(path);
        let unreadable = |why: String| WorkflowError::Unreadable(name_of(path), why);
        self.require_own(&real, &unreadable)?;
        let bytes = read_bounded(self.os, &real, LARGEST).map_err(|error| unreadable(error.to_string()))?;
        let document = WorkflowDocument::parse(&bytes, path)?;
        let folder = self.project(&real);
        let is_wide = folder.parent().is_none() || self::real(self.home).starts_with(&folder);
        if is_wide {
            return Err(WorkflowError::FolderTooWide(folder.display().to_string()));
        }
        self.require_own(&folder, &unreadable)?;
        Ok(WorkflowSource { document, folder })
    }

    /// The nearest folder around `file` that is a repository, or the one that it is in.
    fn project(&self, file: &Path) -> PathBuf {
        let own = file.parent().unwrap_or(file);
        let is_repository = |folder: &&Path| {
            let is_root = folder.parent().is_none();
            !is_root && self.os.symlink_metadata(&folder.join(".git")).is_ok()
        };
        own.ancestors().find(is_repository).unwrap_or(own).to_owned()
    }

    fn require_own(&self, path: &Path, unreadable: &impl Fn(String) -> WorkflowError) -> Result<(), WorkflowError> {
        let info = self.os.metadata(path);
        let info = info.map_err(|error| unreadable(error.to_string()))?;
        if self.only_own && info.owner != self.os.effective_user() {
            return Err(WorkflowError::OfAnotherUser(path.display().to_string()));
        }
        Ok(())
    }
}

fn real(path: &Path) -> PathBuf {
    PathBuf::from(Machine.resolve_links(&path.to_string_lossy()))
}

/// Whether `folder` is small enough for a copy in a container. It follows no link.
pub(super) fn check_size(os: &dyn Os, folder: &Path) -> Result<(), WorkflowError> {
    check_size_within(os, folder, MOST_ENTRIES, MOST_BYTES)
}

fn check_size_within(os: &dyn Os, folder: &Path, most_entries: usize, most_bytes: u64) -> Result<(), WorkflowError> {
    let refused = |why: String| WorkflowError::FolderNotCopied(folder.display().to_string(), why);
    let (mut entries, mut bytes) = (0, 0_u64);
    let mut folders = vec![folder.to_owned()];
    while let Some(folder) = folders.pop() {
        for name in os.read_dir(&folder).map_err(|error| refused(error.to_string()))? {
            let path = folder.join(name);
            entries += 1;
            // One that has just gone has no size.
            let Ok(info) = os.symlink_metadata(&path) else { continue };
            if info.kind == FileKind::Directory {
                folders.push(path);
            } else {
                bytes = bytes.saturating_add(info.size);
            }
            if entries > most_entries || bytes > most_bytes {
                let gigabytes = most_bytes / (1024 * 1024 * 1024);
                let why = format!("it has more than {most_entries} files or {gigabytes} GB");
                return Err(refused(why));
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use std::{fs, io};

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    const WORKFLOW: &str = "jobs: {a: {steps: []}}";

    struct Rig {
        disk: TempDir,
        os: FaultyOs,
    }

    impl Rig {
        fn new() -> Self {
            Self {
                disk: TempDir::new().unwrap(),
                os: FaultyOs::new(),
            }
        }

        fn at(&self, path: &str) -> PathBuf {
            path.split('/')
                .fold(real(self.disk.path()), |folder, name| folder.join(name))
        }

        fn write(&self, path: &str) -> PathBuf {
            let path = self.at(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(&path, WORKFLOW).unwrap();
            path
        }

        fn read_at_home(&self, path: &Path, home: &str) -> Result<PathBuf, String> {
            let reader = Reader {
                os: &self.os,
                home: &self.at(home),
                only_own: true,
            };
            let source = reader.read(path).map_err(|error| error.to_string())?;
            assert_eq!(source.document.path, path);
            Ok(source.folder)
        }

        fn read(&self, path: &Path) -> Result<PathBuf, String> {
            self.read_at_home(path, "home")
        }
    }

    /// `WorkflowDocumentTests.testLocatesSingleWorkflowAndRejectsAmbiguity`
    #[test]
    fn the_only_workflow_of_a_project_is_found() {
        let rig = Rig::new();
        let folder = rig.at(".github/workflows");
        let missing = locate(&rig.os, &rig.at("")).unwrap_err().to_string();
        assert_eq!(missing, format!("no workflow found in {}", folder.display()));
        let first = rig.write(".github/workflows/ci.yml");
        rig.write(".github/workflows/notes.txt");
        assert_eq!(locate(&rig.os, &rig.at("")), Ok(first));
        rig.write(".github/workflows/release.YAML");
        let names = ["ci.yml", "release.YAML"].map(str::to_owned).to_vec();
        assert_eq!(locate(&rig.os, &rig.at("")), Err(WorkflowError::Ambiguous(names)));
    }

    #[test]
    fn the_folder_is_the_repository_or_that_of_the_file() {
        let rig = Rig::new();
        let file = rig.write("project/.github/workflows/ci.yml");
        assert_eq!(rig.read(&file), Ok(rig.at("project/.github/workflows")));
        fs::write(rig.at("project/.git"), "gitdir: elsewhere").unwrap();
        assert_eq!(rig.read(&file), Ok(rig.at("project")));
    }

    #[test]
    fn a_whole_home_folder_is_never_copied() {
        let rig = Rig::new();
        let file = rig.write("me/ci.yml");
        let folder = rig.at("me");
        for home in ["me", "me/deeper"] {
            let refusal = rig.read_at_home(&file, home).unwrap_err();
            let start = "every job gets a copy of the folder of its project, and for this file that is";
            let expected = format!("{start} {}, ", folder.display());
            assert!(refusal.starts_with(&expected), "{refusal}");
        }
        assert_eq!(rig.read_at_home(&file, "me too"), Ok(rig.at("me")));
        // The root of the disk is no repository, whatever is in it.
        let reader = Reader {
            os: &rig.os,
            home: Path::new("/home"),
            only_own: false,
        };
        let root = rig.disk.path().ancestors().last().unwrap();
        assert_eq!(reader.project(&root.join("ci.yml")), root);
        assert_eq!(reader.project(root), root);
    }

    #[test]
    fn only_a_file_of_ones_own_is_read_for_somebody_else() {
        let rig = Rig::new();
        let file = rig.write("project/ci.yml");
        rig.os.act_as(1_001);
        rig.os.report_owner(1_002);
        let refusal = rig.read(&file).unwrap_err();
        let expected = format!(
            "{} belongs to another user, so this daemon does not run it",
            file.display()
        );
        assert_eq!(refusal, expected);
        let reader = Reader {
            os: &rig.os,
            home: &rig.at("home"),
            only_own: false,
        };
        assert!(reader.read(&file).is_ok());
        rig.os.report_owner(1_001);
        assert!(rig.read(&file).is_ok());
    }

    #[test]
    fn what_cannot_be_read_says_why() {
        let rig = Rig::new();
        assert_eq!(
            rig.read(Path::new("ci.yml")).unwrap_err(),
            "'ci.yml' is not a full path"
        );
        let missing = rig.read(&rig.at("ci.yml")).unwrap_err();
        assert!(missing.starts_with("could not read ci.yml: "), "{missing}");
        let file = rig.write("project/ci.yml");
        rig.os.fail(Call::Metadata, 2, io::ErrorKind::PermissionDenied);
        assert!(rig.read(&file).is_err());
        rig.os.fail(Call::Open, 1, io::ErrorKind::PermissionDenied);
        assert!(rig.read(&file).is_err());
        fs::write(&file, "x".repeat(1024 * 1024 + 1)).unwrap();
        let large = rig.read(&file).unwrap_err();
        assert!(large.contains("1048576"), "{large}");
        fs::write(&file, "jobs: {}").unwrap();
        assert_eq!(rig.read(&file).unwrap_err(), "ci.yml defines no jobs");
    }

    #[cfg(unix)]
    #[test]
    fn a_link_does_not_give_a_file_another_folder() {
        use std::os::unix::fs::symlink;

        let rig = Rig::new();
        let file = rig.write("other/ci.yml");
        fs::create_dir_all(rig.at("project/.git")).unwrap();
        symlink(&file, rig.at("project/ci.yml")).unwrap();
        assert_eq!(rig.read(&rig.at("project/ci.yml")), Ok(rig.at("other")));
    }

    #[test]
    fn a_folder_that_is_too_large_is_not_copied() {
        let rig = Rig::new();
        for name in ["a/b/one", "a/two"] {
            rig.write(name);
        }
        let folder = rig.at("a");
        assert_eq!(check_size(&rig.os, &folder), Ok(()));
        let within = |entries, bytes| check_size_within(&rig.os, &folder, entries, bytes);
        assert_eq!(within(3, 44), Ok(()));
        for (entries, bytes) in [(2, 44), (3, 43)] {
            let why = format!("it has more than {entries} files or 0 GB");
            let refusal = WorkflowError::FolderNotCopied(folder.display().to_string(), why);
            assert_eq!(within(entries, bytes), Err(refusal));
        }
        rig.os.fail(Call::SymlinkMetadata, 1, io::ErrorKind::NotFound);
        assert_eq!(within(3, 44), Ok(()));
        rig.os.fail(Call::ReadDir, 1, io::ErrorKind::PermissionDenied);
        assert!(within(3, 44).is_err());
    }

    #[cfg(unix)]
    #[test]
    fn a_link_in_the_folder_counts_as_itself() {
        let rig = Rig::new();
        fs::create_dir(rig.at("a")).unwrap();
        std::os::unix::fs::symlink("/", rig.at("a/all")).unwrap();
        assert_eq!(check_size_within(&rig.os, &rig.at("a"), 1, 1), Ok(()));
    }
}
