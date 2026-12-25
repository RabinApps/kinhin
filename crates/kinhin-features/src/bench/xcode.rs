//! The Xcode suite: builds a generated Swift package in a macOS guest, or a copy of a project. `XcodeBenchmark.swift`.

use std::io;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use kinhin_config::ToolchainPlatform;
use kinhin_core::command::{Command, CommandError};
use kinhin_core::state_file::read_bounded;
use kinhin_domain::bench::{BenchmarkStep, BenchmarkSuiteResult};

use super::context::{Run, SHORT, Timed, USUAL, skipped, suite};
use super::options::{MOST_PROJECT_MB, project_folder};
use super::place::Guest;
use super::{BenchError, on_disk, scripts};

const NAME: &str = "xcode";
const BUILD: Duration = Duration::from_hours(1);
const PROJECT_BUILD: Duration = Duration::from_hours(2);
const COPY: Duration = Duration::from_mins(30);
/// What a build makes itself, or does not need.
const NOT_COPIED: [&str; 4] = [".git", ".build", "DerivedData", "node_modules"];

impl Run<'_> {
    pub(super) async fn xcode(&self, guest: &Guest) -> Result<BenchmarkSuiteResult, BenchError> {
        let platform = Some(guest.platform_name().to_owned());
        let left_out = |why: &str| {
            Ok(BenchmarkSuiteResult {
                platform: platform.clone(),
                ..skipped(NAME, guest.runtime, why)
            })
        };
        if guest.platform != ToolchainPlatform::MacOs {
            return left_out("Xcode needs a macOS guest");
        }
        let version = self.run(guest, scripts::XCODE_VERSION, SHORT).await?;
        if !version.succeeded() {
            return left_out("xcodebuild is not in the guest — bake Xcode into the image");
        }
        let mut result = suite(NAME, guest.runtime);
        result.platform.clone_from(&platform);
        result.notes.extend(version.output_lines().next().map(str::to_owned));
        let done = match &self.options.project_path {
            Some(path) => self.time_project(guest, path, &mut result.steps).await,
            None => self.time_generated(guest, &mut result.steps).await,
        };
        self.conclude(result, done)
    }

    async fn time_generated(&self, guest: &Guest, steps: &mut Vec<BenchmarkStep>) -> Result<(), BenchError> {
        let clean = Timed::new("clean-build", scripts::xcode_build(false)).within(BUILD);
        let clean = clean.after(scripts::xcode_setup(self.profile.xcode_files));
        steps.push(self.step(guest, clean).await?);
        let again = Timed::new("incremental-build", scripts::xcode_build(true)).within(BUILD);
        steps.push(self.step(guest, again).await?);
        self.clean(guest, "rm -rf xcodepkg dd").await;
        Ok(())
    }

    async fn time_project(&self, guest: &Guest, path: &str, steps: &mut Vec<BenchmarkStep>) -> Result<(), BenchError> {
        let folder = project_folder(path, &*self.bench.os, &self.bench.home)?;
        let archive = self.archive(&folder).await?;
        // It has at most `MOST_PROJECT_MB`.
        let size = u32::try_from(archive.len()).map(f64::from).unwrap_or_default();
        let copy = Timed::new("project-copy", scripts::project_upload(&archive));
        steps.push(self.step(guest, copy.moving(size).within(COPY)).await?);
        let clean = Timed::new("clean-build", scripts::project_build(false)).within(PROJECT_BUILD);
        let clean = self.step(guest, clean).await?;
        let has_scheme = clean.skipped != Some(true);
        steps.push(clean);
        if has_scheme {
            let again = Timed::new("incremental-build", scripts::project_build(true)).within(PROJECT_BUILD);
            steps.push(self.step(guest, again).await?);
        }
        self.clean(guest, "rm -rf project dd").await;
        Ok(())
    }

    /// The files of `folder` as one archive of `tar`, with relative names only.
    async fn archive(&self, folder: &Path) -> Result<Vec<u8>, BenchError> {
        const STEP: &str = "project-copy";
        let failed = |why: String| BenchError::step(STEP, why);
        let file = self.scratch.join("project.tar");
        let mut words: Vec<String> = Vec::new();
        for name in NOT_COPIED {
            words.extend(["--exclude".to_owned(), name.to_owned()]);
        }
        let (from, to) = (folder.to_string_lossy(), file.to_string_lossy());
        words.extend(["-C", &from, "-cf", &to, "."].map(str::to_owned));
        let command = Command {
            timeout: USUAL,
            ..Command::new("/usr/bin/tar", words)
        };
        let result = match self.bench.video.commands.run(&command, self.cancel).await {
            Err(CommandError::Cancelled) => return Err(BenchError::Cancelled),
            result => result.map_err(|error| failed(error.to_string()))?,
        };
        if !result.succeeded() {
            return Err(failed(self.detail(&result)));
        }
        let size = self.bench.os.metadata(&file).map(|info| info.size).unwrap_or_default();
        let megabytes = size / (1024 * 1024);
        if size > MOST_PROJECT_MB * 1024 * 1024 {
            return Err(BenchError::Invalid(format!(
                "--project is {megabytes} MB after excluding .git, .build and node_modules; the cap is \
                 {MOST_PROJECT_MB} MB"
            )));
        }
        let os = Arc::clone(&self.bench.os);
        let read = on_disk(move || read_bounded(&*os, &file, MOST_PROJECT_MB * 1024 * 1024)).await;
        // There is no answer only when the process ends.
        let read = read.unwrap_or(Err(io::Error::from(io::ErrorKind::Interrupted).into()));
        read.map_err(|error| failed(error.to_string()))
    }
}
