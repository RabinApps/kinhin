//! What repositories ask for in their own `.kinhin/config.yml`. `ProjectToolchainSource.swift`.
//!
//! Anybody who can push to a repository writes that file. So it is only read for a project whose entry in the config says
//! `repo_file: true`, [`read_project_file`] takes nothing from it but tools of the catalog and their versions, and it cannot
//! make the engine ask or remember without end: a pass looks at [`MOST`] versions at most and asks for [`READS`] of them.
//! A job from a fork, or one whose forge does not say, gets the file of the default branch of its repository and never one
//! from its own code.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_config::read_project_file;
use kinhin_domain::{ForgeJob, ToolchainsConfig};
use tokio::time::Instant;

use crate::fleet::{Fleet, Forges};
use crate::lock::lock;

/// How long the file of a branch is used, or the reason why one could not be read. That of a commit never changes.
const BRANCH_FRESH: Duration = Duration::from_mins(2);
/// How many files are remembered, and looked at in one pass.
const MOST: usize = 256;
/// How many files one pass asks for. The jobs of the others start as if there were none.
const READS: usize = 32;
/// How much of a problem is shown. It can quote the file.
const SHOWN: usize = 300;

/// The files that were read. The lock is a leaf, held to read or change them.
#[derive(Default)]
pub(crate) struct ProjectFiles {
    known: Mutex<BTreeMap<FileKey, Entry>>,
}

/// Which file of which version of a repository.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub(crate) struct FileKey {
    account: String,
    repository: String,
    version: Version,
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum Version {
    Commit(String),
    Branch(String),
    Default,
}

/// What a file says.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct ProjectFile {
    /// `None` when it asks for none, or cannot be used.
    pub(crate) toolchains: Option<ToolchainsConfig>,
    /// Why it cannot be used.
    pub(crate) problem: Option<String>,
}

struct Entry {
    file: ProjectFile,
    read_at: Instant,
    expires: bool,
}

impl FileKey {
    /// The file that counts for `job` of `account`, whose repository is `repository`.
    pub(crate) fn of(account: &str, repository: &str, job: &ForgeJob) -> Self {
        let trusted = Some(job).filter(|job| !job.is_untrusted());
        let commit = trusted.and_then(|job| job.sha.clone()).map(Version::Commit);
        let branch = || trusted.and_then(|job| job.git_ref.clone()).map(Version::Branch);
        Self {
            account: account.to_owned(),
            repository: repository.to_owned(),
            version: commit.or_else(branch).unwrap_or(Version::Default),
        }
    }

    fn git_ref(&self) -> Option<&str> {
        match &self.version {
            Version::Commit(name) | Version::Branch(name) => Some(name),
            Version::Default => None,
        }
    }
}

impl ProjectFile {
    fn new(repository: &str, contents: Option<&[u8]>) -> Self {
        let found = contents.map_or(Ok(None), read_project_file);
        match found {
            Ok(toolchains) => Self {
                toolchains,
                problem: None,
            },
            Err(error) => Self::unusable(&format!("{repository}: {error}"), " — repo file ignored"),
        }
    }

    fn unusable(why: &str, then: &str) -> Self {
        let plain = why.chars().map(|c| if c.is_control() { ' ' } else { c });
        let mut problem: String = plain.take(SHOWN).collect();
        problem.push_str(then);
        Self {
            toolchains: None,
            problem: Some(problem),
        }
    }
}

impl ProjectFiles {
    /// Forgets what is too old, and says which of `keys` are not known.
    fn missing(&self, keys: &[FileKey]) -> Vec<FileKey> {
        let mut known = lock(&self.known);
        known.retain(|_, entry| !entry.expires || entry.read_at.elapsed() < BRANCH_FRESH);
        let missing = keys.iter().filter(|key| !known.contains_key(key));
        missing.take(READS).cloned().collect()
    }

    /// Remembers `read`, in the place of the oldest that are not among `keys`.
    fn remember(&self, read: Vec<(FileKey, Entry)>, keys: &[FileKey]) {
        let mut known = lock(&self.known);
        known.extend(read);
        let others = known.iter().filter(|(key, _)| !keys.contains(key));
        let mut others: Vec<_> = others.map(|(key, entry)| (entry.read_at, key.clone())).collect();
        others.sort();
        let excess = known.len().saturating_sub(MOST);
        for (_, key) in others.into_iter().take(excess) {
            known.remove(&key);
        }
    }

    fn all(&self, keys: &[FileKey]) -> BTreeMap<FileKey, ProjectFile> {
        let known = lock(&self.known);
        let found = keys
            .iter()
            .filter_map(|key| Some((key.clone(), known.get(key)?.file.clone())));
        found.collect()
    }

    pub(crate) fn clear(&self) {
        lock(&self.known).clear();
    }
}

