use std::collections::BTreeMap;
use std::fs;

use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;

use super::*;
use crate::tasks::samples::{lines, log, redactor, task};

struct Rig {
    folder: TempDir,
    os: Arc<FaultyOs>,
    fake: Arc<FakeRunner>,
    executor: HostExecutor,
}

impl Rig {
    /// With a shell that does not run anything.
    fn new(system: HostOs) -> Self {
        let folder = TempDir::new().unwrap();
        let (os, fake) = (Arc::new(FaultyOs::new()), Arc::new(FakeRunner::new()));
        let executor = HostExecutor {
            commands: fake.clone(),
            os: os.clone(),
            system,
            work: folder.path().join("work"),
            home: PathBuf::from("/home/me"),
            supervisor: PathBuf::from("kinhin"),
            log: log(&redactor()),
        };
        Self {
            folder,
            os,
            fake,
            executor,
        }
    }

    async fn start(&self, attempt: Attempt) -> Result<Box<dyn Execution>, StartError> {
        self.executor.start(attempt, &CancellationToken::new()).await
    }
}

fn attempt(run: &str) -> Attempt {
    let key = ("KEY".to_owned(), Secret::new("it's\na secret".to_owned()));
    let mut asked = task("nightly");
    asked.run = "cat; echo done".to_owned();
    Attempt {
        task: asked,
        run: run.to_owned(),
        number: 2,
        environment: BTreeMap::from([key.clone()]),
        secrets: BTreeMap::from([key]),
        notes: tokio::sync::mpsc::unbounded_channel().0,
    }
}

fn ignore(_: &str) {}

fn runs() -> CancellationToken {
    CancellationToken::new()
}

#[tokio::test]
async fn nothing_of_the_task_is_an_argument() {
    let rig = Rig::new(HostOs::Linux);
    let execution = rig.start(attempt("1")).await.unwrap();
    assert_eq!(execution.run(&runs(), &mut ignore).await, Ok(0));
    let path = "PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin";
    let arguments = [
        "/usr/bin/env",
        "-i",
        path,
        "HOME=/home/me",
        "LANG=en_US.UTF-8",
        "/bin/sh",
        "-s",
    ];
    assert_eq!(rig.fake.calls(), [arguments]);
    let mut asked = attempt("2");
    asked.secrets.clear();
    let execution = rig.start(asked).await.unwrap();
    assert_eq!(execution.run(&runs(), &mut ignore).await, Ok(0));
}

/// `powershell.rs` has the script.
#[tokio::test]
async fn on_windows_kinhin_itself_looks_after_the_shell() {
    let rig = Rig::new(HostOs::Windows);
    rig.fake.on(TASK_SUPERVISOR_ARGUMENT, [Reply::says(""), Reply::Hangs]);
    let execution = rig.start(attempt("1")).await.unwrap();
    assert_eq!(execution.run(&runs(), &mut ignore).await, Ok(0));
    let cancel = CancellationToken::new();
    cancel.cancel();
    assert_eq!(execution.run(&cancel, &mut ignore).await, Err(LostError::Cancelled));
    // Nothing is looked for afterwards.
    assert_eq!(rig.fake.calls(), [["kinhin", TASK_SUPERVISOR_ARGUMENT]; 2]);
}

#[tokio::test]
async fn the_folder_of_a_run_is_new_and_goes_with_it() {
    let rig = Rig::new(HostOs::Linux);
    let run = rig.executor.work.join("1");
    fs::create_dir_all(run.join("work")).unwrap();
    fs::write(run.join("work/old"), "").unwrap();
    let execution = rig.start(attempt("1")).await.unwrap();
    assert_eq!(fs::read_dir(run.join("work")).unwrap().count(), 0);
    assert_eq!(fs::read_to_string(run.join("secrets/KEY")).unwrap(), "it's\na secret");
    fs::write(run.join("work/report"), "good").unwrap();
    let kept = rig.folder.path().join("kept");
    let files = execution.collect(&["*".to_owned()], &kept).await;
    assert_eq!(files, Ok(vec!["report".to_owned()]));
    execution.destroy().await.unwrap();
    assert!(!run.exists() && kept.exists());
}

