//! The command line of `video`.

use std::path::PathBuf;

use clap::{Args, Subcommand};
use kinhin_features::video::{CiSystem, VideoRuntime};

/// What to do with the videos of a project.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum VideoCommand {
    /// Create a starter video in .kinhin/videos/
    ///
    /// With --workflow and no name, only the pipeline is written. Nothing is overwritten. GitHub's goes to
    /// .github/workflows/kinhin-video.yml, for --on-fleet; the other systems' are started by hand.
    Init(StartVideo),
    /// List the videos in .kinhin/videos/
    List(ShowProject),
    /// Build a video from its config
    ///
    /// Builds in a container from a published image, which is pulled on first use, so there is nothing to copy into your
    /// repository. The container can only read the repository; the video and what the next build can use again land in
    /// .kinhin/videos/out and .kinhin/videos/.cache. With one video in the folder the name may be left out.
    Build(Box<BuildVideo>),
    /// Check a video's config without rendering it
    ///
    /// Runs the build's own checks: the config, theme, captions, music, text limits and claims, and that the clip of each
    /// scene is there. It renders nothing, so it is quick once the image is there. Exits 3 when a video has a problem.
    Validate(CheckVideo),
    /// List themes or start one of your own
    Theme {
        #[command(subcommand)]
        command: ThemeCommand,
    },
    /// Find music and add it to a video
    Music {
        #[command(subcommand)]
        command: MusicCommand,
    },
    /// Record one app window as a clip, no pointer (not in this version yet)
    Record(RecordWindow),
}

impl VideoCommand {
    pub(crate) const fn is_json(&self) -> bool {
        match self {
            Self::List(project)
            | Self::Theme {
                command: ThemeCommand::List(project),
            }
            | Self::Music {
                command: MusicCommand::List(project),
            } => project.json,
            Self::Music {
                command: MusicCommand::Search(search),
            } => search.json,
            Self::Record(record) => record.json,
            _ => false,
        }
    }
}

/// Which project.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Project {
    /// The repository, by default the current folder
    #[arg(long, value_name = "PATH")]
    pub(crate) dir: Option<PathBuf>,
}

/// Which project, and how the answer looks.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct ShowProject {
    #[command(flatten)]
    pub(crate) project: Project,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// Which files are written for a new video.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct StartVideo {
    /// Its name, by default `launch`. `social/vertical` is one in a folder
    pub(crate) name: Option<String>,
    #[command(flatten)]
    pub(crate) project: Project,
    /// Also write the CI pipeline that builds it on a kinhin runner
    #[arg(long)]
    pub(crate) workflow: bool,
    #[command(flatten)]
    pub(crate) ci: ChosenCi,
    /// Runner labels for that pipeline, by default those of a self-hosted Linux runner, such as self-hosted,linux
    #[arg(long, value_name = "LABELS")]
    pub(crate) runs_on: Option<String>,
    /// The video image that the pipeline runs
    #[arg(long, value_name = "REF")]
    pub(crate) image: Option<String>,
}

/// The CI system of the repository.
#[derive(Args, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct ChosenCi {
    /// auto (the one the repository uses), github, gitea, forgejo, gitlab, bitbucket, azure or buildkite
    #[arg(long, value_name = "SYSTEM", value_parser = ci)]
    pub(crate) ci: Option<Ci>,
}

/// A CI system, or the one that a repository uses.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Ci {
    Auto,
    System(CiSystem),
}

fn ci(text: &str) -> Result<Ci, String> {
    if text == "auto" {
        return Ok(Ci::Auto);
    }
    let system = CiSystem::ALL.into_iter().find(|system| system.name() == text);
    let names = || CiSystem::ALL.map(CiSystem::name).join(", ");
    system
        .map(Ci::System)
        .ok_or_else(|| format!("it takes auto, {}", names()))
}

/// What the container of a video is made from.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct ChosenContainer {
    /// Which container runtime it runs in: container or docker. By default the first that works
    #[arg(long, value_name = "NAME", value_parser = runtime)]
    pub(crate) runtime: Option<VideoRuntime>,
    /// Use this video image instead of the released one
    #[arg(long, value_name = "REF")]
    pub(crate) image: Option<String>,
}

