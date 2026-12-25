//! `kinhin video build --on-fleet`: a workflow of the project builds the video on a runner. The user's own `gh` starts it,
//! follows it and gets the video, so kinhin needs no token. `VideoFleetRunner` in `VideoFleet.swift`.

use std::sync::Arc;
use std::time::{Duration, SystemTime};

use jiff::Timestamp;
use kinhin_core::command::{Command, CommandError, CommandRunner};
use kinhin_domain::ShellResult;
use serde::Deserialize;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::{BuildOptions, FindTool, OnVideoEvent, Repository, VideoError, VideoEvent, WORKFLOW_PATH};

/// The workflow, as `gh` names it.
const WORKFLOW: &str = "kinhin-video.yml";
/// What it keeps.
const ARTIFACT: &str = "kinhin-video";
/// How long one question may take.
const QUESTION_TIME: Duration = Duration::from_secs(30);
/// How long a run may take: it has an hour, and may wait for a runner before.
const RUN_TIME: Duration = Duration::from_hours(24);
/// How often it looks for the run that it started.
const LOOKS: u32 = 20;
/// How far the clocks of GitHub and of this machine may be apart.
const CLOCK_SLACK: Duration = Duration::from_secs(10);
const KEPT_OUTPUT: usize = 64 * 1024;

/// Builds videos on runners.
pub struct FleetBuild {
    /// Runs commands.
    pub commands: Arc<dyn CommandRunner>,
    /// Finds `gh` and `git`.
    pub find: FindTool,
    /// The pause before each look for the run, usually 3 seconds.
    pub pause: Duration,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Run {
    database_id: u64,
    created_at: String,
}

impl FleetBuild {
    /// Builds a video on the branch `branch`, or the one that the project is on, and gets it into
    /// [`Repository::output_folder`]. `now` is the time by the clock.
    ///
    /// # Errors
    ///
    /// When a step fails. One that is cancelled goes on at GitHub.
    pub async fn build(
        &self,
        repository: &Repository,
        options: &BuildOptions,
        branch: Option<&str>,
        now: SystemTime,
        cancel: &CancellationToken,
        on_event: &mut OnVideoEvent<'_>,
    ) -> Result<(), VideoError> {
        let mut gh = self.gh(repository, cancel, on_event)?;
        let branch = match branch.filter(|branch| !branch.is_empty()) {
            Some(branch) => branch.to_owned(),
            None => self.current_branch(repository, cancel).await?,
        };
        let view = ["workflow", "view", WORKFLOW, "--ref", &branch];
        if !gh.ask(&view).await?.succeeded() {
            let how = "Create it with `kinhin video init --workflow`, then commit and push it";
            return Err(unavailable(format!("{WORKFLOW_PATH} is not on {branch} yet. {how}")));
        }
        let started = gh.show(&dispatch(options, &branch)).await?;
        if started != 0 {
            return Err(unavailable(format!("gh could not start the workflow (exit {started})")));
        }
        let id = self.find_run(&gh, &branch, now).await?.to_string();
        if gh.show(&words(&["run", "watch", &id, "--exit-status"])).await? != 0 {
            let see = format!("see `gh run view {id} --log-failed`");
            return Err(unavailable(format!("the build failed on the fleet; {see}")));
        }
        let output = repository.output_folder();
        repository.make_folder(&output)?;
        let folder = output.display().to_string();
        if gh
            .show(&words(&["run", "download", &id, "-n", ARTIFACT, "-D", &folder]))
            .await?
            != 0
        {
            let how = format!("gh run download {id}");
            return Err(unavailable(format!(
                "the build finished but the video could not be downloaded ({how})"
            )));
        }
        Ok(())
    }

    fn gh<'a, 'b>(
        &'a self,
        repository: &'a Repository,
        cancel: &'a CancellationToken,
        on_event: &'a mut OnVideoEvent<'b>,
    ) -> Result<Gh<'a, 'b>, VideoError> {
        let program = (self.find)("gh").ok_or_else(|| {
            let text = "--on-fleet uses the GitHub CLI: install it (brew install gh) and run `gh auth login`";
            unavailable(text.to_owned())
        })?;
        let command = Command {
            directory: Some(repository.folder().to_owned()),
            ..Command::new(program, [""; 0])
        };
        Ok(Gh {
            commands: &*self.commands,
            command,
            cancel,
            on_event,
        })
    }

