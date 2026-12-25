use std::collections::BTreeMap;
use std::fs;
use std::sync::Mutex;

use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use kinhin_domain::InstanceState;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::os::{Call, FaultyOs};
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};
use tempfile::TempDir;

use tokio::sync::mpsc::{UnboundedReceiver, unbounded_channel};

use super::*;
use crate::tasks::samples::{TestClock, date, lines, log, redactor, task};

/// A `docker` that runs nothing, but answers as if.
#[derive(Default)]
struct FakeDocker {
    /// The running containers. Each listing takes the next answer, and the last one counts for all that follow.
    names: Mutex<Vec<&'static str>>,
    /// The files in the folder of the task.
    files: Mutex<Vec<(&'static str, &'static str)>>,
    /// Commands whose arguments or script hold the text do this.
    replies: Mutex<Vec<(&'static str, Answer)>>,
    /// The arguments and the script of each command.
    calls: Mutex<Vec<(String, String)>>,
}

#[derive(Clone)]
enum Answer {
    Ends(i32, &'static str, &'static str),
    Hangs,
    Missing,
}

impl FakeDocker {
    fn on(&self, text: &'static str, answer: Answer) {
        self.replies.lock().unwrap().push((text, answer));
    }

    /// What it prints when nothing else was asked for.
    fn usual(&self, script: &str) -> String {
        let marker = script.split('\'').find(|word| word.starts_with("kinhin-artifact-"));
        let marker = marker.unwrap_or_default();
        let files = self.files.lock().unwrap();
        if script.is_empty() {
            let mut names = self.names.lock().unwrap();
            let now = names.first().copied().unwrap_or_default();
            if names.len() > 1 {
                names.remove(0);
            }
            now.to_owned()
        } else if script.contains("find .") {
            let list = files.iter().map(|(path, text)| format!("{} ./{path}\0", text.len()));
            format!("welcome\n{marker}{}", list.collect::<String>())
        } else if script.contains("base64 <") {
            let sent = files.iter().filter(|(path, _)| script.contains(path));
            let sent = sent.map(|(_, text)| format!("{marker}{}\n", STANDARD.encode(text)));
            sent.chain([marker.to_owned()]).collect()
        } else {
            String::new()
        }
    }
}

#[async_trait]
impl CommandRunner for FakeDocker {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let script = command
            .input
            .as_ref()
            .map(|input| String::from_utf8(input.expose().clone()).unwrap());
        let (script, line) = (script.unwrap_or_default(), command.arguments.join(" "));
        self.calls.lock().unwrap().push((line.clone(), script.clone()));
        let replies = self.replies.lock().unwrap().clone();
        let planned = replies
            .into_iter()
            .find(|(text, _)| line.contains(text) || script.contains(text));
        let (exit_code, stdout, stderr) = match planned {
            Some((_, Answer::Ends(code, stdout, stderr))) => (code, stdout.to_owned(), stderr.to_owned()),
            Some((_, Answer::Hangs)) => {
                cancel.cancelled().await;
                return Err(CommandError::Cancelled);
            }
            Some((_, Answer::Missing)) => {
                return Err(CommandError::Launch {
                    program: command.program.clone(),
                    source: std::io::ErrorKind::NotFound.into(),
                });
            }
            None => (0, self.usual(&script), String::new()),
        };
        on_stdout(&stdout);
        Ok(ShellResult {
            exit_code,
            stdout,
            stderr,
        })
    }
}

struct Source(Result<DockerPlace, StartError>);

impl DockerSource for Source {
    fn place(&self, _: &Task) -> Result<DockerPlace, StartError> {
        self.0.clone()
    }
}

struct Rig {
    folder: TempDir,
    os: Arc<FaultyOs>,
    clock: Arc<TestClock>,
    docker: Arc<FakeDocker>,
    runtime: Arc<FakeRuntime>,
    executor: DockerExecutor,
}

