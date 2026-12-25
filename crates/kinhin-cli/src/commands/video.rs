//! `video`. `VideoCommand.swift` and those around it.

mod build;
mod music;
mod record;
mod theme;

use std::path::{Component, Path, PathBuf};
use std::sync::Arc;
use std::thread::available_parallelism;

use kinhin_core::os::SystemOs;
use kinhin_features::video::{
    CiSystem, FOLDER, IMAGE_VARIABLE, Repository, VideoError, VideoEvent, VideoRunner, video_image, write_pipeline,
    write_starter,
};
use serde::Serialize;
use tokio_util::sync::CancellationToken;

use super::VERSION;
use super::foreground::until_ended;
use crate::arguments::{BuildVideo, CheckVideo, ChosenCi, Ci, Project, ShowProject, StartVideo, VideoCommand};
use crate::failure::{CANCELLED, CONFIG, Failure, NEEDS_ATTENTION, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, command: Option<VideoCommand>, output: &mut Output) -> Result<u8, Failure> {
    // The only video is built when nobody says what to do.
    let command = command.unwrap_or_else(|| VideoCommand::Build(Box::<BuildVideo>::default()));
    match command {
        VideoCommand::Init(asked) => start(&machine, &asked, output),
        VideoCommand::List(asked) => Ok(list(&machine, &asked, output)),
        VideoCommand::Build(asked) => Box::pin(build::run(&machine, *asked, output)).await,
        VideoCommand::Validate(asked) => Box::pin(validate(&machine, &asked, output)).await,
        VideoCommand::Theme { command } => theme::run(&machine, &command, output),
        VideoCommand::Music { command } => Box::pin(music::run(&machine, command, output)).await,
        VideoCommand::Record(asked) => Err(record::refuse(&machine, &asked)),
    }
}

/// Which video is meant when there is none.
const NONE_YET: &str = "Create one with `kinhin video init`.";

/// Writes the files of a new video, of a pipeline, or of both.
fn start(machine: &Machine, asked: &StartVideo, output: &mut Output) -> Result<u8, Failure> {
    let repository = repository(machine, &asked.project);
    // `init --workflow` without a name adds only the pipeline.
    if asked.name.is_some() || !asked.workflow {
        let name = asked.name.as_deref().unwrap_or("launch");
        say_written(&repository, &write_starter(&repository, name).map_err(failure)?, output);
        output.print(&format!(
            "Next: edit it, then run `kinhin video build {}`.",
            shell_word(name)
        ));
    }
    if asked.workflow {
        let image = image(machine, asked.image.as_deref());
        let system = ci_system(asked.ci, &repository);
        let written = write_pipeline(&repository, system, asked.runs_on.as_deref(), &image).map_err(failure)?;
        say_written(&repository, &written.files, output);
        for note in written.notes {
            output.print(&note);
        }
    }
    Ok(0)
}

fn say_written(repository: &Repository, files: &[PathBuf], output: &mut Output) {
    for file in files {
        output.print(&format!("wrote {}", repository.relative(file)));
    }
}

#[derive(Serialize)]
struct ListDocument {
    directory: String,
    videos: Vec<String>,
}

fn list(machine: &Machine, asked: &ShowProject, output: &mut Output) -> u8 {
    let repository = repository(machine, &asked.project);
    let videos = repository.videos();
    if asked.json {
        let directory = repository.videos_folder().display().to_string();
        output.print_json(&ListDocument { directory, videos });
    } else if videos.is_empty() {
        output.print(&format!("no videos in {FOLDER}/. {NONE_YET}"));
    } else {
        for video in videos {
            output.print(&video);
        }
    }
    0
}

/// Checks a video, or each one, without drawing it.
async fn validate(machine: &Machine, asked: &CheckVideo, output: &mut Output) -> Result<u8, Failure> {
    let repository = repository(machine, &asked.project);
    let video = if asked.all {
        None
    } else {
        Some(which_video(&repository, asked.name.clone())?)
    };
    let ended = machine.listen_in_terminal()?;
    let cancel = CancellationToken::new();
    let image = image(machine, asked.container.image.as_deref());
    let mut screen = Screen::new(output);
    let mut on_event = |event: VideoEvent<'_>| screen.show(event);
    let runner = runner(machine);
    let (name, runtime) = (video.as_deref(), asked.container.runtime);
    let checking = runner.validate(&repository, name, runtime, &image, &cancel, &mut on_event);
    let code = until_ended(checking, ended, &cancel).await;
    screen.end();
    let refused = match code.map_err(failure)? {
        0 => {
            output.print(&video.map_or_else(
                || "Every video is ready to build.".to_owned(),
                |video| format!("Ready to build: `kinhin video build {}`.", shell_word(&video)),
            ));
            return Ok(0);
        }
        1 => Failure::new("a video has problems (listed above). Nothing was rendered.", CONFIG),
        // Docker could not start it: the image is from before there was a check.
        127 => Failure::new(
            "this video image predates 'kinhin video validate': use a newer --image, or update kinhin",
            RUNTIME,
        ),
        code => Failure::new(
            format!("the check could not run (exit {code}); the output above says why"),
            NEEDS_ATTENTION,
        ),
    };
    Err(refused)
}

