//! The video suite: builds a small video as `kinhin video build` does, in a project that is only there for that.
//! `VideoBenchmark.swift`.

use std::collections::VecDeque;
use std::path::Path;

use kinhin_core::os::{FileKind, Os};
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_domain::RuntimeId;
use kinhin_domain::bench::{BenchmarkStep, BenchmarkSuiteResult};

use super::context::{Run, skipped, step, suite};
use super::{BenchError, on_disk};
use crate::video::{BuildOptions, Plan, Repository, VideoError, VideoEvent, VideoRuntime};

pub(super) const NAME: &str = "video";
const VIDEO: &str = "bench";
/// Three drawn scenes with a voice, so it needs no recordings.
const PROJECT: &str = include_str!("samples/video.json");
/// How many lines of a build are shown when it fails.
const LINES: usize = 6;
const MOST_DETAIL: usize = 2_000;

/// The last lines of a build.
#[derive(Default)]
struct Tail {
    lines: VecDeque<String>,
    open: String,
}

impl Tail {
    fn add(&mut self, event: VideoEvent<'_>) {
        let text = match event {
            VideoEvent::Note(line) => format!("{line}\n"),
            VideoEvent::Output(text) => text.to_owned(),
        };
        self.open += &text;
        while let Some((line, rest)) = self.open.split_once('\n') {
            self.lines.push_back(line.trim_end().to_owned());
            self.open = rest.to_owned();
            if self.lines.len() > LINES {
                self.lines.pop_front();
            }
        }
    }

    fn text(&self) -> String {
        let open = Some(&self.open).filter(|line| !line.is_empty());
        let lines: Vec<&str> = self.lines.iter().chain(open).map(String::as_str).collect();
        lines.join("\n")
    }
}

fn options(is_fast: bool) -> BuildOptions {
    BuildOptions {
        music: Some("off".to_owned()),
        fast: is_fast,
        ..BuildOptions::of(VIDEO)
    }
}

impl Run<'_> {
    pub(super) async fn video(&self, runtime: RuntimeId) -> Result<BenchmarkSuiteResult, BenchError> {
        // Nothing else is planned for this suite.
        let preferred = if runtime == RuntimeId::AppleContainer {
            VideoRuntime::AppleContainer
        } else {
            VideoRuntime::Docker
        };
        let repository = self.repository()?;
        let bench = self.bench;
        let image = &bench.video_image;
        let plan = bench
            .video
            .plan(&repository, options(true), Some(preferred), image, self.cancel);
        let plan = match plan.await {
            Ok(plan) => plan,
            Err(error) => {
                // Without a runtime nothing was measured, so nothing failed.
                self.go_on()?;
                return Ok(skipped(NAME, runtime, error.to_string()));
            }
        };
        let mut result = suite(NAME, runtime);
        result.platform = Some("linux".to_owned());
        result.notes.push(format!("image {}", plan.image()));
        let done = self.time_videos(&repository, plan, &mut result.steps).await;
        self.conclude(result, done)
    }

    /// A project with the one video.
    fn repository(&self) -> Result<Repository, BenchError> {
        let folder = self.scratch.join("video-repo");
        let repository = Repository::new(std::sync::Arc::clone(&self.bench.os), &folder);
        let (os, videos) = (&*self.bench.os, repository.videos_folder());
        let file = videos.join(format!("{VIDEO}.json"));
        let written =
            create_private_directory(os, &videos).and_then(|()| write_private_file(os, PROJECT.as_bytes(), &file));
        written.map_err(|error| BenchError::Disk {
            what: "the video to build",
            why: error.to_string(),
        })?;
        Ok(repository)
    }

    async fn time_videos(
        &self,
        repository: &Repository,
        plan: Plan,
        steps: &mut Vec<BenchmarkStep>,
    ) -> Result<(), BenchError> {
        steps.extend(self.pull(&plan).await?);
        for name in ["clean-build", "cached-build"] {
            steps.push(self.build(repository, &plan, name).await?);
        }
        if super::options::is_thorough(self.options) {
            // With the cache it would not be a whole build. If it stays, the build is only faster than it should be.
            let (os, cache) = (std::sync::Arc::clone(&self.bench.os), repository.cache_folder());
            on_disk(move || os.remove_dir_all(&cache)).await;
            let plan = plan.with(options(false));
            steps.push(self.build(repository, &plan, "full-build").await?);
        }
        Ok(())
    }

    /// Gets the image, if it is not there, so that the first build is not slower for it.
    async fn pull(&self, plan: &Plan) -> Result<Option<BenchmarkStep>, BenchError> {
        const STEP: &str = "image-pull";
        let video = &self.bench.video;
        let failed = |error: VideoError| BenchError::step(STEP, error.to_string());
        if video.has_image(plan, self.cancel).await.map_err(failed)? {
            return Ok(None);
        }
        self.progress.step(STEP);
        let mut ignore = |_: VideoEvent<'_>| {};
        let pulling = async { video.pull_image(plan, self.cancel, &mut ignore).await.map_err(failed) };
        let ((), took) = self.time(pulling).await?;
        Ok(Some(step(STEP, took)))
    }

    async fn build(&self, repository: &Repository, plan: &Plan, name: &str) -> Result<BenchmarkStep, BenchError> {
        self.progress.step(name);
        let mut tail = Tail::default();
        let mut on_event = |event: VideoEvent<'_>| tail.add(event);
        let building = async {
            let built = self
                .bench
                .video
                .build(repository, plan, self.cancel, &mut on_event)
                .await;
            built.map_err(|error| BenchError::step(name, error.to_string()))
        };
        let (code, took) = self.time(building).await?;
        if code != 0 {
            let detail = format!("the video build exited {code}\n{}", tail.text());
            let detail = self.bench.redactor.tail(detail.trim_end(), MOST_DETAIL);
            return Err(BenchError::step(name, detail));
        }
        let (os, output) = (std::sync::Arc::clone(&self.bench.os), repository.output_folder());
        let size = on_disk(move || size(&*os, &output)).await.filter(|size| *size > 0);
        Ok(BenchmarkStep {
            note: size.map(|size| format!("{} KB written", size / 1024)),
            ..step(name, took)
        })
    }
}

/// How many bytes the files below `folder` have. What cannot be read has none, as this is only a note.
fn size(os: &dyn Os, folder: &Path) -> u64 {
    let entries = os.read_dir(folder).unwrap_or_default();
    let sizes = entries.into_iter().map(|name| {
        let path = folder.join(name);
        let info = os.symlink_metadata(&path);
        if info.as_ref().is_ok_and(|info| info.kind == FileKind::Directory) {
            size(os, &path)
        } else {
            info.map_or(0, |info| info.size)
        }
    });
    sizes.sum()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_last_lines_of_a_build_are_kept() {
        let mut tail = Tail::default();
        tail.add(VideoEvent::Note("==> pulling"));
        assert_eq!(tail.text(), "==> pulling");
        tail.add(VideoEvent::Output("1\r\n2\n3\n4\n5\n6\n7"));
        assert_eq!(tail.text(), "1\n2\n3\n4\n5\n6\n7");
        tail.add(VideoEvent::Output(" and\n"));
        assert_eq!(tail.text(), "2\n3\n4\n5\n6\n7 and");
    }
}