/// A host with room for two instances.
fn rig() -> Rig {
    let folder = TempDir::new().unwrap();
    let (os, clock, redactor) = (Arc::new(FaultyOs::new()), TestClock::noon(), redactor());
    let log = log(&redactor);
    let docker = Arc::new(FakeDocker::default());
    let runtime = Arc::new(FakeRuntime::new(RuntimeId::Docker));
    let place = DockerPlace {
        runtime: runtime.clone(),
        program: PathBuf::from("/bin/docker"),
        image: "ci:1".to_owned(),
        boot_timeout: Duration::from_mins(3),
        total: 2,
    };
    let ledger = InstanceLedger::new(folder.path().join("instances"), os.clone(), log.clone());
    let executor = DockerExecutor {
        source: Arc::new(Source(Ok(place))),
        leftovers: runtime.clone(),
        commands: docker.clone(),
        ledger: Arc::new(ledger),
        fleet: InstanceNaming::default(),
        os: os.clone(),
        system: HostOs::Linux,
        clock: clock.clone(),
        redactor,
        log,
    };
    Rig {
        folder,
        os,
        clock,
        docker,
        runtime,
        executor,
    }
}

impl Rig {
    async fn start(&self, attempt: Attempt) -> Result<Box<dyn Execution>, StartError> {
        self.executor.start(attempt, &CancellationToken::new()).await
    }

    /// Why nothing starts. Nothing may be left then.
    async fn refusal(&self) -> StartError {
        let error = self.start(attempt()).await.err().unwrap();
        assert!(self.executor.ledger.live().unwrap().is_empty());
        assert!(
            self.runtime
                .existing_instance_ids()
                .await
                .unwrap_or_default()
                .is_empty()
        );
        error
    }
}

fn attempt() -> Attempt {
    let secret = |text: &str| Secret::new(text.to_owned());
    let mut asked = task("nightly");
    asked.run = "make report".to_owned();
    asked.timeout = 60;
    Attempt {
        task: asked,
        run: "0a1b2c3d".to_owned(),
        number: 2,
        environment: BTreeMap::from([("KEY".to_owned(), secret("it's"))]),
        notes: unbounded_channel().0,
        secrets: BTreeMap::from([("BIN".to_owned(), secret("a\\\0b")), ("KEY".to_owned(), secret("it's"))]),
    }
}

fn attempt_that_is_heard() -> (Attempt, UnboundedReceiver<Note>) {
    let (notes, told) = unbounded_channel();
    (Attempt { notes, ..attempt() }, told)
}

fn notes_of(told: &mut UnboundedReceiver<Note>) -> Vec<Note> {
    std::iter::from_fn(|| told.try_recv().ok()).collect()
}

fn ignore(_: &str) {}

#[tokio::test(start_paused = true)]
async fn a_task_runs_in_a_closed_container_that_goes_afterwards() {
    let rig = rig();
    rig.docker
        .on("make report", Answer::Ends(3, "hello\n", "the socket is gone"));
    let execution = rig.start(attempt()).await.unwrap();
    let id = "kinhintask-0a1b2c3d-2";
    let held: Vec<_> = rig
        .executor
        .ledger
        .live()
        .unwrap()
        .into_iter()
        .map(|lease| lease.name)
        .collect();
    assert_eq!(held, [id]);
    let mut output = String::new();
    let ended = execution
        .run(&CancellationToken::new(), &mut |text| output.push_str(text))
        .await;
    assert_eq!((ended, output.as_str()), (Ok(3), "hello\nthe socket is gone"));
    let route = rig.runtime.routes().remove(0);
    assert!(route.isolation.harden_containers && route.isolation.mode == IsolationMode::Strict);
    execution.destroy().await.unwrap();
    assert_eq!(rig.runtime.existing_instance_ids().await.unwrap(), []);
    assert!(rig.executor.ledger.live().unwrap().is_empty());
    let calls = rig.docker.calls.lock().unwrap();
    let commands: Vec<_> = calls.iter().map(|(line, _)| line.as_str()).collect();
    let exec = "exec -i kinhintask-0a1b2c3d-2 /bin/bash -ls";
    let look = format!("image inspect {}", firewall_image());
    assert_eq!(commands, ["ps --format {{.Names}}", &look, exec, exec]);
}

#[tokio::test(start_paused = true)]
async fn a_run_ends_when_it_is_cancelled_or_docker_goes() {
    let rig = rig();
    let execution = rig.start(attempt()).await.unwrap();
    assert_eq!(execution.run(&CancellationToken::new(), &mut ignore).await, Ok(0));
    rig.docker.on("make report", Answer::Hangs);
    let cancel = CancellationToken::new();
    cancel.cancel();
    assert_eq!(execution.run(&cancel, &mut ignore).await, Err(LostError::Cancelled));
    rig.docker.replies.lock().unwrap().clear();
    rig.docker.on("make report", Answer::Missing);
    let lost = execution.run(&CancellationToken::new(), &mut ignore).await.unwrap_err();
    assert!(lost.to_string().starts_with("Failed to launch process: /bin/docker"));
}

