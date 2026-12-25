//! The videos of a project: one file for each in its `.kinhin/videos/`, in YAML or JSON, in folders if one likes. The video
//! tool finds them in the same way, so what is listed is what can be built. `VideoProjects.swift`.

use std::fs;
use std::io::{self, Write};
use std::path::{Component, Path, PathBuf};
use std::sync::Arc;

use kinhin_config::{HostProbe, Machine};
use kinhin_core::os::{FileKind, OpenHow, Os};
use kinhin_core::state_file::read_bounded;

use super::VideoError;

/// Where the videos of a project are.
pub const FOLDER: &str = ".kinhin/videos";
/// What the name of a file with a video ends in, the one that counts first at the front.
pub(super) const EXTENSIONS: [&str; 3] = ["yml", "yaml", "json"];
/// The folders in it that hold something else.
const OTHER_FOLDERS: [&str; 6] = ["adapters", "out", ".cache", "fonts", "music", "themes"];
/// How much of a folder is looked at, and how deep, in case it is no folder of videos at all.
const MOST_ENTRIES: usize = 20_000;
const DEEPEST: usize = 16;
/// The largest file with a video that is read, in bytes.
const LARGEST: u64 = 1024 * 1024;

/// The modes of what is written: it goes into a repository, so everybody may read it.
const FOLDER_MODE: u32 = 0o755;
const FILE_MODE: u32 = 0o644;

/// The folder of a project.
#[derive(Clone)]
pub struct Repository {
    pub(super) os: Arc<dyn Os>,
    folder: PathBuf,
    /// Only what belongs to the user of this process and is really in the folder is used.
    only_own: bool,
}

impl Repository {
    /// The folder at `path`, for its own user in a terminal.
    #[must_use]
    pub fn new(os: Arc<dyn Os>, path: &Path) -> Self {
        Self {
            os,
            folder: path.to_owned(),
            only_own: false,
        }
    }

    /// The folder at `path`, for somebody who asks from another process. `home` is the home folder of this process's user.
    ///
    /// # Errors
    ///
    /// When it is no folder of that user, or has all of their files in it.
    pub fn of_client(os: Arc<dyn Os>, path: &Path, home: &Path) -> Result<Self, VideoError> {
        if !path.is_absolute() {
            return Err(VideoError::RelativePath(path.display().to_string()));
        }
        let folder = real(path);
        let shown = folder.display().to_string();
        if !os.metadata(&folder).is_ok_and(|info| info.kind == FileKind::Directory) {
            return Err(VideoError::NotAFolder(shown));
        }
        if folder.parent().is_none() || real(home).starts_with(&folder) {
            return Err(VideoError::TooWide(shown));
        }
        let repository = Self {
            os,
            folder,
            only_own: true,
        };
        repository.check(&repository.folder)?;
        Ok(repository)
    }

    /// The folder itself.
    #[must_use]
    pub fn folder(&self) -> &Path {
        &self.folder
    }

    /// Where its videos are.
    #[must_use]
    pub fn videos_folder(&self) -> PathBuf {
        self.at(FOLDER)
    }

    /// Where finished videos go.
    #[must_use]
    pub fn output_folder(&self) -> PathBuf {
        self.videos_folder().join("out")
    }

    /// What builds keep for the next one.
    #[must_use]
    pub fn cache_folder(&self) -> PathBuf {
        self.videos_folder().join(".cache")
    }

    /// The path in the folder that is written as `relative` in a file of the project, so with `/`.
    pub(super) fn at(&self, relative: &str) -> PathBuf {
        relative
            .split('/')
            .fold(self.folder.clone(), |path, part| path.join(part))
    }

    /// `path` as seen from the folder, with `/`, or all of it when it is not in there.
    #[must_use]
    pub fn relative(&self, path: &Path) -> String {
        path.strip_prefix(&self.folder).map_or_else(
            |_| path.display().to_string(),
            |inside| {
                let parts = inside.iter().map(|part| part.to_string_lossy());
                parts.collect::<Vec<_>>().join("/")
            },
        )
    }

