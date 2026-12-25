//! Builds or checks a video in a container: finds what runs one, gets the image, and shows what the tool says.
//! `VideoRunner.swift`.

use std::fmt;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner, TIMED_OUT};
use kinhin_domain::ShellResult;
use tokio_util::sync::CancellationToken;

use super::plan::{Container, Engine, Mounts, require_image};
use super::{BuildOptions, Repository, VideoError, VideoRuntime};
use crate::tasks::random_id;

/// How long a question to a runtime may take.
const PROBE_TIME: Duration = Duration::from_secs(20);
const INSPECT_TIME: Duration = Duration::from_secs(30);
/// The image has more than a gigabyte.
const PULL_TIME: Duration = Duration::from_hours(3);
/// Nobody waits that long for a video: it hangs.
const BUILD_TIME: Duration = Duration::from_hours(12);
/// How much of the end of what a tool says is kept. All of it was shown.
const KEPT_OUTPUT: usize = 64 * 1024;
/// Neither a fleet nor the tasks take a container with such a name for one of theirs.
const CONTAINER_PREFIX: &str = "kinvideo-";

/// Finds the program with a name.
pub type FindTool = Arc<dyn Fn(&str) -> Option<PathBuf> + Send + Sync>;

/// Something to show while it goes on.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VideoEvent<'a> {
    /// A line about what happens next.
    Note(&'a str),
    /// What a tool writes, in pieces.
    Output(&'a str),
}

/// Takes what happens.
pub type OnVideoEvent<'a> = dyn FnMut(VideoEvent<'_>) + Send + 'a;

/// A build that can start.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Plan {
    engine: Engine,
    image: String,
    options: BuildOptions,
    mounts: Mounts,
}

impl Plan {
    /// The image that it runs in.
    #[must_use]
    pub fn image(&self) -> &str {
        &self.image
    }

    /// The same with other options.
    #[must_use]
    pub fn with(self, options: BuildOptions) -> Self {
        Self { options, ..self }
    }
}

impl fmt::Display for Plan {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let (video, runtime) = (&self.options.video, self.engine.runtime.name());
        write!(formatter, "==> {video}: {runtime}, image {}", self.image)
    }
}

/// Runs the video image.
#[derive(Clone)]
pub struct VideoRunner {
    /// Runs commands.
    pub commands: Arc<dyn CommandRunner>,
    /// Finds the runtimes.
    pub find: FindTool,
    /// How many processors this machine has.
    pub cpus: usize,
}

impl VideoRunner {
    /// Looks at everything that can be known to be wrong before a build.
    ///
    /// # Errors
    ///
    /// When there is no such video, or nothing to build it with.
    pub async fn plan(
        &self,
        repository: &Repository,
        options: BuildOptions,
        runtime: Option<VideoRuntime>,
        image: &str,
        cancel: &CancellationToken,
    ) -> Result<Plan, VideoError> {
        let mounts = Mounts::of(repository)?;
        repository.require_video(&options.video)?;
        require_image(image)?;
        let engine = self.engine(runtime, cancel).await?;
        Ok(Plan {
            mounts,
            engine,
            image: image.to_owned(),
            options,
        })
    }

