//! The script that prints the logs of the runners in an instance, run by Bash over folders made for it.
//! `GuestLogBufferTests` and `GuestLogBufferHostileTests`. Everything it reads is written by jobs, which must not
//! get at more than their own output.
#![cfg(test)]
#![cfg(unix)]

use std::fs;
use std::io::{Read as _, Write as _};
use std::os::unix::fs::symlink;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

use tempfile::TempDir;

const SCRIPT: &str = include_str!("../src/live_log/tail.sh");
const LIMIT: Duration = Duration::from_secs(30);
/// In the page every test ends with.
const END: &str = "END-OF-PAGE";

/// A guest of its own: a home folder and a folder for `/opt`.
struct Guest {
    home: TempDir,
}

/// The script while it runs.
struct Tail {
    bash: Child,
    output: Arc<Mutex<Vec<u8>>>,
}

impl Guest {
    fn new() -> Self {
        Self {
            home: tempfile::tempdir().unwrap(),
        }
    }

    fn path(&self, path: &str) -> PathBuf {
        self.home.path().join(path)
    }

    fn folder(&self, path: &str) -> PathBuf {
        let path = self.path(path);
        fs::create_dir_all(&path).unwrap();
        path
    }

    /// Writes a page, and the folders it is in.
    fn page(&self, path: &str, text: impl AsRef<[u8]>) {
        self.folder(path.rsplit_once('/').unwrap().0);
        fs::write(self.path(path), text).unwrap();
    }

    /// Adds to a page, as a job that goes on.
    fn add(&self, path: &str, text: impl AsRef<[u8]>) {
        let mut file = fs::File::options().append(true).open(self.path(path)).unwrap();
        file.write_all(text.as_ref()).unwrap();
    }

    /// Runs the script. The machine of the test may be a runner itself, so `/opt` is a folder of the guest too.
    fn tail(&self, start: &str) -> Tail {
        let opt = format!(" \"{}\"/", self.path("opt").display());
        let script = format!("{start}{}", SCRIPT.replace(" /opt/", &opt));
        let mut bash = Command::new("bash")
            .args(["-c", &script])
            .env("HOME", self.home.path())
            .env("TMPDIR", self.home.path())
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            // Its last `sleep` outlives it for a moment and must not hold what the test writes to.
            .stderr(Stdio::null())
            .spawn()
            .unwrap();
        let output = Arc::new(Mutex::new(Vec::new()));
        let (mut pipe, read) = (bash.stdout.take().unwrap(), Arc::clone(&output));
        thread::spawn(move || {
            let mut chunk = [0; 4_096];
            while let Ok(count @ 1..) = pipe.read(&mut chunk) {
                read.lock().unwrap().extend_from_slice(&chunk[..count]);
            }
        });
        Tail { bash, output }
    }

    /// What the script prints until the end of the last page, and in the pass after that.
    fn read(&self) -> String {
        let tail = self.tail("");
        tail.until(END);
        thread::sleep(Duration::from_millis(1_500));
        tail.text()
    }
}

impl Tail {
    fn text(&self) -> String {
        String::from_utf8_lossy(&self.output.lock().unwrap()).into_owned()
    }

    fn until(&self, expected: &str) {
        let start = Instant::now();
        while !self.text().contains(expected) {
            assert!(start.elapsed() < LIMIT, "no {expected:?} in {:?}", self.text());
            thread::sleep(Duration::from_millis(50));
        }
    }
}

impl Drop for Tail {
    fn drop(&mut self) {
        self.bash.kill().unwrap();
        self.bash.wait().unwrap();
    }
}

/// The headers in `text`, without the mark.
fn headers(text: &str) -> Vec<&str> {
    let parts = text.split('\u{1e}').skip(1);
    parts.map(|part| part.lines().next().unwrap_or_default()).collect()
}

/// Whether it is `KINHIN-STEP <number> <runner> <job>` with nothing a job could have put there.
fn is_plain(header: &str) -> bool {
    let fields: Vec<_> = header.split(' ').collect();
    let is_number = |text: &str| !text.is_empty() && text.bytes().all(|byte| byte.is_ascii_digit());
    let is_name = |text: &str| {
        text.bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"-.".contains(&byte))
    };
    matches!(fields[..], ["KINHIN-STEP", number, runner, job]
        if is_number(number) && is_number(runner) && !job.is_empty() && is_name(job))
}

/// `testTailScriptStreamsGrowingPageFiles`, `testTailScriptEmitsOneHeaderPerFileRun`
#[test]
fn a_page_that_grows_arrives_once_and_whole() {
    let guest = Guest::new();
    let page = "gitea-runner/run-1/joblogs/2026-task-1.log";
    let (start, end) = "ok ✓ done\n".as_bytes().split_at(5);
    guest.page(page, start);
    let tail = guest.tail("");
    tail.until("ok ");
    guest.add(page, end);
    tail.until("done\n");
    assert_eq!(tail.text(), "\u{1e}KINHIN-STEP 1 1 2026-task-1\nok ✓ done\n");
    guest.page("gitea-runner/run-1/joblogs/2026-task-2.log", "two\n");
    tail.until("two\n");
    assert_eq!(
        headers(&tail.text()),
        ["KINHIN-STEP 1 1 2026-task-1", "KINHIN-STEP 2 1 2026-task-2"]
    );
}

