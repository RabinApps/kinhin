//! The commands of one build, as data. `VideoRunPlan.swift`.
//!
//! The container is given the project's folder, which it can only read, and two folders in `.kinhin/videos/` to write to.
//! In Docker it has the capabilities that the tool needs as root in there and no others, and nothing in it can get more.

use std::path::{Path, PathBuf};

use super::{Repository, VideoError};

/// The way in for a build, as a full path: Apple's `container` finds no other.
pub(super) const BUILD_SCRIPT: &str = "/work/scripts/container-build.sh";
/// The way in for a check, which draws nothing.
pub(super) const CHECK_SCRIPT: &str = "/work/scripts/container-validate.sh";

/// The most processors a build gets. Docker refuses more than the machine has.
const MOST_CPUS: usize = 4;
/// Installing the project's fonts and writing into its folders is what the tool is root for.
const KEPT_CAPABILITIES: [&str; 7] = ["CHOWN", "DAC_OVERRIDE", "FOWNER", "FSETID", "KILL", "SETGID", "SETUID"];
/// Chromium and ffmpeg start many, but not without end.
const MOST_PROCESSES: &str = "4096";

/// What runs the containers of builds.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VideoRuntime {
    /// Apple's `container`.
    AppleContainer,
    /// Docker, or something with its command.
    Docker,
}

impl VideoRuntime {
    /// The name of its program.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::AppleContainer => "container",
            Self::Docker => "docker",
        }
    }

    /// Asks whether it works.
    pub(super) const fn probe(self) -> &'static [&'static str] {
        match self {
            Self::AppleContainer => &["system", "status"],
            Self::Docker => &["info", "--format", "{{.ServerVersion}}"],
        }
    }

    /// What to say when it does not.
    pub(super) const fn is_down(self) -> &'static str {
        match self {
            Self::AppleContainer => "the container system service is not running (container system start)",
            Self::Docker => "the Docker daemon is not running",
        }
    }

    /// Ends the container `name` and takes it away.
    pub(super) fn removal(self, name: &str) -> [String; 3] {
        let words = match self {
            Self::AppleContainer => ["delete", "--force", name],
            Self::Docker => ["rm", "--force", name],
        };
        words.map(str::to_owned)
    }

    fn limits(self, cpus: &str) -> Vec<&str> {
        match self {
            // Each of its containers is a VM of its own.
            Self::AppleContainer => vec!["-c", cpus, "-m", "6G"],
            Self::Docker => {
                let mut flags = vec!["--cpus", cpus, "--memory", "6g"];
                flags.extend(["--cap-drop", "ALL"]);
                flags.extend(KEPT_CAPABILITIES.iter().flat_map(|name| ["--cap-add", *name]));
                flags.extend(["--security-opt", "no-new-privileges"]);
                flags.extend(["--pids-limit", MOST_PROCESSES]);
                flags
            }
        }
    }
}

/// What is built, and how. Whatever is `None` is up to the video's file.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct BuildOptions {
    /// The name of the video.
    pub video: String,
    /// The name of a theme.
    pub theme: Option<String>,
    /// The shape of the picture, such as `16:9`.
    pub format: Option<String>,
    /// `on`, `off` or `all`.
    pub captions: Option<String>,
    /// How captions look.
    pub caption_style: Option<String>,
    /// A track of the image, a file of the project, or `off`.
    pub music: Option<String>,
    /// `draft`, `standard` or `high`.
    pub quality: Option<String>,
    /// Pictures in a second: `24`, `30` or `60`.
    pub fps: Option<String>,
    /// Only these scenes: their ids, with commas between them.
    pub scenes: Option<String>,
    /// A quick look, and not the finished video.
    pub fast: bool,
}

impl BuildOptions {
    /// The video `name` as its file says.
    #[must_use]
    pub fn of(name: &str) -> Self {
        Self {
            video: name.to_owned(),
            ..Self::default()
        }
    }

    /// What was chosen of what a runner in CI can be told too, by its name there.
    pub(super) fn choices(&self) -> impl Iterator<Item = (&'static str, &str)> {
        let all = [
            ("theme", &self.theme),
            ("format", &self.format),
            ("captions", &self.captions),
            ("caption_style", &self.caption_style),
            ("music", &self.music),
            ("quality", &self.quality),
            ("fps", &self.fps),
        ];
        all.into_iter()
            .filter_map(|(name, value)| Some((name, value.as_deref().filter(|value| !value.is_empty())?)))
    }

    /// The arguments of the script in the image.
    fn arguments(&self) -> Vec<String> {
        let mut words = vec!["--project".to_owned(), self.video.clone()];
        for (name, value) in self.choices() {
            words.extend([format!("--{}", name.replace('_', "-")), value.to_owned()]);
        }
        if let Some(scenes) = self.scenes.as_ref().filter(|scenes| !scenes.is_empty()) {
            words.extend(["--scene".to_owned(), scenes.clone()]);
        }
        if self.fast {
            words.push("--fast".to_owned());
        }
        words
    }
}

