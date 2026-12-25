//! What `tart list` says, and how long that is good for. `TartController+List.swift` and `TartListCache.swift`.
//!
//! The command is not a cheap one: it looks into the disk of every VM, and on macOS 27.2 each look leaves objects behind in
//! the kernel. A Mac whose daemon asked in every pass ran out of kernel memory after 41 hours. So callers share one
//! answer for a while.

use std::future::Future;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use kinhin_domain::RuntimeError;
use serde::Deserialize;
use serde_json::Value;
use tokio::sync::OnceCell;
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::{COMMAND, TartRuntime};
use crate::Error;

/// Less than the usual time between two passes of the fleet, so none acts on the answer of the one before. It is time that
/// the Mac was awake: its VMs sleep with it.
const MAX_AGE: Duration = Duration::from_secs(10);

/// A VM or an image: Tart does not tell them apart.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Vm {
    pub(super) name: String,
    state: String,
    /// The size of its virtual disk.
    disk_gb: Option<i64>,
    /// What it takes of the disk of the Mac.
    pub(super) size_gb: Option<i64>,
}

impl Vm {
    pub(super) const fn disk(&self) -> Option<i64> {
        self.disk_gb
    }

    pub(super) fn is_running(&self) -> bool {
        self.state.eq_ignore_ascii_case("running")
    }
}

/// An entry of `tart list --format json`.
#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct Entry {
    name: String,
    state: String,
    disk: Option<i64>,
    /// What it takes of the disk, or the virtual size where the next one is there.
    size: Option<i64>,
    size_on_disk: Option<i64>,
}

impl From<Entry> for Vm {
    fn from(entry: Entry) -> Self {
        Self {
            name: entry.name,
            state: entry.state,
            disk_gb: entry.disk,
            size_gb: entry.size_on_disk.or(entry.size),
        }
    }
}

fn parse_json(text: &str) -> serde_json::Result<Vec<Vm>> {
    let entries = serde_json::from_str::<Vec<Entry>>(text)?;
    Ok(entries.into_iter().map(Vm::from).collect())
}

/// Lines of name, source and state between tabs, as an older Tart writes them. A newer one writes names alone, which
/// say nothing about the state.
fn parse_table(text: &str) -> Vec<Vm> {
    let row = |line: &str| {
        let (name, rest) = line.split_once('\t')?;
        let state = rest.split('\t').nth(1)?;
        Some(Vm {
            name: name.trim().to_owned(),
            state: state.trim().to_owned(),
            disk_gb: None,
            size_gb: None,
        })
    };
    text.lines().filter_map(row).collect()
}

/// The system in the answer of `tart get --format json`, in small letters.
pub(super) fn system(text: &str) -> Option<String> {
    let answer = serde_json::from_str::<Value>(text).ok()?;
    answer.get("OS")?.as_str().map(str::to_lowercase)
}

impl TartRuntime {
    pub(super) async fn read_list(&self, cancel: &CancellationToken) -> Result<Arc<[Vm]>, RuntimeError> {
        let tool = self.tool()?;
        let json = tool
            .run(&tool.command(["list", "--format", "json"], COMMAND), cancel)
            .await?;
        let problem = if json.succeeded() {
            match parse_json(&json.stdout) {
                Ok(vms) => return Ok(vms.into()),
                Err(error) => error.to_string(),
            }
        } else {
            tool.excerpt(&json)
        };
        let table = self.tart(["list", "--quiet"], COMMAND, cancel).await?;
        let vms = parse_table(&table.stdout);
        // An answer that nobody can read is not "no VMs": each would count as gone.
        if vms.is_empty() && !table.stdout.trim().is_empty() {
            return Err(Error::CommandFailed {
                what: "tart list".to_owned(),
                detail: format!("could not read the output: {problem}"),
            }
            .into());
        }
        Ok(vms.into())
    }
}

/// One answer, and when it came. Whoever asks first gets it, and the others wait for it. When that one gives up or fails,
/// the next one asks.
type Answer = OnceCell<(Instant, Arc<[Vm]>)>;

/// The last answer. The lock is held only to copy or replace it.
#[derive(Default)]
pub(super) struct ListCache {
    current: Mutex<Arc<Answer>>,
}

impl ListCache {
    /// The answer of `ask`, or that of someone else from a moment ago. Never one from before the VMs were changed.
    pub(super) async fn get<F, A>(&self, ask: A) -> Result<Arc<[Vm]>, RuntimeError>
    where
        F: Future<Output = Result<Arc<[Vm]>, RuntimeError>>,
        A: Fn() -> F,
    {
        loop {
            let answer = self.fresh();
            let ask = || async { ask().await.map(|vms| (Instant::now(), vms)) };
            let (_, vms) = answer.get_or_try_init(ask).await?;
            if Arc::ptr_eq(&answer, &self.current()) {
                return Ok(Arc::clone(vms));
            }
        }
    }

    /// Forgets the answer, also one that is on its way.
    pub(super) fn invalidate(&self) {
        *self.current.lock().unwrap_or_else(PoisonError::into_inner) = Arc::default();
    }