    /// The names of its videos, in order: `launch`, `social/vertical`. A folder that cannot be read has none.
    #[must_use]
    pub fn videos(&self) -> Vec<String> {
        self.videos_within(MOST_ENTRIES)
    }

    fn videos_within(&self, most_entries: usize) -> Vec<String> {
        let mut names = Vec::new();
        let mut left = most_entries;
        let mut folders = vec![(self.videos_folder(), String::new(), 0)];
        while let Some((folder, prefix, depth)) = folders.pop() {
            for (path, name) in self.entries(&folder).into_iter().take(left) {
                left -= 1;
                // Of a link one only sees that it is one, so no folder is seen twice.
                let kind = self.os.symlink_metadata(&path).map(|info| info.kind);
                if matches!(kind, Ok(FileKind::Directory)) {
                    let is_other = depth == 0 && OTHER_FOLDERS.contains(&&*name);
                    if !is_other && depth < DEEPEST {
                        folders.push((path, format!("{prefix}{name}/"), depth + 1));
                    }
                } else if let Some(stem) = config_stem(&name) {
                    names.push(format!("{prefix}{stem}"));
                }
            }
        }
        names.sort();
        names
    }

    /// The paths and names of what is in `folder`, or nothing when that is not ours to read.
    pub(super) fn entries(&self, folder: &Path) -> Vec<(PathBuf, String)> {
        let readable = self.check(folder).is_ok();
        let names = readable.then(|| self.os.read_dir(folder).unwrap_or_default());
        let names = names.into_iter().flatten();
        names
            .map(|name| (folder.join(&name), name.to_string_lossy().into_owned()))
            .collect()
    }

    /// The file of the video `name`, if there is one.
    #[must_use]
    pub fn config_of(&self, name: &str) -> Option<PathBuf> {
        let folder = self.videos_folder();
        let valid = is_valid_name(name).then_some(EXTENSIONS);
        let mut candidates = valid.into_iter().flatten().map(|extension| {
            let file = format!("{name}.{extension}");
            file.split('/').fold(folder.clone(), |path, part| path.join(part))
        });
        candidates.find(|path| self.exists(path))
    }

    /// The file of the video `name`.
    ///
    /// # Errors
    ///
    /// When the project has no such video, or none at all, or it may not be used.
    pub fn require_video(&self, name: &str) -> Result<PathBuf, VideoError> {
        self.require_videos()?;
        let Some(file) = self.config_of(name) else {
            return Err(VideoError::UnknownVideo(name.to_owned(), self.videos()));
        };
        self.check(&file).map(|()| file)
    }

    /// Checks that the project has a folder for videos.
    pub(super) fn require_videos(&self) -> Result<(), VideoError> {
        let folder = self.videos_folder();
        if !self.exists(&folder) {
            return Err(VideoError::NoVideosFolder(self.folder.display().to_string()));
        }
        self.check(&folder)
    }

    pub(super) fn exists(&self, path: &Path) -> bool {
        self.os.metadata(path).is_ok()
    }

    /// Whether `path` may be used, if it is there. For the own user in a terminal everything may.
    pub(super) fn check(&self, path: &Path) -> Result<(), VideoError> {
        if !self.only_own {
            return Ok(());
        }
        let shown = || path.display().to_string();
        if !real(path).starts_with(&self.folder) {
            return Err(VideoError::LeadsOutside(shown()));
        }
        let owner = self.os.metadata(path).map(|info| info.owner);
        if owner.is_ok_and(|owner| owner != self.os.effective_user()) {
            return Err(VideoError::OfAnotherUser(shown()));
        }
        Ok(())
    }

    /// The text of a file of the project.
    pub(super) fn read(&self, path: &Path) -> Result<String, VideoError> {
        self.check(path)?;
        let bytes = read_bounded(&*self.os, path, LARGEST).map_err(|error| disk(path, &error))?;
        String::from_utf8(bytes).map_err(|error| disk(path, &error))
    }