#[tokio::test]
async fn a_folder_that_cannot_be_made_stops_the_try_and_leaves_no_secret() {
    let rig = Rig::new(HostOs::Linux);
    for (call, nth) in [
        (Call::RemoveDirAll, 1),
        (Call::CreateDir, 1),
        // The lock, and the first secret.
        (Call::Open, 1),
        (Call::Open, 2),
    ] {
        fs::create_dir_all(rig.executor.work.join("1")).unwrap();
        rig.os.fail(call, nth, io::ErrorKind::PermissionDenied);
        assert!(rig.start(attempt("1")).await.is_err());
        assert!(!rig.executor.work.join("1/secrets").exists());
        fs::remove_dir_all(&rig.executor.work).unwrap();
    }
}

#[tokio::test]
async fn a_folder_that_cannot_be_removed_is_an_error() {
    let rig = Rig::new(HostOs::Linux);
    let execution = rig.start(attempt("1")).await.unwrap();
    rig.os.fail(Call::RemoveDirAll, 2, io::ErrorKind::PermissionDenied);
    assert!(execution.destroy().await.is_err());
    assert!(!rig.executor.work.join("1/secrets").exists());
}

#[tokio::test]
async fn files_over_the_limit_are_left_out_and_errors_told() {
    let rig = Rig::new(HostOs::Linux);
    let execution = rig.start(attempt("1")).await.unwrap();
    for number in 0..=artifacts::MOST_FILES {
        fs::write(rig.executor.work.join(format!("1/work/{number:04}")), "").unwrap();
    }
    let kept = rig.folder.path().join("kept");
    let files = execution.collect(&["*".to_owned()], &kept).await.unwrap();
    assert_eq!(files.len(), artifacts::MOST_FILES);
    let warning = "artifact limit reached; 1000 and later files were not collected";
    assert_eq!(lines(&rig.executor.log), [warning]);
    // The copies are there already.
    assert!(execution.collect(&["*".to_owned()], &kept).await.is_err());
}

#[tokio::test]
async fn a_shell_that_does_not_start_is_an_error() {
    let rig = Rig::new(HostOs::Linux);
    rig.fake.on("/bin/sh", [Reply::Missing]);
    let execution = rig.start(attempt("1")).await.unwrap();
    let lost = execution.run(&runs(), &mut ignore).await.unwrap_err();
    assert!(lost.to_string().starts_with("Failed to launch process: /usr/bin/env"));
}

/// A run that is cancelled, on a machine where `ps` answers like this.
async fn cancelled(system: HostOs, listings: Vec<Reply>) -> (Vec<Vec<String>>, Vec<String>) {
    let rig = Rig::new(system);
    rig.fake.on("/bin/sh", [Reply::Hangs]);
    rig.fake.on("-o", listings);
    let execution = rig.start(attempt("1a")).await.unwrap();
    let cancel = CancellationToken::new();
    cancel.cancel();
    let ended = execution.run(&cancel, &mut ignore).await;
    assert_eq!(ended, Err(LostError::Cancelled));
    let calls = rig.fake.calls().split_off(1);
    (calls, lines(&rig.executor.log))
}