    /// Builds the video, and returns the exit code of the tool in the image. Its output is in
    /// [`Repository::output_folder`] when that is 0. A build that is cancelled leaves no container.
    ///
    /// # Errors
    ///
    /// When it did not run to its end.
    pub async fn build(
        &self,
        repository: &Repository,
        plan: &Plan,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<i32, VideoError> {
        let Plan {
            engine,
            image,
            options,
            mounts,
        } = plan;
        for folder in [repository.output_folder(), repository.cache_folder()] {
            repository.make_folder(&folder)?;
        }
        self.require_image(engine, image, cancel, on_event).await?;
        let name = container_name(repository)?;
        let words = self.container(engine, &name, image).build(mounts, options);
        self.contain(engine, &name, words, cancel, on_event).await
    }

    /// Checks `video`, or all of them, without drawing anything. Returns the exit code of the tool in the image: 0 when
    /// they can be built, 1 when something is wrong with one, 127 when the image is too old to know.
    ///
    /// # Errors
    ///
    /// When it did not run to its end.
    pub async fn validate(
        &self,
        repository: &Repository,
        video: Option<&str>,
        runtime: Option<VideoRuntime>,
        image: &str,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<i32, VideoError> {
        let mounts = Mounts::of(repository)?;
        match video {
            Some(video) => drop(repository.require_video(video)?),
            None => repository.require_videos()?,
        }
        require_image(image)?;
        let name = container_name(repository)?;
        let engine = self.engine(runtime, cancel).await?;
        let words = self.container(&engine, &name, image).check(&mounts, video);
        self.require_image(&engine, image, cancel, on_event).await?;
        self.contain(&engine, &name, words, cancel, on_event).await
    }

    /// Whether the image is on this machine. One that nobody can ask for is not.
    ///
    /// # Errors
    ///
    /// When it is cancelled.
    pub async fn has_image(&self, plan: &Plan, cancel: &CancellationToken) -> Result<bool, VideoError> {
        self.finds(&plan.engine, &plan.image, cancel).await
    }

    /// Gets the image, whether it is here or not.
    ///
    /// # Errors
    ///
    /// When it cannot be had.
    pub async fn pull_image(
        &self,
        plan: &Plan,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<(), VideoError> {
        self.pull(&plan.engine, &plan.image, cancel, on_event).await
    }

    const fn container<'a>(&self, engine: &Engine, name: &'a str, image: &'a str) -> Container<'a> {
        Container {
            runtime: engine.runtime,
            name,
            image,
            cpus: self.cpus,
        }
    }

    /// `wanted`, which then has to work, or else Apple's `container` when its service runs, or Docker when that does.
    async fn engine(&self, wanted: Option<VideoRuntime>, cancel: &CancellationToken) -> Result<Engine, VideoError> {
        let all = [VideoRuntime::AppleContainer, VideoRuntime::Docker];
        let mut problems = Vec::new();
        for runtime in all
            .into_iter()
            .filter(|runtime| wanted.is_none_or(|wanted| wanted == *runtime))
        {
            let Some(program) = (self.find)(runtime.name()) else {
                problems.push(format!("{} is not installed", runtime.name()));
                continue;
            };
            let engine = Engine { runtime, program };
            if self.agrees(&engine, runtime.probe(), PROBE_TIME, cancel).await? {
                return Ok(engine);
            }
            problems.push(runtime.is_down().to_owned());
        }
        Err(wanted.map_or(VideoError::NoRuntime, |wanted| {
            let (name, problems) = (wanted.name(), problems.join("; "));
            VideoError::Unavailable(format!("{name} is not usable: {problems}"))
        }))
    }

    /// Whether a command succeeds. One that does not even start says no as well.
    async fn agrees(
        &self,
        engine: &Engine,
        words: &[&str],
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<bool, VideoError> {
        let command = Command {
            timeout,
            ..Command::new(&engine.program, words.iter().copied())
        };
        match self.commands.run(&command, cancel).await {
            Err(CommandError::Cancelled) => Err(VideoError::Cancelled),
            result => Ok(result.is_ok_and(|result| result.succeeded())),
        }
    }

    /// Gets the image, if it is not here yet.
    async fn require_image(
        &self,
        engine: &Engine,
        image: &str,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<(), VideoError> {
        if self.finds(engine, image, cancel).await? {
            return Ok(());
        }
        self.pull(engine, image, cancel, on_event).await
    }

    async fn finds(&self, engine: &Engine, image: &str, cancel: &CancellationToken) -> Result<bool, VideoError> {
        let inspect = ["image", "inspect", image];
        self.agrees(engine, &inspect, INSPECT_TIME, cancel).await
    }

    async fn pull(
        &self,
        engine: &Engine,
        image: &str,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<(), VideoError> {
        on_event(VideoEvent::Note(&format!("==> pulling {image} (first build only)")));
        let pull = ["image", "pull", image].map(str::to_owned).to_vec();
        let refused = |why: String| VideoError::NoImage(image.to_owned(), why);
        match self.show(engine, pull, PULL_TIME, cancel, on_event).await {
            Ok(result) if result.succeeded() => Ok(()),
            Ok(result) => Err(refused(format!("pull exited {}", result.exit_code))),
            Err(CommandError::Cancelled) => Err(VideoError::Cancelled),
            Err(error) => Err(refused(error.to_string())),
        }
    }

    /// Runs a container to its end, and takes it away when it does not get there.
    async fn contain(
        &self,
        engine: &Engine,
        name: &str,
        words: Vec<String>,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<i32, VideoError> {
        let ended = self.show(engine, words, BUILD_TIME, cancel, on_event).await;
        let ran_on = match &ended {
            Ok(result) => result.exit_code == TIMED_OUT,
            Err(error) => !matches!(error, CommandError::Launch { .. }),
        };
        if ran_on {
            // Only the program that waits for the container was stopped, not what is in it.
            let removal = Command::new(&engine.program, engine.runtime.removal(name));
            let removed = self.commands.run(&removal, &CancellationToken::new()).await;
            if !removed.is_ok_and(|result| result.succeeded()) {
                on_event(VideoEvent::Note(&format!("the container {name} may still be there")));
            }
        }
        ended.map(|result| result.exit_code).map_err(|error| match error {
            CommandError::Cancelled => VideoError::Cancelled,
            error => VideoError::NotStarted(error.to_string()),
        })
    }

    async fn show(
        &self,
        engine: &Engine,
        words: Vec<String>,
        timeout: Duration,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<ShellResult, CommandError> {
        let command = Command {
            timeout,
            retained_output: Some(KEPT_OUTPUT),
            streams_errors: true,
            ..Command::new(&engine.program, words)
        };
        let mut on_text = |text: &str| on_event(VideoEvent::Output(text));
        self.commands.stream(&command, cancel, &mut on_text).await
    }
}

fn container_name(repository: &Repository) -> Result<String, VideoError> {
    let id = random_id(&*repository.os, 8);
    id.map(|id| format!("{CONTAINER_PREFIX}{id}"))
        .map_err(|error| VideoError::NotStarted(error.to_string()))
}

#[cfg(test)]
mod tests {
    use std::io;

    use async_trait::async_trait;
    use kinhin_core::command::OnText;
    use kinhin_testkit::command::{FakeRunner, Reply};
    use kinhin_testkit::os::Call;

    use super::super::projects::tests::Rig;
    use super::*;

    struct Bench {
        rig: Rig,
        commands: Arc<FakeRunner>,
        cancel: CancellationToken,
        shown: Vec<String>,
    }

    fn show(shown: &mut Vec<String>) -> impl FnMut(VideoEvent<'_>) + Send {
        |event| shown.push(format!("{event:?}"))
    }

    impl Bench {
        fn new() -> Self {
            let rig = Rig::new();
            rig.write(".kinhin/videos/launch.yml", "name: x\n");
            Self {
                rig,
                commands: Arc::new(FakeRunner::new()),
                cancel: CancellationToken::new(),
                shown: Vec::new(),
            }
        }

        fn runner(&self, installed: &'static [&'static str]) -> VideoRunner {
            VideoRunner {
                commands: self.commands.clone(),
                find: Arc::new(|name| installed.contains(&name).then(|| PathBuf::from("/bin").join(name))),
                cpus: 8,
            }
        }

        async fn plan(&self, video: &str, runtime: Option<VideoRuntime>) -> Result<Plan, VideoError> {
            let (runner, options) = (self.runner(&["container", "docker"]), BuildOptions::of(video));
            let repository = &self.rig.repository;
            runner.plan(repository, options, runtime, "img:1", &self.cancel).await
        }

        async fn build(&mut self) -> Result<i32, VideoError> {
            let plan = self.plan("launch", Some(VideoRuntime::Docker)).await?;
            let runner = self.runner(&["docker"]);
            let mut on_event = show(&mut self.shown);
            runner
                .build(&self.rig.repository, &plan, &self.cancel, &mut on_event)
                .await
        }

        async fn validate(&mut self, video: Option<&str>) -> Result<i32, VideoError> {
            let runner = self.runner(&["docker"]);
            let mut on_event = show(&mut self.shown);
            let (repository, docker) = (&self.rig.repository, Some(VideoRuntime::Docker));
            runner
                .validate(repository, video, docker, "img:1", &self.cancel, &mut on_event)
                .await
        }

        /// The first two arguments of each command.
        fn commands(&self) -> Vec<String> {
            let calls = self.commands.calls();
            calls.iter().map(|call| call[1..3].join(" ")).collect()
        }
    }

    /// `VideoTests.testRuntimeDetectionPrefersAppleContainerThenDocker`
    #[tokio::test]
    async fn apples_containers_come_first_when_they_work() {
        let bench = Bench::new();
        let plan = bench.plan("launch", None).await.unwrap();
        assert_eq!(plan.to_string(), "==> launch: container, image img:1");
        bench.commands.on("system", [Reply::Missing]);
        let plan = bench.plan("launch", None).await.unwrap();
        assert_eq!(plan.to_string(), "==> launch: docker, image img:1");
    }

    /// `VideoTests.testNoRuntimeAndAForcedUnusableRuntimeAreExplained`
    #[tokio::test]
    async fn without_a_runtime_it_says_what_is_missing() {
        let bench = Bench::new();
        let none = bench.runner(&[]);
        assert_eq!(none.engine(None, &bench.cancel).await, Err(VideoError::NoRuntime));
        let docker = none.engine(Some(VideoRuntime::Docker), &bench.cancel).await;
        let text = "docker is not usable: docker is not installed";
        assert_eq!(docker.unwrap_err().to_string(), text);
        bench.commands.on("status", [Reply::fails(1, "")]);
        let apple = bench.plan("launch", Some(VideoRuntime::AppleContainer)).await;
        let text = "container is not usable: the container system service is not running (container system start)";
        assert_eq!(apple.unwrap_err().to_string(), text);
        let mut bench = Bench::new();
        bench.commands.on("info", [Reply::fails(1, "")]);
        let docker = bench.validate(None).await.unwrap_err().to_string();
        assert_eq!(docker, "docker is not usable: the Docker daemon is not running");
    }

    /// `VideoTests.testPlanNamesTheProblemsBeforeAnythingRuns`
    #[tokio::test]
    async fn what_is_wrong_is_said_before_anything_runs() {
        let mut bench = Bench::new();
        let unknown = VideoError::UnknownVideo("nope".to_owned(), vec!["launch".to_owned()]);
        assert_eq!(bench.plan("nope", None).await.unwrap_err(), unknown);
        assert_eq!(bench.validate(Some("nope")).await.unwrap_err(), unknown);
        let (runner, options) = (bench.runner(&["docker"]), BuildOptions::of("launch"));
        let odd = runner.plan(&bench.rig.repository, options, None, "-v", &bench.cancel);
        assert!(odd.await.is_err());
        let mut shown = Vec::new();
        let mut on_event = show(&mut shown);
        let odd = runner.validate(&bench.rig.repository, None, None, "-v", &bench.cancel, &mut on_event);
        assert!(odd.await.is_err());
        std::fs::remove_dir_all(bench.rig.repository.videos_folder()).unwrap();
        let folder = bench.rig.repository.folder().display().to_string();
        assert_eq!(bench.validate(None).await, Err(VideoError::NoVideosFolder(folder)));
        assert!(bench.commands.calls().is_empty());
    }

    /// `VideoTests.testARepositoryPathWithAColonIsRefusedBeforeAnythingRuns`
    #[tokio::test]
    async fn a_folder_with_a_colon_is_refused_before_anything_runs() {
        let mut bench = Bench::new();
        // Windows cannot make such a folder, and takes one letter before a colon for a drive.
        let folder = bench.rig.repository.folder().join("ab:c");
        bench.rig.repository = Repository::new(Arc::clone(&bench.rig.repository.os), &folder);
        let refused = VideoError::UnmountablePath(folder.display().to_string());
        assert_eq!(bench.plan("launch", None).await.unwrap_err(), refused);
        assert_eq!(bench.validate(None).await.unwrap_err(), refused);
        assert!(bench.commands.calls().is_empty());
    }

    /// `VideoTests.testABuildSkipsThePullWhenTheImageIsPresentAndCreatesTheOutputFolders`
    #[tokio::test]
    async fn an_image_that_is_here_is_used_as_it_is() {
        let mut bench = Bench::new();
        bench.commands.on("run", [Reply::says("scene 1\n")]);
        assert_eq!(bench.build().await, Ok(0));
        assert_eq!(bench.commands(), ["info --format", "image inspect", "run --rm"]);
        assert_eq!(bench.shown, [r#"Output("scene 1\n")"#]);
        let repository = &bench.rig.repository;
        assert!(repository.output_folder().is_dir() && repository.cache_folder().is_dir());
        let name = &bench.commands.calls()[2][4];
        assert!(name.starts_with("kinvideo-") && name.len() == 25, "{name}");
    }

    /// `VideoTests.testABuildPullsAMissingImageFirstAndReturnsThePipelinesExitCode`
    #[tokio::test]
    async fn a_missing_image_is_pulled_once() {
        let mut bench = Bench::new();
        bench.commands.on("inspect", [Reply::fails(1, "")]);
        bench.commands.on("run", [Reply::fails(3, "")]);
        assert_eq!(bench.build().await, Ok(3));
        assert_eq!(
            bench.commands(),
            ["info --format", "image inspect", "image pull", "run --rm"]
        );
        assert_eq!(bench.shown[0], r#"Note("==> pulling img:1 (first build only)")"#);
    }

    /// `VideoTests.testAFailedPullStopsTheBuildWithAHelpfulMessage` and
    /// `testAPullCancelledMidwayIsReportedAsCancelledNotAsAMissingImage`
    #[tokio::test]
    async fn without_the_image_nothing_is_built() {
        for (reply, expected) in [
            (
                Reply::fails(1, ""),
                "could not get the video image img:1: pull exited 1. ",
            ),
            (
                Reply::Missing,
                "could not get the video image img:1: Failed to launch process",
            ),
        ] {
            let mut bench = Bench::new();
            bench.commands.on("inspect", [Reply::fails(1, "")]);
            bench.commands.on("pull", [reply]);
            let refused = bench.build().await.unwrap_err().to_string();
            assert!(refused.starts_with(expected), "{refused}");
            let refused = bench.validate(None).await.unwrap_err().to_string();
            assert!(refused.starts_with(expected), "{refused}");
            assert!(!bench.commands().contains(&"run --rm".to_owned()));
        }
    }

    #[tokio::test]
    async fn a_build_that_is_cancelled_leaves_no_container() {
        for (step, commands) in [
            ("info", vec!["info --format"]),
            ("inspect", vec!["info --format", "image inspect"]),
            ("pull", vec!["info --format", "image inspect", "image pull"]),
            ("run", vec!["info --format", "image inspect", "run --rm", "rm --force"]),
        ] {
            let mut bench = Bench::new();
            let inspected = if step == "pull" {
                Reply::fails(1, "")
            } else {
                Reply::says("")
            };
            bench.commands.on(step, [Reply::Hangs]);
            bench.commands.on("inspect", [inspected]);
            bench.cancel.cancel();
            assert_eq!(bench.build().await, Err(VideoError::Cancelled));
            assert_eq!(bench.commands(), commands);
            let calls = bench.commands.calls();
            if step == "run" {
                assert_eq!(calls[3][3], calls[2][4]);
            }
        }
    }

    #[tokio::test]
    async fn a_container_that_could_not_be_removed_is_named() {
        let mut bench = Bench::new();
        bench.commands.on("run", [Reply::fails(TIMED_OUT, "")]);
        bench.commands.on("rm", [Reply::fails(1, "")]);
        assert_eq!(bench.validate(None).await, Ok(TIMED_OUT));
        let note = bench.shown.last().unwrap();
        assert!(note.contains("may still be there"), "{note}");
    }

    /// `VideoTests.testCapturingRunnerReportsAMissingProgram`
    #[tokio::test]
    async fn a_program_that_does_not_start_says_so() {
        let mut bench = Bench::new();
        bench.commands.on("run", [Reply::Missing]);
        let refused = bench.build().await.unwrap_err().to_string();
        assert!(
            refused.starts_with("could not start the build: Failed to launch"),
            "{refused}"
        );
        assert_eq!(bench.commands().last().unwrap(), "run --rm");
    }

    #[tokio::test]
    async fn a_disk_that_refuses_ends_the_build() {
        let mut bench = Bench::new();
        bench.rig.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
        assert!(bench.build().await.is_err());
        for _ in 0..2 {
            bench.rig.os.fail(Call::Random, 1, io::ErrorKind::Other);
            assert!(bench.build().await.is_err_and(|error| !error.is_usage()));
            bench.rig.os.fail(Call::Random, 1, io::ErrorKind::Other);
            assert!(bench.validate(None).await.is_err());
        }
    }

    /// Says something else than that it was cancelled, late.
    struct Broken;

    #[async_trait]
    impl CommandRunner for Broken {
        async fn stream(
            &self,
            command: &Command,
            _: &CancellationToken,
            _: &mut OnText<'_>,
        ) -> Result<ShellResult, CommandError> {
            if command.arguments.first().is_some_and(|word| word == "run") {
                Err(CommandError::OutputLimit(1))
            } else {
                Ok(ShellResult::default())
            }
        }
    }

    #[tokio::test]
    async fn a_command_that_breaks_is_not_a_finished_build() {
        let bench = Bench::new();
        let runner = VideoRunner {
            commands: Arc::new(Broken),
            ..bench.runner(&["docker"])
        };
        let mut shown = Vec::new();
        let mut on_event = show(&mut shown);
        let repository = &bench.rig.repository;
        let ended = runner.validate(repository, Some("launch"), None, "img:1", &bench.cancel, &mut on_event);
        assert!(ended.await.is_err_and(|error| !error.is_usage()));
    }
}