    /// Makes the folder at `path` and those around it.
    pub(super) fn make_folder(&self, path: &Path) -> Result<(), VideoError> {
        self.check(path)?;
        let missing: Vec<_> = path.ancestors().take_while(|folder| !self.exists(folder)).collect();
        for folder in missing.into_iter().rev() {
            let made = self.os.create_dir(folder, FOLDER_MODE);
            // Somebody else may have made it meanwhile.
            made.or_else(|error| if self.exists(folder) { Ok(()) } else { Err(error) })
                .map_err(|error| disk(folder, &error))?;
        }
        Ok(())
    }

    /// Writes a file that is not there yet, and the folders around it.
    pub(super) fn write_new(&self, path: &Path, content: &[u8]) -> Result<(), VideoError> {
        path.parent().map_or(Ok(()), |folder| self.make_folder(folder))?;
        self.create(path, FILE_MODE, content)
            .map_err(|error| match error.kind() {
                io::ErrorKind::AlreadyExists => VideoError::AlreadyExists(path.display().to_string()),
                _ => disk(path, &error),
            })
    }

    fn create(&self, path: &Path, mode: u32, content: &[u8]) -> io::Result<()> {
        let file = self.os.open(path, OpenHow::CreateNew { mode });
        file.and_then(|mut file| file.write_all(content))
    }

    /// Puts `text` in the place of what is in the file at `path`, all at once. It keeps its access rights, and a link
    /// stays one.
    pub(super) fn replace(&self, path: &Path, text: &str) -> Result<(), VideoError> {
        self.check(path)?;
        let target = real(path);
        let mut temporary = target.clone().into_os_string();
        temporary.push(".kinhin-new");
        let temporary = PathBuf::from(temporary);
        // One that a kinhin left behind that was killed.
        self.os.remove_file(&temporary).ok();
        let mode = self.os.metadata(&target).map_or(FILE_MODE, |info| info.mode);
        let written = self
            .create(&temporary, mode, text.as_bytes())
            .and_then(|()| self.os.set_mode(&temporary, mode))
            .and_then(|()| self.os.rename(&temporary, &target));
        written.map_err(|error| {
            self.os.remove_file(&temporary).ok();
            disk(path, &error)
        })
    }

    /// The folder of the video that was built last, below the one for all of them. That one itself when it has none.
    #[must_use]
    pub fn latest_output(&self) -> PathBuf {
        let all = self.output_folder();
        let folders = self
            .entries(&all)
            .into_iter()
            .filter(|(_, name)| !name.starts_with('.'));
        let changed = folders.filter_map(|(path, _)| {
            let info = fs::metadata(&path).ok().filter(fs::Metadata::is_dir)?;
            // The time only decides which folder a message names.
            Some((info.modified().ok(), path))
        });
        changed.max().map_or(all, |(_, path)| path)
    }
}

pub(super) fn disk(path: &Path, error: &impl ToString) -> VideoError {
    VideoError::Disk(path.display().to_string(), error.to_string())
}

fn real(path: &Path) -> PathBuf {
    PathBuf::from(Machine.resolve_links(&path.to_string_lossy()))
}

/// The name of a video without the end that tells what is in the file, if it is one.
pub(super) fn config_stem(file: &str) -> Option<&str> {
    let (stem, extension) = file.rsplit_once('.')?;
    let is_config = EXTENSIONS.iter().any(|known| extension.eq_ignore_ascii_case(known));
    (is_config && !stem.is_empty()).then_some(stem)
}

/// Whether `name` is that of a file below a folder, and never one elsewhere, however this system reads paths.
pub(super) fn is_valid_name(name: &str) -> bool {
    name.split('/').all(|part| {
        let mut components = Path::new(part).components();
        let first = components.next();
        matches!(first, Some(Component::Normal(_))) && components.next().is_none()
    })
}