#[tokio::test(start_paused = true)]
async fn what_docker_cannot_give_is_refused() {
    let rig = rig();
    let mut asked = attempt();
    asked.task.network = vec!["example.com".to_owned()];
    let runtime = Some("docker".to_owned());
    let refusal = refused(RuntimeProblem::NetworkUnsupported { runtime });
    assert_eq!(rig.start(asked).await.err(), Some(refusal));
    let mut asked = attempt();
    asked.run = "../x".to_owned();
    let error = rig.start(asked).await.err().unwrap();
    assert!(error.to_string().contains("kinhintask-../x-2"));
    let mut rig = rig;
    let refusal = StartError::NotPossible("Docker is not installed".to_owned());
    rig.executor.source = Arc::new(Source(Err(refusal.clone())));
    assert_eq!(rig.refusal().await, refusal);
}

#[test]
fn an_image_is_no_option_of_docker() {
    assert_eq!(image_reference("ghcr.io/me/ci:1"), Ok("ghcr.io/me/ci:1"));
    for image in ["", "--privileged", "a b"] {
        let problem = RuntimeProblem::InvalidImageReference {
            image: image.to_owned(),
        };
        assert_eq!(image_reference(image), Err(refused(problem)));
    }
}

#[tokio::test(start_paused = true)]
async fn a_container_that_does_not_start_leaves_nothing() {
    let rig = rig();
    for operation in [RuntimeOperation::Provision, RuntimeOperation::AwaitReady] {
        rig.runtime
            .control()
            .fail_next(operation, || FakeError::new("no space left").into());
        assert_eq!(rig.refusal().await, StartError::Failed("no space left".to_owned()));
    }
    rig.runtime
        .control()
        .fail_next(RuntimeOperation::Provision, || RuntimeError::Cancelled);
    assert_eq!(rig.refusal().await, StartError::Cancelled);
    for (answer, expected) in [
        (Answer::Ends(126, "no bash", " "), "exit 126: no bash"),
        (Answer::Missing, "Failed to launch process"),
    ] {
        rig.docker.replies.lock().unwrap().clear();
        rig.docker.on("mkdir -p", answer);
        let why = match rig.refusal().await {
            StartError::Refused(problem) => problem.describe(),
            error => error.to_string(),
        };
        assert!(why.contains(expected), "{why}");
    }
}

#[tokio::test(start_paused = true)]
async fn a_start_can_be_cancelled() {
    for text in ["mkdir -p", "ps --format"] {
        let rig = rig();
        rig.docker.on(text, Answer::Hangs);
        let cancel = CancellationToken::new();
        let stopping = async {
            sleep(Duration::from_secs(1)).await;
            cancel.cancel();
        };
        let (started, ()) = tokio::join!(rig.executor.start(attempt(), &cancel), stopping);
        assert_eq!(started.err(), Some(StartError::Cancelled));
    }
}

#[tokio::test(start_paused = true)]
async fn a_task_waits_for_room() {
    let rig = rig();
    // The database is none of kinhin's instances.
    *rig.docker.names.lock().unwrap() = vec!["kinhin-1\nkinhin-2\n", "kinhin-1\npostgres\n"];
    let (asked, mut told) = attempt_that_is_heard();
    let execution = rig.start(asked).await.unwrap();
    assert!(rig.clock.elapsed() >= LOOK_AGAIN);
    let full = "2 instances are running or about to and this Linux host fits 2";
    let notes = notes_of(&mut told);
    assert_eq!(notes, [Note::Waits(full.to_owned()), Note::Goes]);
    execution.destroy().await.unwrap();

    *rig.docker.names.lock().unwrap() = vec!["kinhin-1\nkinhintask-2\n"];
    let why = format!("no free instance slot: {full}");
    assert_eq!(rig.refusal().await, StartError::Failed(why));
    let cancel = CancellationToken::new();
    let stopping = async {
        sleep(Duration::from_secs(7)).await;
        cancel.cancel();
    };
    let (started, ()) = tokio::join!(rig.executor.start(attempt(), &cancel), stopping);
    assert_eq!(started.err(), Some(StartError::Cancelled));
}