impl Fleet {
    /// The files that `wanted` names, in the order of the queue, as far as they are known. Asks the forges for those that are
    /// not.
    pub(crate) async fn project_files(&self, forges: &Forges, wanted: Vec<FileKey>) -> BTreeMap<FileKey, ProjectFile> {
        let mut keys = Vec::new();
        for key in wanted {
            if keys.len() < MOST && !keys.contains(&key) {
                keys.push(key);
            }
        }
        let missing = self.files.missing(&keys);
        let forge_of = |key: FileKey| forges.get(&key.account).map(|forge| (key, Arc::clone(forge)));
        let calls = missing.into_iter().filter_map(forge_of).map(|(key, forge)| {
            let (turns, asked) = (Arc::clone(&self.forge_reads), key.clone());
            let call = self.tasks.spawn(async move {
                // Nobody closes the semaphore.
                let _turn = turns.acquire().await;
                forge.project_file(&asked.repository, asked.git_ref()).await
            });
            (key, call)
        });
        let calls: Vec<_> = calls.collect();
        let mut read = Vec::new();
        for (key, call) in calls {
            let answer = match call.await {
                Ok(answer) => answer.map_err(|error| error.to_string()),
                Err(panic) => Err(panic.to_string()),
            };
            let expires = answer.is_err() || !matches!(key.version, Version::Commit(_));
            let repository = &key.repository;
            let file = answer.map_or_else(
                |why| {
                    let why = format!("{repository}: could not read the repo's .kinhin/config.yml: {why}");
                    ProjectFile::unusable(&why, "")
                },
                |contents| ProjectFile::new(repository, contents.as_deref()),
            );
            if let Some(problem) = &file.problem {
                self.warn("engine", problem);
            }
            let read_at = Instant::now();
            read.push((key, Entry { file, read_at, expires }));
        }
        self.files.remember(read, &keys);
        self.files.all(&keys)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(name: usize) -> FileKey {
        let job = ForgeJob {
            sha: Some(format!("commit {name}")),
            fork_known: true,
            ..ForgeJob::new("job")
        };
        FileKey::of("main", "acme/api", &job)
    }

    fn entry(expires: bool) -> Entry {
        Entry {
            file: ProjectFile::default(),
            read_at: Instant::now(),
            expires,
        }
    }

    #[test]
    fn the_newest_version_that_can_be_trusted_counts() {
        let version = |change: &dyn Fn(&mut ForgeJob)| {
            let mut job = ForgeJob {
                sha: Some("commit".to_owned()),
                git_ref: Some("branch".to_owned()),
                fork_known: true,
                ..ForgeJob::new("job")
            };
            change(&mut job);
            FileKey::of("main", "acme/api", &job).git_ref().map(str::to_owned)
        };
        assert_eq!(version(&|_| {}).as_deref(), Some("commit"));
        assert_eq!(version(&|job| job.sha = None).as_deref(), Some("branch"));
        assert_eq!(version(&|job| job.is_fork = true), None);
        assert_eq!(version(&|job| job.fork_known = false), None);
    }

    /// Whoever pushes many commits fills neither the memory nor the queue of questions.
    #[tokio::test(start_paused = true)]
    async fn only_so_many_files_are_asked_for_and_kept() {
        let files = ProjectFiles::default();
        let keys: Vec<_> = (0..MOST).map(key).collect();
        assert_eq!(files.missing(&keys), keys[..READS]);
        files.remember(vec![(key(MOST), entry(false))], &[]);
        tokio::time::advance(Duration::from_secs(1)).await;
        files.remember(vec![(key(MOST + 1), entry(true))], &[]);
        files.remember(
            keys.iter().skip(1).map(|key| (key.clone(), entry(false))).collect(),
            &keys,
        );
        // The older of the two that nobody asks for had to go.
        let both = [key(MOST), key(MOST + 1)];
        assert_eq!(files.all(&both).into_keys().collect::<Vec<_>>(), both[1..]);
        assert_eq!(files.missing(&keys), keys[..1]);
        tokio::time::advance(BRANCH_FRESH).await;
        assert_eq!(files.missing(&both), both);
        assert_eq!(files.all(&keys).len(), MOST - 1);
        files.clear();
        assert!(files.all(&keys).is_empty());
    }

    #[test]
    fn a_problem_is_short_and_one_line() {
        let text = format!("toolchains: {{specs: [\"{}\\n\\e[31m\"]}}", "x".repeat(5_000));
        let problem = ProjectFile::new("acme/api", Some(text.as_bytes())).problem.unwrap();
        assert!(problem.starts_with("acme/api: ") && problem.ends_with(" — repo file ignored"));
        assert!(problem.chars().count() < 350 && !problem.contains(char::is_control));
        assert_eq!(ProjectFile::new("acme/api", None), ProjectFile::default());
        let problem = ProjectFile::unusable("gone\n\u{1b}[31m", "").problem;
        assert_eq!(problem.as_deref(), Some("gone  [31m"));
    }
}