#[cfg(test)]
pub(super) mod tests {
    use std::time::{Duration, SystemTime};

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    /// A project in a folder of its own.
    pub(in crate::video) struct Rig {
        pub(in crate::video) disk: TempDir,
        pub(in crate::video) os: Arc<FaultyOs>,
        pub(in crate::video) repository: Repository,
    }

    impl Rig {
        pub(in crate::video) fn new() -> Self {
            let disk = TempDir::new().unwrap();
            let os = Arc::new(FaultyOs::new());
            let folder = real(disk.path()).join("project");
            fs::create_dir(&folder).unwrap();
            let repository = Repository::new(os.clone(), &folder);
            Self { disk, os, repository }
        }

        /// The same project for somebody who asks a daemon.
        pub(in crate::video) fn for_client(&self) -> Repository {
            let home = self.disk.path().join("home");
            Repository::of_client(self.os.clone(), self.repository.folder(), &home).unwrap()
        }

        pub(in crate::video) fn write(&self, path: &str, text: &str) -> PathBuf {
            let path = self.repository.at(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(&path, text).unwrap();
            path
        }

        pub(in crate::video) fn text(&self, path: &str) -> String {
            fs::read_to_string(self.repository.at(path)).unwrap()
        }
    }

    /// `VideoTests.testListFindsConfigsInSubfoldersAndSkipsTheRest`
    #[test]
    fn videos_are_found_in_folders_and_nothing_else_is() {
        let rig = Rig::new();
        assert!(rig.repository.videos().is_empty());
        for file in [
            "launch.yml",
            "teaser.json",
            "more.YAML",
            "social/vertical.yml",
            "social/music/late.yml",
            "adapters/acme/adapter.yml",
            "out/launch.json",
            ".cache/x.yml",
            "fonts/readme.json",
            "themes/brand.yml",
            "notes.txt",
            "no-extension",
            ".yml",
        ] {
            rig.write(&format!(".kinhin/videos/{file}"), "name: x\n");
        }
        let names = ["launch", "more", "social/music/late", "social/vertical", "teaser"];
        assert_eq!(rig.repository.videos(), names);
        assert_eq!(rig.for_client().videos(), names);
    }

    #[test]
    fn a_folder_without_an_end_is_not_listed_to_its_end() {
        let rig = Rig::new();
        rig.write(&format!(".kinhin/videos/{}deep.yml", "a/".repeat(DEEPEST + 1)), "");
        assert!(rig.repository.videos().is_empty());
        rig.write(&format!(".kinhin/videos/{}less.yml", "a/".repeat(DEEPEST)), "");
        assert_eq!(rig.repository.videos().len(), 1);
        for name in ["b", "c", "d"] {
            rig.write(&format!(".kinhin/videos/{name}.yml"), "");
        }
        assert_eq!(rig.repository.videos().len(), 4);
        assert!(rig.repository.videos_within(2).len() <= 2);
    }

    /// `VideoTests.testFileLookupAcceptsEveryExtensionAndRefusesEscapes`
    #[test]
    fn a_name_never_leads_out_of_the_folder() {
        let rig = Rig::new();
        let missing = rig.repository.require_video("a").unwrap_err();
        let folder = rig.repository.folder().display().to_string();
        assert_eq!(missing, VideoError::NoVideosFolder(folder));
        for file in ["a.yml", "b.yaml", "c.json", "d/e.yml"] {
            rig.write(&format!(".kinhin/videos/{file}"), "");
        }
        rig.write("secret.yml", "");
        for name in ["a", "b", "c", "d/e"] {
            let found = rig.repository.require_video(name);
            assert_eq!(found.ok(), rig.repository.config_of(name));
        }
        for name in [
            "missing",
            "../../secret",
            "/etc/passwd",
            "",
            "a/",
            "d//e",
            "./a",
            "d/./e",
        ] {
            assert_eq!(rig.repository.config_of(name), None, "{name}");
        }
        let unknown = rig.repository.require_video("x").unwrap_err();
        let names = ["a", "b", "c", "d/e"].map(str::to_owned).to_vec();
        assert_eq!(unknown, VideoError::UnknownVideo("x".to_owned(), names));
        #[cfg(windows)]
        assert!(!is_valid_name(r"a\..\..\b") && !is_valid_name("C:"));
    }