#[tokio::test]
async fn processes_that_left_the_group_are_killed() {
    let listing = "  7 sleep 60 A=b KINHIN_TASK_RUN_ID=1a C=d\n 8 sleep KINHIN_TASK_RUN_ID=1ab\n9\n";
    let listings = vec![Reply::says(listing), Reply::says("8 sleep")];
    let (calls, logged) = cancelled(HostOs::Linux, listings.clone()).await;
    let list = ["ps", "axeww", "-o", "pid=,args="];
    let kill = ["/bin/sh", "-c", r#"kill -KILL "$@""#, "sh", "7"];
    assert_eq!(calls, [list.to_vec(), kill.to_vec(), list.to_vec()]);
    assert_eq!(logged, Vec::<String>::new());
    let (calls, _) = cancelled(HostOs::MacOs, listings).await;
    assert_eq!(calls.first().unwrap(), &["ps", "-axEww", "-o", "pid=,command="]);
}

#[tokio::test]
async fn processes_that_may_go_on_are_logged() {
    let endless = Reply::says("7 sleep KINHIN_TASK_RUN_ID=1a");
    for (listing, why) in [
        (endless, "they start others all the time"),
        (Reply::fails(1, "TOKEN=x"), "ps ended with 1"),
        (Reply::Missing, "Failed to launch process: ps"),
    ] {
        let (_, logged) = cancelled(HostOs::Linux, vec![listing]).await;
        let expected = format!("processes that run 1a left may go on: {why}");
        assert!(logged.concat().starts_with(&expected));
    }
}

#[tokio::test]
async fn only_the_secrets_of_dead_runs_are_swept() {
    let rig = Rig::new(HostOs::Linux);
    rig.executor.sweep().await;
    let alive = rig.start(attempt("alive")).await.unwrap();
    drop(rig.start(attempt("dead")).await.unwrap());
    let unowned = rig.executor.work.join("unowned/secrets");
    fs::create_dir_all(&unowned).unwrap();
    rig.executor.sweep().await;
    let has_secrets = |run: &str| rig.executor.work.join(run).join("secrets").exists();
    assert!(has_secrets("alive") && !has_secrets("dead") && !unowned.exists());
    assert!(rig.executor.work.join("dead/work").exists());
    drop(alive);
}

#[cfg(unix)]
mod real {
    use kinhin_core::command::{Reach, SystemRunner};

    use super::*;

    async fn run(rig: &mut Rig, script: &str) -> (Result<i32, LostError>, String) {
        let mut asked = attempt("0a1b2c3d");
        asked.task.run = script.to_owned();
        run_attempt(rig, asked).await
    }

    async fn run_attempt(rig: &mut Rig, asked: Attempt) -> (Result<i32, LostError>, String) {
        rig.executor.commands = Arc::new(SystemRunner::new(Reach::Group));
        let execution = rig.start(asked).await.unwrap();
        let mut output = String::new();
        // Stopped when it has printed `stop`, so that no test waits for a time to pass.
        let cancel = CancellationToken::new();
        let mut on_text = |text: &str| {
            output.push_str(text);
            if output.contains("stop") {
                cancel.cancel();
            }
        };
        let ended = execution.run(&cancel, &mut on_text).await;
        execution.destroy().await.unwrap();
        (ended, output)
    }

    #[tokio::test]
    async fn a_script_gets_its_variables_and_files_and_nothing_of_the_daemon() {
        let mut rig = Rig::new(HostOs::Linux);
        let script = "cat\necho \"$KEY\" >&2\ncat \"$KINHIN_SECRETS_DIR/KEY\"\necho\n\
                      echo \"$KINHIN_TASK $KINHIN_TASK_RUN_ID $KINHIN_TASK_ATTEMPT ${CARGO_MANIFEST_DIR-none}\"\nexit 3";
        let (ended, output) = run(&mut rig, script).await;
        assert_eq!(output, "it's\na secret\nit's\na secret\nnightly 0a1b2c3d 2 none\n");
        assert_eq!(ended, Ok(3));
    }

    #[tokio::test]
    async fn a_task_without_secrets_hears_of_no_folder() {
        let mut asked = attempt("1");
        asked.secrets.clear();
        asked.task.run = "echo ${KINHIN_SECRETS_DIR-none}".to_owned();
        let (ended, output) = run_attempt(&mut Rig::new(HostOs::Linux), asked).await;
        assert_eq!((ended, output.as_str()), (Ok(0), "none\n"));
    }

    #[tokio::test]
    async fn a_cancelled_run_ends_with_all_it_started() {
        let mut rig = Rig::new(HostOs::Linux);
        let (ended, _) = run(&mut rig, "sleep 600 & echo stop; wait").await;
        assert_eq!(ended, Err(LostError::Cancelled));
        assert_eq!(lines(&rig.executor.log), Vec::<String>::new());
    }

    /// Not on macOS, which has no `setsid` and does not show the variables of its own programs.
    #[cfg(target_os = "linux")]
    #[tokio::test]
    async fn one_that_left_the_group_ends_too() {
        let mut rig = Rig::new(HostOs::Linux);
        let file = rig.folder.path().join("pid");
        let script = format!(
            "setsid sh -c 'echo $$ >{0}.new; mv {0}.new {0}; exec sleep 600' &\n\
            while ! [ -e {0} ]; do :; done; echo stop; wait",
            file.display()
        );
        let (ended, _) = run(&mut rig, &script).await;
        assert_eq!(ended, Err(LostError::Cancelled));
        let id = fs::read_to_string(file).unwrap();
        let stat = fs::read_to_string(format!("/proc/{}/stat", id.trim())).unwrap_or_default();
        // Nobody may have asked how it ended yet, so it can still be there, as a zombie.
        assert!(stat.split(") ").nth(1).unwrap_or("Z").starts_with('Z'));
    }
}
