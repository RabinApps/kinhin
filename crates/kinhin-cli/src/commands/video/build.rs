//! `video build`, here or on a runner.

use std::sync::Arc;
use std::time::Duration;

use kinhin_features::video::{
    BuildOptions, Changes, CiSystem, FleetBuild, Plan, Repository, Snapshot, VideoError, VideoEvent, VideoRunner,
    WORKFLOW_PATH, WatchPace, manual_run_hint, wait_for_change,
};
use tokio_util::sync::CancellationToken;

use super::{Screen, ci_system, failure, image, repository, runner, which_video};
use crate::arguments::{BuildVideo, Look};
use crate::commands::foreground::until_ended;
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

/// Between two looks for the run at GitHub.
const PAUSE: Duration = Duration::from_secs(3);
/// How many of the files that changed are named.
const MOST_NAMED: usize = 3;

pub(super) async fn run(machine: &Machine, asked: BuildVideo, output: &mut Output) -> Result<u8, Failure> {
    let repository = repository(machine, &asked.project);
    let options = options(which_video(&repository, asked.name.clone())?, &asked);
    let ended = machine.listen_in_terminal()?;
    let cancel = CancellationToken::new();
    if asked.on_fleet {
        let building = on_fleet(machine, &repository, &options, &asked, &cancel, output);
        return until_ended(building, ended, &cancel).await;
    }
    let image = image(machine, asked.container.image.as_deref());
    let work = async {
        let runner = runner(machine);
        let planning = runner.plan(&repository, options, asked.container.runtime, &image, &cancel);
        let plan = planning.await.map_err(failure)?;
        output.note(&plan.to_string());
        let kitchen = Kitchen {
            machine,
            runner,
            repository: &repository,
            plan,
            cancel: &cancel,
        };
        if asked.watch {
            return Ok(kitchen.watch(output).await);
        }
        if kitchen.build(output).await.map_err(failure)? {
            Ok(0)
        } else {
            let text = "the video build failed; the log above says why";
            Err(Failure::new(text, NEEDS_ATTENTION))
        }
    };
    until_ended(work, ended, &cancel).await
}

fn options(video: String, asked: &BuildVideo) -> BuildOptions {
    let Look {
        theme,
        format,
        captions,
        caption_style,
        music,
        quality,
        fps,
    } = asked.look.clone();
    BuildOptions {
        video,
        theme,
        format,
        captions,
        caption_style,
        music,
        quality,
        fps,
        scenes: asked.scene.clone(),
        fast: asked.fast,
    }
}

/// Builds one video here, once or whenever its files change.
struct Kitchen<'a> {
    machine: &'a Machine,
    runner: VideoRunner,
    repository: &'a Repository,
    plan: Plan,
    cancel: &'a CancellationToken,
}

impl Kitchen<'_> {
    /// Whether the tool made it. If not, it said why.
    async fn build(&self, output: &mut Output) -> Result<bool, VideoError> {
        let started = self.machine.clock.elapsed();
        let mut screen = Screen::new(output);
        let mut on_event = |event: VideoEvent<'_>| screen.show(event);
        let building = self
            .runner
            .build(self.repository, &self.plan, self.cancel, &mut on_event);
        let code = building.await;
        screen.end();
        let is_done = code? == 0;
        if is_done {
            let took = self.machine.clock.elapsed().saturating_sub(started).as_secs();
            output.print(&format!("Done in {took}s. {}", place(self.repository)));
        }
        Ok(is_done)
    }

    /// Builds it again after each change until somebody ends it, which is no failure then.
    async fn watch(&self, output: &mut Output) -> u8 {
        const AGAIN: &str = "fix it and save to try again";
        let mut seen = Snapshot::of(self.repository);
        loop {
            match self.build(output).await {
                Ok(true) => {}
                Ok(false) => output.note(&format!("the video build failed; {AGAIN}")),
                Err(VideoError::Cancelled) => return 0,
                Err(error) => output.note(&format!("{error}; {AGAIN}")),
            }
            let folder = self.repository.relative(&self.repository.videos_folder());
            output.note(&format!("==> watching {folder} for changes (Ctrl-C to stop)"));
            let changes = wait_for_change(self.repository, &seen, WatchPace::default(), self.cancel);
            let Some(Changes { snapshot, paths }) = changes.await else {
                return 0;
            };
            seen = snapshot;
            let named: Vec<_> = paths.iter().take(MOST_NAMED).map(String::as_str).collect();
            let more = if paths.len() > MOST_NAMED { ", ..." } else { "" };
            output.note(&format!("==> changed: {}{more}", named.join(", ")));
        }
    }
}

fn place(repository: &Repository) -> String {
    let folder = repository.relative(&repository.latest_output());
    format!("The video is in {folder}/")
}

/// Has a runner build it from what was pushed.
async fn on_fleet(
    machine: &Machine,
    repository: &Repository,
    options: &BuildOptions,
    asked: &BuildVideo,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Failure> {
    repository.require_video(&options.video).map_err(failure)?;
    // A workflow for videos at GitHub settles it, whatever else the repository uses.
    let has_workflow = WORKFLOW_PATH
        .split('/')
        .fold(repository.folder().to_owned(), |path, part| path.join(part))
        .is_file();
    let system = if asked.ci.ci.is_none() && has_workflow {
        CiSystem::Github
    } else {
        ci_system(asked.ci, repository)
    };
    if system != CiSystem::Github {
        return Err(Failure::new(manual_run_hint(system), RUNTIME));
    }
    let fleet = FleetBuild {
        commands: Arc::clone(&machine.runner),
        find: Arc::clone(&machine.tools.find),
        pause: PAUSE,
    };
    let mut screen = Screen::new(output);
    let mut on_event = |event: VideoEvent<'_>| screen.show(event);
    let (branch, now) = (asked.branch.as_deref(), machine.clock.wall());
    let built = fleet
        .build(repository, options, branch, now, cancel, &mut on_event)
        .await;
    screen.end();
    built.map_err(failure)?;
    output.print(&format!("Done. {}", place(repository)));
    Ok(0)
}