    #[test]
    fn a_client_gets_only_a_project_of_the_same_user() {
        let rig = Rig::new();
        let of = |path: &Path, home: &Path| {
            Repository::of_client(rig.os.clone(), path, home)
                .map(|found| found.folder)
                .map_err(|error| error.to_string())
        };
        let project = rig.repository.folder().to_owned();
        let (shown, elsewhere) = (project.display(), real(rig.disk.path()).join("home"));
        assert_eq!(of(&project, &elsewhere), Ok(project.clone()));
        assert_eq!(of(Path::new("a"), &elsewhere).unwrap_err(), "'a' is not a full path");
        let missing = of(&project.join("x"), &elsewhere).unwrap_err();
        assert_eq!(missing, format!("{} is not a folder", project.join("x").display()));
        let wide = "has all your files in it, and a build sees the whole folder: choose the folder of a project";
        for home in [project.clone(), project.join("deeper")] {
            assert_eq!(of(&project, &home).unwrap_err(), format!("{shown} {wide}"));
        }
        let root = project.ancestors().last().unwrap();
        assert_eq!(of(root, &elsewhere).unwrap_err(), format!("{} {wide}", root.display()));
        rig.os.act_as(1_001);
        rig.os.report_owner(1_002);
        let stranger = format!("{shown} belongs to another user, so this daemon does not use it");
        assert_eq!(of(&project, &elsewhere).unwrap_err(), stranger);
    }

    #[test]
    fn a_client_never_reaches_the_file_of_somebody_else() {
        let rig = Rig::new();
        let file = rig.write(".kinhin/videos/a.yml", "");
        let client = rig.for_client();
        rig.os.act_as(1_001);
        rig.os.report_owner(1_002);
        let refused = |path: &Path| VideoError::OfAnotherUser(path.display().to_string());
        assert_eq!(client.require_video("a"), Err(refused(&client.videos_folder())));
        assert_eq!(client.read(&file), Err(refused(&file)));
        assert_eq!(client.replace(&file, "x"), Err(refused(&file)));
        let folder = client.videos_folder();
        assert_eq!(client.make_folder(&folder), Err(refused(&folder)));
        assert!(client.videos().is_empty());
        let outside = rig.disk.path().join("outside");
        let leads = VideoError::LeadsOutside(outside.display().to_string());
        assert_eq!(client.write_new(&outside.join("x"), b""), Err(leads));
    }

    #[cfg(unix)]
    #[test]
    fn a_link_out_of_the_project_is_only_for_the_own_terminal() {
        use std::os::unix::fs::symlink;

        let rig = Rig::new();
        let outside = rig.disk.path().join("outside");
        fs::create_dir(&outside).unwrap();
        fs::write(outside.join("a.yml"), "secret").unwrap();
        let videos = rig.repository.videos_folder();
        fs::create_dir(videos.parent().unwrap()).unwrap();
        symlink(&outside, &videos).unwrap();
        let client = rig.for_client();
        assert_eq!(rig.repository.videos(), ["a"]);
        assert!(client.videos().is_empty());
        assert!(rig.repository.require_video("a").is_ok());
        let refused = VideoError::LeadsOutside(videos.display().to_string());
        assert_eq!(client.require_video("a").unwrap_err(), refused);
        fs::remove_file(&videos).unwrap();
        fs::create_dir(&videos).unwrap();
        symlink(outside.join("a.yml"), videos.join("a.yml")).unwrap();
        for refused in [
            client.require_video("a").map(|_| ()),
            client.read(&videos.join("a.yml")).map(|_| ()),
            client.replace(&videos.join("a.yml"), "x"),
        ] {
            let leads = VideoError::LeadsOutside(videos.join("a.yml").display().to_string());
            assert_eq!(refused, Err(leads));
        }
        // In a terminal the file that the link leads to is changed, and the link stays.
        rig.repository.replace(&videos.join("a.yml"), "new").unwrap();
        assert_eq!(fs::read_to_string(outside.join("a.yml")).unwrap(), "new");
        assert!(videos.join("a.yml").is_symlink());
        // A folder that leads to itself is seen once.
        symlink(&videos, videos.join("again")).unwrap();
        assert_eq!(rig.repository.videos(), ["a"]);
    }