/// The folders of a project, as the first part of what `-v` takes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Mounts {
    project: String,
    output: String,
    cache: String,
}

impl Mounts {
    /// Those of `repository`.
    pub(super) fn of(repository: &Repository) -> Result<Self, VideoError> {
        // The others are in it.
        mountable(repository.folder()).map(|project| Self {
            project,
            output: repository.output_folder().display().to_string(),
            cache: repository.cache_folder().display().to_string(),
        })
    }
}

/// How large a container is, and what it is called.
pub(super) struct Container<'a> {
    pub(super) runtime: VideoRuntime,
    pub(super) name: &'a str,
    pub(super) image: &'a str,
    /// How many processors the machine has.
    pub(super) cpus: usize,
}

impl Container<'_> {
    /// The arguments that build a video in it.
    pub(super) fn build(&self, mounts: &Mounts, options: &BuildOptions) -> Vec<String> {
        let Mounts { project, output, cache } = mounts;
        let mut words = self.start();
        for (folder, place) in [(project, "/project:ro"), (output, "/work/out"), (cache, "/work/raw")] {
            words.extend(["-v".to_owned(), format!("{folder}:{place}")]);
        }
        words.extend([self.image, BUILD_SCRIPT].map(str::to_owned));
        words.extend(options.arguments());
        words
    }

    /// The arguments that check `video` in it, or all of them. That writes nothing and needs no network.
    pub(super) fn check(&self, mounts: &Mounts, video: Option<&str>) -> Vec<String> {
        let mut words = self.start();
        if self.runtime == VideoRuntime::Docker {
            words.extend(["--network", "none"].map(str::to_owned));
        }
        let folder = format!("{}:/project:ro", mounts.project);
        words.extend(["-v", &folder, self.image, CHECK_SCRIPT].map(str::to_owned));
        let chosen = video.map_or_else(|| vec!["--all"], |video| vec!["--project", video]);
        words.extend(chosen.into_iter().map(str::to_owned));
        words
    }

    fn start(&self) -> Vec<String> {
        let cpus = self.cpus.clamp(1, MOST_CPUS).to_string();
        let mut words = vec!["run", "--rm", "--name", self.name];
        words.extend(self.runtime.limits(&cpus));
        words.into_iter().map(str::to_owned).collect()
    }
}

/// `folder` as text, if a mount can name it: there is a colon after it.
fn mountable(folder: &Path) -> Result<String, VideoError> {
    let refused = || VideoError::UnmountablePath(folder.display().to_string());
    let text = folder.to_str().ok_or_else(refused)?;
    if without_drive(text, cfg!(windows)).contains(':') {
        return Err(refused());
    }
    Ok(text.to_owned())
}

/// `path` without the `C:` of a system that `has_drives`. Docker knows that one from a separator.
fn without_drive(path: &str, has_drives: bool) -> &str {
    path.get(2..).filter(|_| has_drives).unwrap_or(path)
}

/// Whether `name` can be that of an image. It ends up in commands and in files of YAML.
pub(super) fn require_image(name: &str) -> Result<(), VideoError> {
    let is_allowed =
        |letter: char| letter.is_ascii_alphanumeric() || matches!(letter, '.' | '_' | '-' | '/' | ':' | '@');
    let is_image = name.starts_with(|first: char| first.is_ascii_alphanumeric()) && name.chars().all(is_allowed);
    is_image
        .then_some(())
        .ok_or_else(|| VideoError::Unavailable(format!("'{name}' is not the name of an image")))
}

