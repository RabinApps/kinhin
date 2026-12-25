//! The build of a video, as `kinhin video build` does it. The container only reads the project, and writes in its folder for
//! videos.

use std::sync::Arc;

use kinhin_core::clock::Clock;
use kinhin_features::video::{BuildOptions, Plan, Repository, VideoError, VideoEvent, VideoRunner};
use tokio_util::sync::CancellationToken;

use super::output::OutputWriter;
use super::{Halt, JobOutput};
use crate::{Refusal, Workshop};

/// A video that can be built, as far as one can tell without its container.
pub(super) struct VideoBuild {
    clock: Arc<dyn Clock>,
    runner: VideoRunner,
    repository: Repository,
    plan: Plan,
}

impl VideoBuild {
    /// Looks at the video and finds what runs its container.
    ///
    /// # Errors
    ///
    /// When there is no such video, its folder is none that a client may use, or nothing here runs containers.
    pub(super) async fn plan(workshop: &Workshop, path: String, options: BuildOptions) -> Result<Self, Refusal> {
        let looked = workshop.away(move |workshop| {
            let repository = workshop.video_project(&path)?;
            repository.require_video(&options.video)?;
            Ok((repository, workshop.video_runner(), workshop.video_image(), options))
        });
        let (repository, runner, image, options) = looked.await.flatten()?;
        // Who asked waits no longer than a call may take, and the questions have limits of their own.
        let never = CancellationToken::new();
        let plan = runner.plan(&repository, options, None, &image, &never).await?;
        Ok(Self {
            clock: Arc::clone(&workshop.clock),
            runner,
            repository,
            plan,
        })
    }

    pub(super) async fn carry_out(&self, output: &JobOutput, cancel: &CancellationToken) -> Result<(), Halt> {
        let started = self.clock.elapsed();
        output.say(&self.plan.to_string());
        let mut progress = Progress { output, tool: None };
        let mut on_event = |event: VideoEvent<'_>| progress.take(event);
        let ended = self
            .runner
            .build(&self.repository, &self.plan, cancel, &mut on_event)
            .await;
        progress.end_tool();
        let problem = match ended {
            Ok(0) => {
                let took = self.clock.elapsed().saturating_sub(started).as_secs();
                let folder = self.repository.relative(&self.repository.latest_output());
                output.say(&format!("Done in {took}s. The video is in {folder}/"));
                return Ok(());
            }
            Ok(_) => "the video build failed; its output says why".to_owned(),
            Err(VideoError::Cancelled) => return Err(Halt::Cancelled),
            Err(error) => error.to_string(),
        };
        Err(Halt::Failed { problem, command: None })
    }
}

/// Shows what the tool writes and what happens in between.
struct Progress<'a> {
    output: &'a JobOutput,
    /// Takes the output of the tool that runs.
    tool: Option<OutputWriter<'a>>,
}

impl Progress<'_> {
    fn take(&mut self, event: VideoEvent<'_>) {
        match event {
            VideoEvent::Output(text) => {
                let output = self.output;
                self.tool.get_or_insert_with(|| OutputWriter::new(output)).append(text);
            }
            VideoEvent::Note(line) => {
                self.end_tool();
                self.output.say(line);
            }
        }
    }

    fn end_tool(&mut self) {
        if let Some(tool) = self.tool.take() {
            tool.finish();
        }
    }
}