    async fn current_branch(&self, repository: &Repository, cancel: &CancellationToken) -> Result<String, VideoError> {
        let unknown = || unavailable("could not tell which branch to build on; pass --ref BRANCH".to_owned());
        let git = (self.find)("git").ok_or_else(unknown)?;
        let command = Command {
            directory: Some(repository.folder().to_owned()),
            timeout: QUESTION_TIME,
            ..Command::new(git, ["rev-parse", "--abbrev-ref", "HEAD"])
        };
        let said = self.commands.run(&command, cancel).await.map_err(failure)?;
        let branch = said.stdout.trim();
        // It says that when no branch is checked out.
        let is_branch = said.succeeded() && !branch.is_empty() && branch != "HEAD";
        is_branch.then(|| branch.to_owned()).ok_or_else(unknown)
    }

    /// The run that was started after `since`. GitHub shows it some seconds later.
    async fn find_run(&self, gh: &Gh<'_, '_>, branch: &str, since: SystemTime) -> Result<u64, VideoError> {
        let mut list = vec!["run", "list", "--workflow", WORKFLOW, "--branch", branch];
        list.extend(["--event", "workflow_dispatch", "--limit", "5"]);
        list.extend(["--json", "databaseId,createdAt"]);
        let mut problem = String::new();
        for _ in 0..LOOKS {
            tokio::select! {
                () = gh.cancel.cancelled() => return Err(VideoError::Cancelled),
                () = sleep(self.pause) => {}
            }
            let said = gh.ask(&list).await?;
            if !said.succeeded() {
                problem = format!(" (gh run list failed: {})", said.stderr.trim());
                continue;
            }
            match newest_run(&said.stdout, since) {
                Ok(Some(id)) => return Ok(id),
                Ok(None) => problem.clear(),
                Err(error) => problem = format!(" (could not read gh run list output: {error})"),
            }
        }
        let text = format!("the run did not appear{problem}; check the Actions tab of the repository");
        Err(unavailable(text))
    }
}

/// `gh` in the folder of a project.
struct Gh<'a, 'b> {
    commands: &'a dyn CommandRunner,
    command: Command,
    cancel: &'a CancellationToken,
    on_event: &'a mut OnVideoEvent<'b>,
}

impl Gh<'_, '_> {
    async fn ask(&self, arguments: &[&str]) -> Result<ShellResult, VideoError> {
        let command = Command {
            arguments: words(arguments),
            timeout: QUESTION_TIME,
            ..self.command.clone()
        };
        self.commands.run(&command, self.cancel).await.map_err(failure)
    }

    /// Runs it with its output shown, and returns its exit code.
    async fn show(&mut self, arguments: &[String]) -> Result<i32, VideoError> {
        let command = Command {
            arguments: arguments.to_vec(),
            timeout: RUN_TIME,
            retained_output: Some(KEPT_OUTPUT),
            streams_errors: true,
            ..self.command.clone()
        };
        let mut on_text = |text: &str| (self.on_event)(VideoEvent::Output(text));
        let ended = self.commands.stream(&command, self.cancel, &mut on_text).await;
        ended.map(|result| result.exit_code).map_err(failure)
    }
}

/// Starts the workflow. Its inputs have the names of the options.
fn dispatch(options: &BuildOptions, branch: &str) -> Vec<String> {
    let mut arguments = words(&["workflow", "run", WORKFLOW, "--ref", branch, "-f"]);
    arguments.push(format!("project={}", options.video));
    for (name, value) in options.choices() {
        arguments.extend(["-f".to_owned(), format!("{name}={value}")]);
    }
    if options.fast {
        arguments.extend(words(&["-f", "fast=true"]));
    }
    arguments
}

/// The newest run in what `gh run list` says that was not there before `since`.
fn newest_run(list: &str, since: SystemTime) -> Result<Option<u64>, serde_json::Error> {
    let runs: Vec<Run> = serde_json::from_str(list)?;
    let since = since.checked_sub(CLOCK_SLACK).unwrap_or(since);
    let dated = runs.into_iter().filter_map(|run| {
        let created: Timestamp = run.created_at.parse().ok()?;
        SystemTime::try_from(created)
            .ok()
            .map(|created| (created, run.database_id))
    });
    let newest = dated.filter(|(created, _)| *created >= since).max();
    Ok(newest.map(|(_, id)| id))
}

fn words(words: &[&str]) -> Vec<String> {
    words.iter().map(|word| (*word).to_owned()).collect()
}

const fn unavailable(why: String) -> VideoError {
    VideoError::Unavailable(why)
}

fn failure(error: CommandError) -> VideoError {
    match error {
        CommandError::Cancelled => VideoError::Cancelled,
        error => VideoError::NotStarted(error.to_string()),
    }
}

#[cfg(test)]
mod tests {
    use std::io;
    use std::path::PathBuf;

