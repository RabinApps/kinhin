//! What jobs on this machine print, read from the copies the runner agent keeps of their logs. In a container a script
//! does this; the output has the same form as that of the script. And what an agent logged about the jobs of its runner,
//! for a forge that does not tell.

use std::collections::{BTreeMap, VecDeque};
use std::fmt::Write as _;
use std::fs::File;
use std::io::{self, BufRead, BufReader, Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};

use kinhin_bootstrap::{BITBUCKET_LOG_HEADER, BITBUCKET_STEP_LINES, HOST_JOB_LOGS};
use kinhin_core::os::{FileKind, Os};

use super::supervisor::LOG;

/// In place of a script for [`stream_exec`](kinhin_domain::Runtime::stream_exec): all output of the jobs.
pub const HOST_OUTPUT: &str = "kinhin-host-output";
/// The same, without what is in the logs already.
pub const HOST_OUTPUT_AGAIN: &str = "kinhin-host-output again";

/// In place of the script of [`guest_jobs_script`](kinhin_domain::GuestJobsForge::guest_jobs_script), for
/// [`exec_registration`](kinhin_domain::Runtime::exec_registration).
pub const HOST_GUEST_JOBS: &str = "kinhin-host-guest-jobs";
/// The most lines about steps of a runner's log, and the most characters of each. The script in a container has the same.
const STEP_LINES: usize = 60;
const STEP_CHARACTERS: usize = 200;

/// Starts the line that names the log which follows. No job can print it.
const MARK: char = '\u{1e}';
/// The most that is read of a log at once. The rest comes with the next look.
const MAX_BYTES: u64 = 1024 * 1024;
/// Where GitHub's runner writes what a job prints before it uploads it. In parts, for Windows.
const PAGES: &str = if cfg!(windows) { "_diag\\pages" } else { "_diag/pages" };
/// The longest name of a job.
const MAX_JOB: usize = 64;

/// The logs of an instance and how far each was read.
pub(super) struct Tail {
    instance: PathBuf,
    logs: BTreeMap<PathBuf, Log>,
    /// The log that was read last.
    current: Option<PathBuf>,
    /// The logs that are there now count as read.
    skips: bool,
}

/// What the logs of the runners of an instance say about steps, as the script in a container prints it. The first line is
/// how far the times are from UTC: that is what those runners use here.
pub(super) fn guest_jobs(os: &dyn Os, instance: &Path) -> io::Result<String> {
    os.read_dir(instance).map(|runners| {
        let logs = runners
            .iter()
            .filter_map(|runner| File::open(instance.join(runner).join(LOG)).ok());
        let logs = logs.map(|log| step_lines(&mut BufReader::new(log)));
        format!("+0000\n{}", logs.collect::<String>())
    })
}

/// The same for the one `log` of a runner outside its container, whose times are in UTC too.
pub(crate) fn step_log(log: Option<&[u8]>) -> String {
    let lines = log.map(|mut log| step_lines(&mut log)).unwrap_or_default();
    format!("+0000\n{lines}")
}

/// The last lines about steps in a runner's log, below the line that begins a log. They start with their time in brackets.
fn step_lines(log: &mut dyn BufRead) -> String {
    let is_about_step = |line: &String| {
        let message = line.strip_prefix('[').and_then(|line| line.split_once("] "));
        let starts = |(_, message): (&str, &str)| BITBUCKET_STEP_LINES.iter().any(|start| message.starts_with(start));
        message.is_some_and(starts)
    };
    let mut last = VecDeque::new();
    // A log that cannot be read further ends there.
    let lines = log.split(b'\n').map_while(Result::ok);
    let lines = lines.map(|line| String::from_utf8_lossy(&line).chars().take(STEP_CHARACTERS).collect());
    for line in lines.filter(is_about_step) {
        last.push_back(line + "\n");
        if last.len() > STEP_LINES {
            last.pop_front();
        }
    }
    format!("{BITBUCKET_LOG_HEADER}\n{}", last.into_iter().collect::<String>())
}

#[derive(Clone, Copy)]
struct Log {
    number: usize,
    /// How many bytes were read.
    offset: u64,
}

impl Tail {
    pub(super) const fn new(instance: PathBuf, skips: bool) -> Self {
        Self {
            instance,
            logs: BTreeMap::new(),
            current: None,
            skips,
        }
    }

    /// What was added since the last time. A log that cannot be read now is one for the next time.
    pub(super) fn read(&mut self, os: &dyn Os) -> String {
        let mut text = String::new();
        for (runner, path) in logs(os, &self.instance) {
            // A link could lead to a file that is no log.
            let info = os.symlink_metadata(&path).ok();
            let Some(info) = info.filter(|info| info.kind == FileKind::Regular) else {
                continue;
            };
            let next = Log {
                number: self.logs.len() + 1,
                offset: if self.skips { info.size } else { 0 },
            };
            let log = self.logs.entry(path.clone()).or_insert(next);
            let added = whole_characters(added(&path, log.offset).unwrap_or_default());
            if added.is_empty() {
                continue;
            }
            log.offset += u64::try_from(added.len()).unwrap_or_default();
            if self.current.as_ref() != Some(&path) {
                // Writing to a text does not fail.
                let _ = writeln!(text, "{MARK}KINHIN-STEP {} {runner} {}", log.number, job(&path));
                self.current = Some(path);
            }
            text += &String::from_utf8_lossy(&added).replace(MARK, "");
        }
        self.skips = false;
        text
    }
}

/// The logs of each runner of the instance, with the number of the runner.
fn logs(os: &dyn Os, instance: &Path) -> Vec<(usize, PathBuf)> {
    // None for a folder that is not there, or not any more.
    let names = |folder: &Path| {
        let mut names = os.read_dir(folder).unwrap_or_default();
        names.sort();
        names
    };
    let runners = names(instance).into_iter().flat_map(|runner| {
        let name = runner.to_string_lossy();
        let number = name.rsplit('-').next().and_then(|number| number.parse().ok());
        let folder = instance.join(&runner);
        [folder.join(HOST_JOB_LOGS), folder.join(PAGES)].map(|logs| (number.unwrap_or(1), logs))
    });
    let logs = runners.flat_map(|(number, folder)| {
        let logs = names(&folder).into_iter().map(move |name| (number, folder.join(name)));
        logs.filter(|(_, log)| log.extension().is_some_and(|extension| extension == "log"))
    });
    logs.collect()
}

/// What the file holds after `offset`.
fn added(path: &Path, offset: u64) -> io::Result<Vec<u8>> {
    File::open(path).and_then(|mut file| {
        file.seek(SeekFrom::Start(offset)).and_then(|_| {
            let mut bytes = Vec::new();
            file.take(MAX_BYTES).read_to_end(&mut bytes).map(|_| bytes)
        })
    })
}

/// `bytes` without a character at the end of which only the start is there yet.
fn whole_characters(mut bytes: Vec<u8>) -> Vec<u8> {
    let cut = std::str::from_utf8(&bytes)
        .err()
        .filter(|error| error.error_len().is_none());
    bytes.truncate(cut.map_or(bytes.len(), |cut| cut.valid_up_to()));
    bytes
}

/// The job a log belongs to, from its name. Only characters that cannot end the line it goes on.
fn job(log: &Path) -> String {
    let name = log.file_stem().unwrap_or_default().to_string_lossy();
    let name = name.split('_').next().unwrap_or_default();
    let is_plain = |character: &char| character.is_ascii_alphanumeric() || ".-".contains(*character);
    let name: String = name.chars().filter(is_plain).take(MAX_JOB).collect();
    if name.is_empty() { "x".to_owned() } else { name }
}