/// It takes minutes, and the log of the run would say nothing all that time.
#[tokio::test(start_paused = true)]
async fn the_first_container_says_that_its_firewall_is_built() {
    let says = Note::Says(BUILDS_FIREWALL.to_owned());
    for (answer, expected) in [
        (Answer::Ends(1, "", "No such image"), vec![Note::Goes, says]),
        (Answer::Ends(0, "[]", ""), vec![Note::Goes]),
        (Answer::Missing, vec![Note::Goes]),
    ] {
        let rig = rig();
        rig.docker.on("image inspect kinhin-firewall:", answer);
        let (asked, mut told) = attempt_that_is_heard();
        let execution = rig.start(asked).await.unwrap();
        assert_eq!(notes_of(&mut told), expected);
        execution.destroy().await.unwrap();
    }
}

#[tokio::test(start_paused = true)]
async fn a_host_that_cannot_be_asked_is_not_an_empty_one() {
    let rig = rig();
    rig.docker.on("ps --format", Answer::Ends(1, "", "permission denied"));
    let why = "docker: listing containers failed: exit 1: permission denied";
    assert_eq!(rig.refusal().await, StartError::Failed(why.to_owned()));
    rig.docker.replies.lock().unwrap().clear();
    rig.docker.on("ps --format", Answer::Missing);
    assert!(rig.refusal().await.to_string().starts_with("Failed to launch process"));
    rig.docker.replies.lock().unwrap().clear();
    // Once for the sweep, and once to be admitted.
    rig.os
        .fail(Call::LockExclusive, 2, std::io::ErrorKind::PermissionDenied);
    assert!(rig.start(attempt()).await.is_err());
}

#[tokio::test(start_paused = true)]
async fn a_container_that_cannot_be_removed_is_left_to_the_sweep() {
    let rig = rig();
    let execution = rig.start(attempt()).await.unwrap();
    let broken = || FakeError::new("in use").into();
    rig.runtime.control().fail_next(RuntimeOperation::Teardown, broken);
    rig.runtime.control().fail_next(RuntimeOperation::Teardown, broken);
    rig.runtime.control().fail_next(RuntimeOperation::Teardown, broken);
    execution.destroy().await.unwrap();
    rig.executor.sweep().await;
    assert_eq!(rig.runtime.existing_instance_ids().await.unwrap().len(), 1);
    rig.executor.sweep().await;
    assert_eq!(rig.runtime.existing_instance_ids().await.unwrap().len(), 0);
    let logged = lines(&rig.executor.log);
    let id = "kinhintask-0a1b2c3d-2";
    let expected = [
        format!("removing {id} failed, retrying: in use"),
        format!("removing {id} failed, a later sweep tries again: in use"),
        format!("removing {id}, left behind by a run whose process ended"),
        format!("removing leftover {id} failed: in use"),
        format!("removing {id}, left behind by a run whose process ended"),
    ];
    assert_eq!(logged, expected);
}

#[tokio::test(start_paused = true)]
async fn a_record_without_a_container_is_kept_for_a_day() {
    let rig = rig();
    let execution = rig.start(attempt()).await.unwrap();
    let id = InstanceNaming::tasks().instance_id("kinhintask-0a1b2c3d-2").unwrap();
    rig.executor.release(id.to_string(), true).await;
    rig.runtime.set_state(&id, InstanceState::Gone);
    let records = || {
        fs::read_dir(rig.folder.path().join("instances").join("leases"))
            .unwrap()
            .count()
    };
    let before = records();
    rig.executor.sweep().await;
    assert_eq!(records(), before);
    // A sweep that cannot ask Docker keeps it too.
    rig.clock.set("2026-06-11T12:00:01Z");
    rig.runtime
        .control()
        .fail_next(RuntimeOperation::List, || FakeError::new("down").into());
    rig.executor.sweep().await;
    assert_eq!(records(), before);
    rig.executor.sweep().await;
    assert!(records() < before);
    drop(execution);
    rig.os
        .fail(Call::LockExclusive, 1, std::io::ErrorKind::PermissionDenied);
    rig.executor.sweep().await;
    let logged = lines(&rig.executor.log);
    assert!(
        logged
            .last()
            .unwrap()
            .starts_with("looking for leftover task instances failed: ")
    );
    assert!(date("2026-06-11T12:00:01Z") <= rig.clock.wall().into());
}