    use kinhin_testkit::command::{FakeRunner, Reply};
    use kinhin_testkit::os::Call;

    use super::super::projects::tests::Rig;
    use super::*;

    const LISTING: &str = r#"[{"databaseId": 1, "createdAt": "2026-10-12T10:00:00Z"},
        {"databaseId": 3, "createdAt": "2026-10-12T10:05:30Z"},
        {"databaseId": 2, "createdAt": "2026-10-12T10:05:10Z"},
        {"databaseId": 9, "createdAt": "later"}]"#;

    fn at(text: &str) -> SystemTime {
        text.parse::<Timestamp>().unwrap().try_into().unwrap()
    }

    struct Bench {
        rig: Rig,
        commands: Arc<FakeRunner>,
        cancel: CancellationToken,
        tools: &'static [&'static str],
    }

    impl Bench {
        fn new() -> Self {
            Self {
                rig: Rig::new(),
                commands: Arc::new(FakeRunner::new()),
                cancel: CancellationToken::new(),
                tools: &["gh", "git"],
            }
        }

        fn listing(self) -> Self {
            self.commands.on("list", [Reply::says(LISTING)]);
            self
        }

        async fn build(&self, branch: Option<&str>) -> Result<(), String> {
            let tools = self.tools;
            let fleet = FleetBuild {
                commands: self.commands.clone(),
                find: Arc::new(|name| tools.contains(&name).then(|| PathBuf::from("/bin").join(name))),
                pause: Duration::ZERO,
            };
            let mut on_event = |_: VideoEvent<'_>| {};
            let (options, now) = (BuildOptions::of("launch"), at("2026-10-12T10:05:00Z"));
            let repository = &self.rig.repository;
            let built = fleet.build(repository, &options, branch, now, &self.cancel, &mut on_event);
            built.await.map_err(|error| error.to_string())
        }

        /// The arguments of each command, without the program.
        fn commands(&self) -> Vec<String> {
            let calls = self.commands.calls();
            calls.iter().map(|call| call[1..].join(" ")).collect()
        }
    }

    /// `VideoTests.testFleetBuildDispatchesWatchesAndDownloads`
    #[tokio::test]
    async fn a_runner_builds_it_and_the_video_comes_here() {
        let bench = Bench::new().listing();
        bench.commands.on("rev-parse", [Reply::says("feature\n")]);
        assert_eq!(bench.build(None).await, Ok(()));
        let output = bench.rig.repository.output_folder();
        assert!(output.is_dir());
        assert_eq!(
            bench.commands(),
            [
                "rev-parse --abbrev-ref HEAD",
                "workflow view kinhin-video.yml --ref feature",
                "workflow run kinhin-video.yml --ref feature -f project=launch",
                "run list --workflow kinhin-video.yml --branch feature --event workflow_dispatch --limit 5 --json \
                 databaseId,createdAt",
                "run watch 3 --exit-status",
                &format!("run download 3 -n kinhin-video -D {}", output.display()),
            ]
        );
    }

    /// `VideoTests.testFleetBuildNeedsGhAndAPushedWorkflow` and `testAFailedFleetBuildPointsAtTheLog`
    #[tokio::test]
    async fn each_step_that_fails_says_what_to_do() {
        for (step, expected) in [
            (
                "view",
                ".github/workflows/kinhin-video.yml is not on main yet. Create it with `kinhin video init",
            ),
            ("workflow", "kinhin-video.yml is not on main yet"),
            ("project=launch", "gh could not start the workflow (exit 1)"),
            (
                "watch",
                "the build failed on the fleet; see `gh run view 3 --log-failed`",
            ),
            (
                "download",
                "the build finished but the video could not be downloaded (gh run download 3)",
            ),
        ] {
            let bench = Bench::new().listing();
            bench.commands.on(step, [Reply::fails(1, "")]);
            let refused = bench.build(Some("main")).await.unwrap_err();
            assert!(refused.contains(expected), "{refused}");
        }
        for step in ["view", "project=launch", "list", "watch", "download"] {
            let bench = Bench::new();
            bench.commands.on(step, [Reply::Missing]);
            bench.commands.on("list", [Reply::says(LISTING)]);
            let refused = bench.build(Some("main")).await.unwrap_err();
            assert!(refused.starts_with("could not start the build: "), "{refused}");
        }
        let bench = Bench::new().listing();
        bench.rig.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
        assert!(bench.build(Some("main")).await.is_err());
    }

    #[tokio::test]
    async fn it_needs_gh_and_a_branch() {
        let bench = Bench {
            tools: &[],
            ..Bench::new()
        };
        let refused = bench.build(None).await.unwrap_err();
        assert!(refused.contains("gh auth login"), "{refused}");
        let unknown = "could not tell which branch to build on; pass --ref BRANCH";
        let bench = Bench {
            tools: &["gh"],
            ..Bench::new()
        };
        assert_eq!(bench.build(Some("")).await.unwrap_err(), unknown);
        let bench = Bench::new();
        bench.commands.on(
            "rev-parse",
            [
                Reply::says("HEAD\n"),
                Reply::says(""),
                Reply::fails(128, ""),
                Reply::Missing,
            ],
        );
        for _ in 0..3 {
            assert_eq!(bench.build(None).await.unwrap_err(), unknown);
        }
        let refused = bench.build(None).await.unwrap_err();
        assert!(refused.starts_with("could not start"), "{refused}");
    }

    /// `VideoTests.testAFailingRunListingIsNamedWhenTheRunNeverAppears`
    #[tokio::test]
    async fn a_run_that_never_appears_is_given_up() {
        let (start, end) = ("the run did not appear", "; check the Actions tab of the repository");
        for (reply, why) in [
            (Reply::says("[]"), ""),
            (
                Reply::fails(1, "not logged in\n"),
                " (gh run list failed: not logged in)",
            ),
            (Reply::says("oops"), " (could not read gh run list output: "),
        ] {
            let bench = Bench::new();
            bench.commands.on("list", [reply]);
            let refused = bench.build(Some("main")).await.unwrap_err();
            let is_told = refused.starts_with(&format!("{start}{why}")) && refused.ends_with(end);
            assert!(is_told, "{refused}");
            assert_eq!(bench.commands().len(), 22);
        }
    }

    #[tokio::test]
    async fn it_can_be_cancelled_while_it_looks() {
        let bench = Bench::new();
        bench.cancel.cancel();
        assert_eq!(bench.build(Some("main")).await.unwrap_err(), "cancelled");
        bench.commands.on("view", [Reply::Hangs]);
        assert_eq!(bench.build(Some("main")).await.unwrap_err(), "cancelled");
    }

    /// `VideoTests.testDispatchArgumentsCarryTheOptionsAsInputs`
    #[test]
    fn the_options_are_the_inputs_of_the_workflow() {
        let options = BuildOptions {
            theme: Some("midnight".to_owned()),
            caption_style: Some("box".to_owned()),
            fps: Some("60".to_owned()),
            fast: true,
            ..BuildOptions::of("launch")
        };
        assert_eq!(
            dispatch(&options, "dev").join(" "),
            "workflow run kinhin-video.yml --ref dev -f project=launch -f theme=midnight -f caption_style=box -f \
             fps=60 -f fast=true"
        );
    }

    /// `VideoTests.testTheRunIsTheNewestOneStartedAfterTheDispatch`
    #[test]
    fn the_run_is_the_newest_after_the_start() {
        let newest = |since: &str| newest_run(LISTING, at(since)).unwrap();
        assert_eq!(newest("2026-10-12T10:05:00Z"), Some(3));
        assert_eq!(newest("2026-10-12T10:05:40Z"), Some(3));
        assert_eq!(newest("2026-10-12T10:05:41Z"), None);
    }
}