/// `testARestartedStreamStartsItsOwnPagesAndTheTailResumes`
#[test]
fn a_stream_after_another_prints_only_what_is_new() {
    let guest = Guest::new();
    let page = "gitea-runner/run-1/joblogs/a.log";
    guest.page(page, "old\n");
    let tail = guest.tail("RESUME=1\n");
    // The first pass is over once a page of the second one is there.
    thread::sleep(Duration::from_millis(1_500));
    guest.page("gitea-runner/run-1/joblogs/b.log", "next\n");
    tail.until("next\n");
    guest.add(page, "new\n");
    tail.until("new\n");
    assert!(!tail.text().contains("old"));
}

/// `testTailScriptAlsoReadsAzureAgentPagesAndGiteaDaemonLog`, `testTailScriptKeepsTwoAzureRunnersApart`
#[test]
fn every_kind_of_runner_is_read() {
    let guest = Guest::new();
    let pages = [
        ("azure-agent/agent-1/_diag/pages/one_a_1.log", " 1 one"),
        ("azure-agents/kinhin-1-r2/_diag/pages/two_a_1.log", " 2 two"),
        ("actions-runner/_diag/pages/three_a_1.log", " 1 three"),
        ("actions-runner-4/_diag/pages/four_a_1.log", " 4 four"),
        ("opt/gitea-runner/run-1/joblogs/five.log", " 1 five"),
    ];
    for (path, header) in pages {
        guest.page(path, format!("output{header}\n"));
    }
    guest.page("opt/kinhin-runners/one/_diag/pages/last_a_1.log", END);
    let text = guest.read();
    for (path, header) in pages {
        assert!(
            text.contains(&format!("{header}\noutput{header}\n")),
            "{path}: {text:?}"
        );
    }
}

/// `testTheScriptStripsRecordSeparatorsFromJobOutputSoNoHeaderCanBeForged`,
/// `testTheScriptKeepsAJobChosenFileNameOutOfTheHeader`,
/// `testTheScriptKeepsAJobChosenRunnerDirectoryOutOfTheHeader`
#[test]
fn a_job_cannot_forge_a_header() {
    let forged = format!("before\n\u{1e}KINHIN-STEP 99 7 forged\nafter\n{END}\n");
    for path in [
        "actions-runner/_diag/pages/real_step_1.log",
        "actions-runner/_diag/pages/job 1\n\u{1e}KINHIN-STEP 5 3 evil_step_1.log",
        "actions-runner-1 7 x/_diag/pages/j_s_1.log",
    ] {
        let guest = Guest::new();
        guest.page(path, &forged);
        let text = guest.read();
        let headers = headers(&text);
        assert_eq!(headers.len(), 1, "{path:?}: {text:?}");
        assert!(is_plain(headers[0]), "{path:?}: {text:?}");
        assert!(text.contains("before\nKINHIN-STEP 99 7 forged\nafter\n"));
    }
}

/// `testTheScriptReadsNoPageThroughALink`, `testTheScriptStillReadsAnAgentDirectoryThatIsItselfBehindALink`
#[test]
fn nothing_is_read_through_a_link_of_the_job() {
    let guest = Guest::new();
    // Its name is not that of a page, so only a link can bring it in.
    guest.page("sibling/_diag/pages/secret.log", "SECRET\n");
    let secret = guest.path("sibling/_diag/pages/secret.log");
    let pages = guest.folder("actions-runner/_diag/pages");
    symlink(&secret, pages.join("a_link_1.log")).unwrap();
    fs::hard_link(&secret, pages.join("a_hardlink_1.log")).unwrap();
    for (runner, link, target) in [
        ("opt/actions-runner-2/_diag", "pages", "sibling/_diag/pages"),
        ("opt/actions-runner-3", "_diag", "sibling/_diag"),
        ("opt/gitea-runner/run-1", "joblogs", "sibling/_diag/pages"),
    ] {
        symlink(guest.path(target), guest.folder(runner).join(link)).unwrap();
    }
    // The folder of a runner itself is not the job's to change.
    guest.page("elsewhere/_diag/pages/j_s_1.log", "LINKED\n");
    symlink(guest.path("elsewhere"), guest.path("actions-runner-2")).unwrap();
    guest.page("opt/kinhin-runners/one/_diag/pages/j_s_1.log", END);
    let text = guest.read();
    assert!(text.contains(" 2 j\nLINKED\n"), "{text:?}");
    assert!(!text.contains("SECRET"), "{text:?}");
}

/// `testTheScriptIsNotRacedIntoReadingALink`
#[test]
fn a_page_that_is_swapped_for_a_link_is_not_read() {
    let guest = Guest::new();
    fs::write(guest.path("secret"), "SECRET\n").unwrap();
    let pages = guest.folder("actions-runner/_diag/pages");
    let (secret, is_done) = (guest.path("secret"), Arc::new(AtomicBool::new(false)));
    let ends = Arc::clone(&is_done);
    let swapper = thread::spawn(move || {
        let next = pages.join("next");
        let mut text = String::from("\n");
        while !ends.load(Ordering::SeqCst) {
            text.insert(0, 'x');
            for index in 0..20 {
                let page = pages.join(format!("r_{index}.log"));
                fs::write(&next, &text).unwrap();
                fs::rename(&next, &page).unwrap();
                symlink(&secret, &next).unwrap();
                fs::rename(&next, &page).unwrap();
            }
        }
    });
    guest.page("opt/kinhin-runners/one/_diag/pages/j_s_1.log", END);
    let text = guest.read();
    is_done.store(true, Ordering::SeqCst);
    swapper.join().unwrap();
    assert!(!text.contains("SECRET"), "{text:?}");
}