#[tokio::test(start_paused = true)]
async fn files_come_out_of_the_container() {
    let rig = rig();
    *rig.docker.files.lock().unwrap() = vec![("out/b.txt", "B"), ("skip.me", "C"), ("a.txt", "AAAA")];
    let execution = rig.start(attempt()).await.unwrap();
    let kept = rig.folder.path().join("kept");
    let collect = async |pattern: &str| execution.collect(&[pattern.to_owned()], &kept).await;
    assert_eq!(collect("*.log").await, Ok(Vec::new()));
    rig.docker.files.lock().unwrap().sort_unstable();
    let files = vec!["a.txt".to_owned(), "out/b.txt".to_owned()];
    assert_eq!(collect("*.txt").await, Ok(files));
    assert_eq!(fs::read_to_string(kept.join("out").join("b.txt")).unwrap(), "B");

    rig.docker.on("base64 <", Answer::Ends(1, "", "no such file"));
    let why = "reading artifacts from the guest failed: exit 1: no such file";
    assert_eq!(collect("*").await, Err(why.to_owned()));
    rig.docker.on("find .", Answer::Missing);
    assert!(collect("*").await.is_err());
    rig.os.fail(Call::Random, 1, std::io::ErrorKind::Other);
    assert!(collect("*").await.is_err());
}

#[tokio::test(start_paused = true)]
async fn files_over_the_limit_are_named() {
    let rig = rig();
    let execution = rig.start(attempt()).await.unwrap();
    let names: Vec<&'static str> = (0..=1_000).map(|number| &*format!("{number:04}").leak()).collect();
    *rig.docker.files.lock().unwrap() = names.iter().map(|name| (*name, "")).collect();
    let kept = rig.folder.path().join("kept");
    let files = execution.collect(&["*".to_owned()], &kept).await.unwrap();
    assert_eq!(files.len(), 1_000);
    let warning = "artifact limit reached; 1000 and later files were not collected";
    assert_eq!(lines(&rig.executor.log), [warning]);
}

mod files_of_a_hostile_container {
    use super::super::files::{Remote, Selection, select, transfer_limit, write};
    use super::*;

    fn selected(listing: &str, host: HostOs) -> Selection {
        select(listing, "MARK", &["*".to_owned()], host)
    }

    fn remote(path: &str, size: u64) -> Remote {
        let path = path.to_owned();
        Remote { path, size }
    }

    #[test]
    fn only_plain_names_below_the_folder_count() {
        let listing = "9 ./noise\0MARK1 ./b\x002 ./b\x003 ./../up\x003 ./a/../../up\x003 .//etc\x003 ./a//b\x003 ./.\0\
                       3 ./.git/hooks\x003 ./a/.GIT\x003 ./new\nline\0x ./size\0-1 ./less\x003 elsewhere\x004 ./a b\0";
        let files = vec![remote("a b", 4), remote("b", 1)];
        assert_eq!(selected(listing, HostOs::Linux), Selection { files, left_out: None });
        assert_eq!(selected("1 ./a", HostOs::Linux), Selection::default());
    }

    #[test]
    fn a_windows_host_has_more_ways_out_of_a_folder() {
        let listing = "MARK1 ./..\\up\x001 ./C:x\x001 ./ok\0";
        assert_eq!(selected(listing, HostOs::MacOs).files.len(), 3);
        assert_eq!(selected(listing, HostOs::Windows).files, [remote("ok", 1)]);
    }

    #[test]
    fn files_that_are_too_large_together_are_left_out() {
        let listing = format!("MARK{} ./a\x001 ./b\x000 ./c\0", 256 * 1024 * 1024);
        let selection = selected(&listing, HostOs::Linux);
        assert_eq!((selection.files.len(), selection.left_out), (1, Some("b".to_owned())));
    }

    #[test]
    fn an_answer_may_be_as_long_as_the_files_in_it() {
        let noise = 1024 * 1024;
        assert_eq!(transfer_limit(&[], "MARK"), noise);
        assert_eq!(
            transfer_limit(&[remote("a", 57), remote("b", 0)], "MARK"),
            noise + 76 + 1 + 1 + 4 + 1 + 4
        );
    }