fn repository(machine: &Machine, project: &Project) -> Repository {
    let folder = machine
        .working_directory
        .join(project.dir.as_deref().unwrap_or(Path::new("")));
    Repository::new(Arc::new(SystemOs), &plain(&folder))
}

/// `path`, a full one, without `..`, as it is shown and mounted.
fn plain(path: &Path) -> PathBuf {
    path.components().fold(PathBuf::new(), |mut plain, part| {
        match part {
            Component::ParentDir => {
                plain.pop();
            }
            part => plain.push(part),
        }
        plain
    })
}

/// The video that is meant: the one with the name, or the only one.
fn which_video(repository: &Repository, asked: Option<String>) -> Result<String, Failure> {
    if let Some(name) = asked {
        return Ok(name);
    }
    let all = repository.videos();
    let text = match &all[..] {
        [only] => return Ok(only.clone()),
        [] => format!("no videos in {FOLDER}/. {NONE_YET}"),
        several => format!(
            "which video? One of: {}. Run `kinhin video build <name>`.",
            several.join(", ")
        ),
    };
    Err(Failure::new(text, USAGE))
}

fn ci_system(asked: ChosenCi, repository: &Repository) -> CiSystem {
    match asked.ci {
        Some(Ci::System(system)) => system,
        Some(Ci::Auto) | None => CiSystem::detect(repository),
    }
}

fn image(machine: &Machine, chosen: Option<&str>) -> String {
    video_image(chosen, text(machine, IMAGE_VARIABLE).as_deref(), VERSION)
}

fn text(machine: &Machine, variable: &str) -> Option<String> {
    Some(machine.variable(variable)?.to_string_lossy().into_owned())
}

fn runner(machine: &Machine) -> VideoRunner {
    VideoRunner {
        commands: Arc::clone(&machine.runner),
        find: Arc::clone(&machine.tools.find),
        cpus: available_parallelism().map_or(1, Into::into),
    }
}

fn failure(error: VideoError) -> Failure {
    let code = if error.is_usage() { USAGE } else { RUNTIME };
    match error {
        VideoError::Cancelled => Failure::new("cancelled", CANCELLED),
        error => Failure::new(error.to_string(), code),
    }
}

/// `value` as one word of a command that somebody runs because we printed it. The name of a file comes from the repository, so
/// `a$(b)` as it is would run `b`. `ShellWord.swift`
pub(super) fn shell_word(value: &str) -> String {
    let is_plain = |letter: char| letter.is_ascii_alphanumeric() || "_-./@:+,".contains(letter);
    if !value.is_empty() && value.chars().all(is_plain) {
        value.to_owned()
    } else {
        format!("'{}'", value.replace('\'', r"'\''"))
    }
}

/// Shows what a tool writes, and what happens in between.
struct Screen<'a> {
    output: &'a mut Output,
    /// What the tool wrote last has no line break at its end.
    is_mid_line: bool,
}

impl<'a> Screen<'a> {
    fn new(output: &'a mut Output) -> Self {
        Self {
            output,
            is_mid_line: false,
        }
    }

    fn show(&mut self, event: VideoEvent<'_>) {
        match event {
            VideoEvent::Output("") => {}
            VideoEvent::Output(text) => {
                self.output.print_task_text(text);
                self.is_mid_line = !text.ends_with('\n');
            }
            VideoEvent::Note(line) => {
                self.end();
                self.output.note(line);
            }
        }
    }

    /// Ends the text of the tool, so that what comes next has a line of its own.
    fn end(&mut self) {
        self.output.end_task_text();
        if self.is_mid_line {
            self.output.print("");
            self.is_mid_line = false;
        }
    }
}