    #[test]
    fn a_new_file_never_takes_the_place_of_another() {
        let rig = Rig::new();
        let path = rig.repository.at("a/b/c.yml");
        rig.repository.write_new(&path, b"one").unwrap();
        let again = rig.repository.write_new(&path, b"two");
        assert_eq!(again, Err(VideoError::AlreadyExists(path.display().to_string())));
        assert_eq!(rig.text("a/b/c.yml"), "one");
        rig.os.fail(Call::Open, 1, io::ErrorKind::PermissionDenied);
        let refused = rig.repository.write_new(&rig.repository.at("a/x"), b"");
        assert!(refused.is_err_and(|error| !error.is_usage()));
        rig.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
        assert!(rig.repository.write_new(&rig.repository.at("d/x"), b"").is_err());
        // Somebody else makes the folder at the same moment.
        let folder = rig.repository.at("e");
        let made = folder.clone();
        rig.os.before(Call::CreateDir, 1, move || fs::create_dir(made).unwrap());
        assert_eq!(rig.repository.make_folder(&folder), Ok(()));
    }

    #[test]
    fn a_file_is_replaced_whole_or_not_at_all() {
        let rig = Rig::new();
        let path = rig.write("a.yml", "old");
        rig.write("a.yml.kinhin-new", "of a kinhin that was killed");
        rig.repository.replace(&path, "new").unwrap();
        assert_eq!(rig.text("a.yml"), "new");
        rig.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
        assert!(rig.repository.replace(&path, "newer").is_err());
        assert_eq!(rig.text("a.yml"), "new");
        assert_eq!(rig.repository.entries(rig.repository.folder()).len(), 1);
    }

    #[test]
    fn a_text_is_read_within_bounds() {
        let rig = Rig::new();
        let path = rig.write("a.yml", "é");
        assert_eq!(rig.repository.read(&path).as_deref(), Ok("é"));
        fs::write(&path, [0xff]).unwrap();
        assert!(rig.repository.read(&path).is_err());
        fs::write(&path, "x".repeat(1024 * 1024 + 1)).unwrap();
        assert!(rig.repository.read(&path).is_err());
    }

    /// `VideoCommandTests.testTheFinishedVideoIsTheNewestFolderUnderOut`
    #[test]
    fn the_folder_that_changed_last_has_the_video() {
        let rig = Rig::new();
        let out = rig.repository.output_folder();
        assert_eq!(rig.repository.latest_output(), out);
        for file in ["launch/a.mp4", "launch-4x5/a.mp4", ".work/a", "notes.txt"] {
            rig.write(&format!(".kinhin/videos/out/{file}"), "");
        }
        // Not every system lets one set the time of a folder, so it is a file that comes later.
        std::thread::sleep(Duration::from_millis(20));
        rig.write(".kinhin/videos/out/launch-4x5/b.mp4", "");
        let changed = fs::metadata(out.join("launch-4x5")).unwrap().modified().unwrap();
        assert!(changed <= SystemTime::now() + Duration::from_secs(5));
        assert_eq!(rig.repository.latest_output(), out.join("launch-4x5"));
        let shown = rig.repository.relative(&rig.repository.latest_output());
        assert_eq!(shown, ".kinhin/videos/out/launch-4x5");
        assert_eq!(rig.repository.relative(Path::new("elsewhere")), "elsewhere");
    }
}