    #[test]
    fn a_wrong_answer_is_an_error_and_a_long_one_is_cut() {
        let folder = TempDir::new().unwrap();
        let os = FaultyOs::new();
        let files = [remote("a", 1), remote("b", 1)];
        let written = |sent: &str| write(&os, sent, "MARK", &files, folder.path(), 3);
        let why = written("MARKQQ==MARK").unwrap_err();
        assert!(why.contains('1') && why.contains('2'), "{why}");
        let why = written("MARKQQ==MARK!MARK").unwrap_err();
        assert_eq!(why, "the guest sent artifact b unreadably");
        assert_eq!(written("noiseMARKQQ\n==MARKQUJDMARK"), Ok(vec!["a".to_owned()]));
        os.fail(Call::Rename, 1, std::io::ErrorKind::PermissionDenied);
        assert!(written("MARKQQ==MARKQQ==MARK").is_err());
    }
}

/// The scripts, in a shell of this machine that takes a folder for the home of the container.
#[cfg(unix)]
mod scripts {
    use kinhin_core::command::{Reach, SystemRunner};

    use super::super::files::{fetch_script, list_script, select, write};
    use super::super::script;
    use super::super::script::WORK;
    use super::*;

    struct Home(TempDir);

    impl Home {
        fn new() -> Self {
            let home = Self(TempDir::new().unwrap());
            fs::create_dir(home.0.path().join("kinhin-task")).unwrap();
            home
        }

        async fn run(&self, script: String) -> ShellResult {
            let home = format!("HOME={}", self.0.path().display());
            let command = Command {
                input: Some(Secret::new(script.into_bytes())),
                ..Command::new("/usr/bin/env", ["-i", &home, "PATH=/usr/bin:/bin", "/bin/bash", "-s"])
            };
            let runner = SystemRunner::new(Reach::Process);
            runner.run(&command, &CancellationToken::new()).await.unwrap()
        }
    }

    #[tokio::test]
    async fn the_command_gets_its_variables_and_files() {
        let home = Home::new();
        let mut asked = attempt();
        asked.task.run = "cat\npwd | sed 's|.*/||'\necho \"$KEY $KINHIN_TASK $KINHIN_TASK_RUN_ID $KINHIN_TASK_ATTEMPT\"\n\
                          od -An -c \"$KINHIN_SECRETS_DIR/BIN\" | tr -d ' \\n'; echo\ncat \"$KINHIN_SECRETS_DIR/KEY\" >&2\nexit 4"
            .to_owned();
        let result = home.run(script::of(&asked)).await;
        let expected = "kinhin-task\nit's nightly 0a1b2c3d 2\na\\\\0b\nit's";
        assert_eq!(
            (result.exit_code, result.stdout.as_str(), result.stderr.as_str()),
            (4, expected, "")
        );
        assert!(!home.0.path().join("kinhin-secrets").exists());
        asked.secrets.clear();
        asked.task.run = "echo ${KINHIN_SECRETS_DIR-none}".to_owned();
        assert_eq!(home.run(script::of(&asked)).await.stdout, "none\n");
    }

    #[tokio::test]
    async fn files_are_listed_and_sent_unless_their_folder_is_a_link() {
        let home = Home::new();
        let work = home.0.path().join("kinhin-task");
        fs::create_dir_all(work.join("a/.git")).unwrap();
        for (path, text) in [("a/it's", "one"), ("a/.git/x", "no"), ("b", "two\n")] {
            fs::write(work.join(path), text).unwrap();
        }
        let list = home.run(list_script(WORK, "MARK")).await.stdout;
        let selection = select(&list, "MARK", &["*".to_owned()], HostOs::Linux);
        let sent = home.run(fetch_script(WORK, &selection.files, "MARK")).await.stdout;
        let kept = TempDir::new().unwrap();
        let written = write(&FaultyOs::new(), &sent, "MARK", &selection.files, kept.path(), 100);
        assert_eq!(written, Ok(vec!["a/it's".to_owned(), "b".to_owned()]));
        assert_eq!(fs::read_to_string(kept.path().join("b")).unwrap(), "two\n");

        fs::rename(&work, home.0.path().join("elsewhere")).unwrap();
        std::os::unix::fs::symlink(home.0.path().join("elsewhere"), &work).unwrap();
        assert_eq!(home.run(list_script(WORK, "MARK")).await.stdout, "MARK");
        assert_eq!(
            home.run(fetch_script(WORK, &selection.files, "MARK")).await.exit_code,
            1
        );
    }
}