    fn current(&self) -> Arc<Answer> {
        Arc::clone(&self.current.lock().unwrap_or_else(PoisonError::into_inner))
    }

    fn fresh(&self) -> Arc<Answer> {
        let mut current = self.current.lock().unwrap_or_else(PoisonError::into_inner);
        if current.get().is_some_and(|(at, _)| at.elapsed() >= MAX_AGE) {
            *current = Arc::default();
        }
        Arc::clone(&current)
    }
}

#[cfg(test)]
mod tests {
    use std::sync::atomic::{AtomicUsize, Ordering};

    use kinhin_domain::RuntimeError;
    use tokio::sync::Notify;

    use super::*;

    fn vm(name: &str, state: &str, disk_gb: Option<i64>, size_gb: Option<i64>) -> Vm {
        Vm {
            name: name.to_owned(),
            state: state.to_owned(),
            disk_gb,
            size_gb,
        }
    }

    // TartParsingTests.testTartListJSONParsing
    #[test]
    fn the_json_of_older_and_newer_versions_is_read() {
        let json = r#"[
            {"State":"stopped","Disk":50,"Source":"local","Size":40,"Name":"tahoe-base","Running":false},
            {"State":"Running","Disk":50,"Source":"OCI","Size":50,"SizeOnDisk":33,"Name":"ghcr.io/x/y:latest"},
            {"State":"suspended","Name":"bare"}
        ]"#;
        let vms = parse_json(json).unwrap();
        let expected = [
            vm("tahoe-base", "stopped", Some(50), Some(40)),
            vm("ghcr.io/x/y:latest", "Running", Some(50), Some(33)),
            vm("bare", "suspended", None, None),
        ];
        assert_eq!(vms, expected);
        let running: Vec<_> = vms.iter().map(Vm::is_running).collect();
        assert_eq!(running, [false, true, false]);
        assert!(parse_json("tahoe-base\nother").is_err());
    }

    // TartParsingTests.testTartListParsing
    #[test]
    fn a_table_is_read_and_names_alone_are_not() {
        let table = "tahoe-base\tghcr.io/a/b:latest\trunning\t4\t8\t64\n  kinhin-1-ab \ttahoe-base\tsuspended\n";
        let expected = [
            vm("tahoe-base", "running", None, None),
            vm("kinhin-1-ab", "suspended", None, None),
        ];
        assert_eq!(parse_table(table), expected);
        assert_eq!(parse_table("tahoe-base\nother\tlocal\n"), []);
    }

    #[test]
    fn the_system_of_a_vm_is_read() {
        let linux = system(r#"{"OS":"Linux","CPU":4}"#);
        assert_eq!(linux.as_deref(), Some("linux"));
        for unknown in ["", "{}", r#"{"OS":4}"#] {
            assert_eq!(system(unknown), None, "{unknown}");
        }
    }

    /// A `tart list` that counts how often it was asked.
    #[derive(Default)]
    struct Asked {
        count: AtomicUsize,
        begun: Notify,
        may_end: Notify,
    }

    impl Asked {
        fn at_once(&self) -> Arc<[Vm]> {
            let count = self.count.fetch_add(1, Ordering::SeqCst) + 1;
            [vm(&count.to_string(), "running", None, None)].into()
        }

        async fn slowly(&self) -> Result<Arc<[Vm]>, RuntimeError> {
            self.begun.notify_one();
            self.may_end.notified().await;
            Ok(self.at_once())
        }
    }

    // TartListCacheTests
    #[tokio::test(start_paused = true)]
    async fn an_answer_serves_for_ten_seconds() {
        let (cache, asked) = (ListCache::default(), Asked::default());
        let get = async || {
            cache.get(|| async { Ok(asked.at_once()) }).await.unwrap()[0]
                .name
                .clone()
        };
        assert_eq!(get().await, "1");
        tokio::time::advance(Duration::from_secs(9)).await;
        assert_eq!(get().await, "1");
        tokio::time::advance(Duration::from_secs(1)).await;
        assert_eq!(get().await, "2");
        cache.invalidate();
        assert_eq!(get().await, "3");
    }

    #[tokio::test]
    async fn callers_share_one_question_and_a_failure_is_not_kept() {
        let (cache, asked) = (ListCache::default(), Asked::default());
        let failed = cache.get(|| async { Err(RuntimeError::StreamUnsupported) }).await;
        assert!(failed.is_err());
        let ask = || asked.slowly();
        let (first, second, ()) = tokio::join!(cache.get(ask), cache.get(ask), async {
            asked.begun.notified().await;
            asked.may_end.notify_one();
        });
        assert_eq!(first.unwrap(), second.unwrap());
        assert_eq!(asked.count.load(Ordering::SeqCst), 1);
    }

    #[tokio::test]
    async fn an_answer_from_before_a_change_is_asked_for_again() {
        let (cache, asked) = (ListCache::default(), Asked::default());
        let (vms, ()) = tokio::join!(cache.get(|| asked.slowly()), async {
            asked.begun.notified().await;
            cache.invalidate();
            asked.may_end.notify_one();
            asked.begun.notified().await;
            asked.may_end.notify_one();
        });
        assert_eq!(vms.unwrap()[0].name, "2");
    }
}