fn runtime(text: &str) -> Result<VideoRuntime, &'static str> {
    let all = [VideoRuntime::AppleContainer, VideoRuntime::Docker];
    let named = all.into_iter().find(|runtime| runtime.name() == text);
    named.ok_or("it takes container or docker")
}

/// Which video is built, and how.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct BuildVideo {
    /// The video. With only one it may be left out
    pub(crate) name: Option<String>,
    #[command(flatten)]
    pub(crate) project: Project,
    #[command(flatten)]
    pub(crate) look: Look,
    /// A preview: quicker encode, no .webm
    #[arg(long)]
    pub(crate) fast: bool,
    /// Build only these scenes as a quick preview: their ids, with commas between them
    #[arg(long, value_name = "IDS")]
    pub(crate) scene: Option<String>,
    /// Rebuild whenever the video's files change, until Ctrl-C
    #[arg(long)]
    pub(crate) watch: bool,
    #[command(flatten)]
    pub(crate) container: ChosenContainer,
    /// Build on a runner with the repository's GitHub workflow. It uses gh
    #[arg(long, conflicts_with_all = ["scene", "watch"])]
    pub(crate) on_fleet: bool,
    /// With --on-fleet: the branch to run the workflow on, by default the current one
    #[arg(long = "ref", value_name = "BRANCH")]
    pub(crate) branch: Option<String>,
    #[command(flatten)]
    pub(crate) ci: ChosenCi,
}

/// What a video looks and sounds like, where that is not as its file says.
#[derive(Args, Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Look {
    /// paper, clean, midnight, blueprint, chalk, kinhin-site or your own
    #[arg(long, value_name = "NAME")]
    pub(crate) theme: Option<String>,
    /// 16:9, 9:16, 4:5 or 1:1
    #[arg(long, value_name = "RATIO")]
    pub(crate) format: Option<String>,
    /// Burn captions into the picture
    #[arg(long, value_name = "WHICH", value_parser = ["on", "off", "all"])]
    pub(crate) captions: Option<String>,
    /// outline, box, shadow, bold, minimal or karaoke
    #[arg(long, value_name = "STYLE")]
    pub(crate) caption_style: Option<String>,
    /// A catalog track, a file in the repository, or off
    #[arg(long, value_name = "TRACK")]
    pub(crate) music: Option<String>,
    /// How well it is encoded. Draft is --fast, and high is slower
    #[arg(long, value_name = "QUALITY", value_parser = ["draft", "standard", "high"])]
    pub(crate) quality: Option<String>,
    /// Frames per second, usually 30
    #[arg(long, value_name = "N", value_parser = ["24", "30", "60"])]
    pub(crate) fps: Option<String>,
}

/// Which video is checked.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct CheckVideo {
    /// The video. With only one it may be left out
    pub(crate) name: Option<String>,
    #[command(flatten)]
    pub(crate) project: Project,
    /// Check every video in the repository
    #[arg(long)]
    pub(crate) all: bool,
    #[command(flatten)]
    pub(crate) container: ChosenContainer,
}

/// What to do with themes.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum ThemeCommand {
    /// List the built-in themes and yours
    List(ShowProject),
    /// Write a starter theme file
    ///
    /// Writes .kinhin/videos/themes/NAME.yml. It extends the built-in theme and lists the values most people change, as
    /// comments with that theme's own values. Never overwrites.
    New {
        /// What the theme is called
        name: String,
        #[command(flatten)]
        project: Project,
        /// Built-in theme to start from
        #[arg(long, value_name = "THEME", default_value = "paper")]
        from: String,
    },
}

/// What to do with music.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum MusicCommand {
    /// Search openly licensed music
    ///
    /// Searches Openverse (Freesound, Wikimedia Commons and others) and the tracks built into the video image. No account is
    /// needed for 200 searches a day. The results are numbered for `add` and `preview`. Licenses are as declared by each
    /// source; you are responsible for how you use a track.
    Search(SearchMusic),
    /// Listen to a search result
    Preview {
        /// A number from the last search, a built-in name, or an Openverse id
        track: String,
    },
    /// Download a track into the repository and use it
    ///
    /// Saves the audio to .kinhin/videos/music/ with a .json file recording its source and license, then sets `music:` in the
    /// video's YAML config and keeps the rest of the file as it is. A built-in track is named in the config and downloads
    /// nothing.
    Add(AddMusic),
    /// Show the music each video uses
    List(ShowProject),
}