/// Where the parts of a build are on this machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Engine {
    pub(super) runtime: VideoRuntime,
    pub(super) program: PathBuf,
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use kinhin_testkit::os::FaultyOs;

    use super::*;

    fn at(path: &str) -> Repository {
        Repository::new(Arc::new(FaultyOs::new()), Path::new(path))
    }

    fn container(runtime: VideoRuntime) -> Container<'static> {
        let (name, image) = ("n", "img:1");
        Container {
            runtime,
            name,
            image,
            cpus: 2,
        }
    }

    fn build(runtime: VideoRuntime, options: &BuildOptions, cpus: usize) -> Vec<String> {
        let container = Container {
            cpus,
            ..container(runtime)
        };
        container.build(&Mounts::of(&at("/r")).unwrap(), options)
    }

    fn mount(folder: &Path, place: &str) -> String {
        format!("{}:{place}", folder.display())
    }

    /// `VideoTests.testDockerRunMountsTheRepoReadOnlyAndTheOutputAndCache`
    #[test]
    fn docker_gets_the_project_to_read_and_two_folders_to_write() {
        let repository = at("/r");
        let kept = "--cap-add CHOWN --cap-add DAC_OVERRIDE --cap-add FOWNER --cap-add FSETID --cap-add KILL \
                    --cap-add SETGID --cap-add SETUID";
        let expected = format!(
            "run --rm --name n --cpus 4 --memory 6g --cap-drop ALL {kept} --security-opt no-new-privileges \
             --pids-limit 4096 -v {} -v {} -v {} img:1 /work/scripts/container-build.sh --project launch",
            mount(Path::new("/r"), "/project:ro"),
            mount(&repository.output_folder(), "/work/out"),
            mount(&repository.cache_folder(), "/work/raw"),
        );
        let words = build(VideoRuntime::Docker, &BuildOptions::of("launch"), 8);
        assert_eq!(words.join(" "), expected);
    }

    /// `VideoTests.testAppleContainerUsesItsOwnSizeFlags` and `testCPUsAreClampedToTheMachine`
    #[test]
    fn a_build_gets_what_the_machine_has_but_not_all_of_a_large_one() {
        for (cpus, expected) in [(0, "1"), (1, "1"), (2, "2"), (64, "4")] {
            let words = build(VideoRuntime::AppleContainer, &BuildOptions::of("launch"), cpus);
            let start = format!("run --rm --name n -c {expected} -m 6G -v ");
            assert!(words.join(" ").starts_with(&start), "{words:?}");
        }
    }

    /// `VideoTests.testOptionsBecomeFlagsOfTheEntryScript`
    #[test]
    fn what_was_chosen_is_told_to_the_script() {
        let chosen = |text: &str| Some(text.to_owned());
        let options = BuildOptions {
            video: "social/vertical".to_owned(),
            theme: chosen("midnight"),
            format: chosen("9:16"),
            captions: chosen("off"),
            caption_style: chosen("box"),
            music: chosen("audio/bed.mp3"),
            quality: chosen("high"),
            fps: chosen("60"),
            scenes: chosen("app,outro"),
            fast: true,
        };
        assert_eq!(
            options.arguments().join(" "),
            "--project social/vertical --theme midnight --format 9:16 --captions off --caption-style box --music \
             audio/bed.mp3 --quality high --fps 60 --scene app,outro --fast"
        );
        let empty = BuildOptions {
            theme: chosen(""),
            scenes: chosen(""),
            ..BuildOptions::of("a")
        };
        assert_eq!(empty.arguments(), ["--project", "a"]);
    }

    /// `VideoTests.testValidateChecksWithTheReadOnlyRepositoryAndNoOutput` and `testValidateWithoutANameChecksEveryVideo`
    #[test]
    fn a_check_can_only_read() {
        let check = |runtime, video| container(runtime).check(&Mounts::of(&at("/r")).unwrap(), video);
        let project = mount(Path::new("/r"), "/project:ro");
        let words = check(VideoRuntime::Docker, Some("launch")).join(" ");
        let end = format!("--network none -v {project} img:1 /work/scripts/container-validate.sh --project launch");
        assert!(words.ends_with(&end) && words.contains("--cap-drop ALL"), "{words}");
        let words = check(VideoRuntime::AppleContainer, None).join(" ");
        assert_eq!(
            words,
            format!("run --rm --name n -c 2 -m 6G -v {project} img:1 /work/scripts/container-validate.sh --all")
        );
    }

    #[test]
    fn a_folder_that_a_mount_cannot_name_is_refused() {
        let refused = Err(VideoError::UnmountablePath("/a:b".to_owned()));
        assert_eq!(Mounts::of(&at("/a:b")), refused);
        assert_eq!(without_drive(r"C:\a", true), r"\a");
        assert_eq!(without_drive("C:/a", false), "C:/a");
        assert_eq!(without_drive("/", true), "/");
    }

    #[test]
    fn a_folder_with_a_name_that_is_no_text_is_refused() {
        #[cfg(unix)]
        let name = std::os::unix::ffi::OsStringExt::from_vec(vec![b'/', 0xff]);
        #[cfg(windows)]
        let name = std::os::windows::ffi::OsStringExt::from_wide(&[0xd800]);
        let name: std::ffi::OsString = name;
        assert!(mountable(Path::new(&name)).is_err());
    }

    #[test]
    fn each_runtime_takes_a_container_away_in_its_way() {
        assert_eq!(VideoRuntime::Docker.removal("n"), ["rm", "--force", "n"]);
        assert_eq!(VideoRuntime::AppleContainer.removal("n"), ["delete", "--force", "n"]);
    }

    #[test]
    fn an_image_has_a_name_that_is_nothing_else() {
        for name in ["kinhin-video:local", "ghcr.io/a/b@sha256:00", "a"] {
            assert_eq!(require_image(name), Ok(()));
        }
        for name in ["", "--privileged", "a b", "a\"\nb", "$(x)"] {
            let refused = format!("'{name}' is not the name of an image");
            assert_eq!(require_image(name), Err(VideoError::Unavailable(refused)));
        }
    }
}