/// How free a track has to be.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct License {
    /// cc0 is CC0 and public domain. cc-by allows CC BY too, which asks for a credit
    #[arg(long, value_name = "LICENSE", value_parser = ["cc0", "cc-by"], default_value = "cc0")]
    license: String,
}

impl License {
    pub(crate) fn allows_attribution(&self) -> bool {
        self.license == "cc-by"
    }
}

/// Which music is looked for.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct SearchMusic {
    /// What it is like, such as calm piano
    #[arg(required = true)]
    pub(crate) words: Vec<String>,
    /// How many results, 1 to 50
    #[arg(long, value_name = "N", default_value = "10", value_parser = limit)]
    pub(crate) limit: usize,
    /// Shortest result in seconds. Shorter ones are mostly sound effects
    #[arg(long, value_name = "N", default_value = "20", value_parser = seconds)]
    pub(crate) min_seconds: Amount,
    /// Longest result in seconds
    #[arg(long, value_name = "N", value_parser = seconds)]
    pub(crate) max_seconds: Option<Amount>,
    #[command(flatten)]
    pub(crate) license: License,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// Which track is added, and to what.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct AddMusic {
    /// A number from the last search, a built-in name, or an Openverse id
    pub(crate) track: String,
    #[command(flatten)]
    pub(crate) project: Project,
    /// The video to edit, by default the only one
    #[arg(long, value_name = "NAME")]
    pub(crate) video: Option<String>,
    /// How loud it plays, 0 to 1.5. The video tool takes 0.35 without it
    #[arg(long, value_name = "V", value_parser = volume)]
    pub(crate) volume: Option<Amount>,
    #[command(flatten)]
    pub(crate) license: License,
    /// Only download it and print the music: block
    #[arg(long)]
    pub(crate) no_config: bool,
}

/// Which window is recorded.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct RecordWindow {
    /// The app or a title of a window
    #[arg(required_unless_present_any = ["window", "list_windows"])]
    pub(crate) window_of: Option<String>,
    /// Record this window id instead
    #[arg(long, value_name = "ID")]
    pub(crate) window: Option<u32>,
    /// How long to record, at most 600
    #[arg(long, value_name = "N", default_value = "10", value_parser = recorded_seconds)]
    pub(crate) seconds: Amount,
    /// Where to write the .mov, by default the app's name in the current folder
    #[arg(long, value_name = "PATH")]
    pub(crate) out: Option<PathBuf>,
    /// Also write where the pointer was and where it clicked, as JSON
    #[arg(long, value_name = "PATH")]
    pub(crate) pointer: Option<PathBuf>,
    /// List the windows that can be recorded, with their ids
    #[arg(long)]
    pub(crate) list_windows: bool,
    /// Machine-readable output on stdout
    #[arg(long)]
    pub(crate) json: bool,
}

/// A number that somebody typed. It is never NaN, so it is always equal to itself.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct Amount(pub(crate) f64);

impl Eq for Amount {}

fn amount(text: &str, is_right: impl Fn(f64) -> bool, takes: &'static str) -> Result<Amount, &'static str> {
    let number = text.parse().ok().filter(|number| is_right(*number));
    number.map(Amount).ok_or(takes)
}

fn seconds(text: &str) -> Result<Amount, &'static str> {
    let is_right = |number: f64| number >= 0.0 && number.is_finite();
    amount(text, is_right, "it takes a number of seconds")
}

fn recorded_seconds(text: &str) -> Result<Amount, &'static str> {
    let is_right = |number: f64| number > 0.0 && number <= 600.0;
    amount(text, is_right, "it takes a number from 1 to 600")
}

fn volume(text: &str) -> Result<Amount, &'static str> {
    let is_right = |number: f64| (0.0..=1.5).contains(&number);
    amount(text, is_right, "it takes a number from 0 to 1.5")
}

fn limit(text: &str) -> Result<usize, &'static str> {
    let number = text.parse().ok().filter(|number| (1..=50).contains(number));
    number.ok_or("it takes 1 to 50")
}
