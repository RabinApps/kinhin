//! Whole passes of the Swift engine, made again here: the same config and the same queues have to give the same runners.
//!
//! `Tests/Fixtures/decisions/engine.jsonl` is from `DecisionCorpusTests.swift`, which also makes sure that Swift still does
//! what is in it. [`Deviation`] lists what Rust does otherwise on purpose; anything else is a bug here.

use std::cell::Cell;
use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Debug;
use std::path::Path;
use std::sync::atomic::Ordering;

use kinhin_domain::{ForgeJob, HostOs, JobCorrelation, ReferenceDate, RuntimeId, VmRecord};
use kinhin_fleet::FleetStatus;
use kinhin_testkit::forge::ForgeOperation;
use serde::Deserialize;

use crate::world::{Mode, Setup, World};

/// The differences a failure shows. More of them say nothing new.
const SHOWN: usize = 10;

/// The first pass of a new engine.
#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Pass {
    name: String,
    config: String,
    os: String,
    old_servers: BTreeSet<String>,
    linux_images: BTreeSet<String>,
    #[serde(rename = "freeDiskGB")]
    free_disk_gb: u32,
    trace: Vec<Line>,
}

#[derive(Deserialize)]
struct Line {
    v: u32,
    #[serde(flatten)]
    decision: Decision,
}

#[derive(Deserialize)]
#[serde(tag = "kind", content = "body", rename_all = "camelCase")]
enum Decision {
    Queue(Queue),
    Start(Start),
    Skip(Skip),
}

#[derive(Clone, Deserialize)]
#[serde(deny_unknown_fields)]
struct Queue {
    accounts: Vec<Account>,
    placed: Vec<Place>,
}

#[derive(Clone, Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Account {
    #[serde(rename = "account")]
    name: String,
    /// The kind of server, which is in the config too.
    #[serde(rename = "forge")]
    _forge: String,
    #[serde(default)]
    org_scope: bool,
    refused: Option<String>,
    jobs: Vec<Job>,
}

#[derive(Clone, Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Job {
    name: String,
    id: Option<String>,
    repo: Option<String>,
    workflow: Option<String>,
    labels: Option<Vec<String>>,
    enqueued_at: Option<ReferenceDate>,
}

impl Job {
    /// Whether it asks for one of `labels`.
    fn asks_for(&self, labels: &BTreeSet<&str>) -> bool {
        let mut asked = self.labels.iter().flatten();
        asked.any(|label| labels.contains(label.as_str()))
    }
}

impl Pass {
    /// The labels that the container pools have of their own. With `only_off` those of pools that are switched off.
    fn pool_labels(&self, only_off: bool) -> BTreeSet<&str> {
        // Each pool is a line of its own here: `small: {cpus: 2, memory_gb: 4, labels: [small], max: 2}`.
        let pools = self.config.lines().filter(|line| line.contains(": {"));
        let pools = pools.filter(|line| !only_off || line.contains("enabled: false"));
        let labels = pools.filter_map(|line| line.split_once("labels: [")?.1.split_once(']'));
        labels.flat_map(|(labels, _)| labels.split(", ")).collect()
    }
}

impl From<Job> for ForgeJob {
    fn from(job: Job) -> Self {
        Self {
            repository: job.repo,
            labels: job.labels,
            correlation: Some(JobCorrelation {
                job_id: job.id,
                workflow: job.workflow,
                enqueued_at: job.enqueued_at.map(ReferenceDate::timestamp),
                ..JobCorrelation::default()
            }),
            ..Self::new(job.name)
        }
    }
}

/// Where a job is to run.
#[derive(Clone, Debug, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
struct Place {
    account: String,
    id: String,
    runtime: String,
    image: Option<String>,
    pool: Option<String>,
    refused: Option<String>,
}

impl Place {
    /// Whether it is the place of `job`, which has an id or is named by what it is.
    fn is_of(&self, job: &Job) -> bool {
        match &job.id {
            Some(id) => self.id.ends_with(&format!("#{id}")),
            None => self.id.contains(&format!("/{}[", job.name)) || self.id.ends_with(&format!("/{}", job.name)),
        }
    }
}

/// An instance that starts, and what it is built with.
#[derive(Clone, Debug, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Start {
    account: Option<String>,
    runtime: String,
    image: Option<String>,
    pool: Option<String>,
    /// Whether it is one of `min_runners` or a warm pool, which `VmRecord` does not say.
    #[serde(default, rename = "idle")]
    is_idle: bool,
    isolation: Option<String>,
    runners: Option<i64>,
    softnet: Option<bool>,
    sandbox: Option<bool>,
    runner_sudo: Option<bool>,
    outside_runner: Option<bool>,
    cpus: Option<i64>,
    #[serde(rename = "memoryGB")]
    memory_gb: Option<i64>,
    labels: Option<Vec<String>>,
}

/// An instance that was planned and does not start.
#[derive(Clone, Deserialize)]
struct Skip {
    reason: String,
}

impl Start {
    /// Without what the two write down differently.
    fn plain(mut self) -> Self {
        self.is_idle = false;
        // Swift writes these for a warm VM too, which has no runner yet.
        self.labels = self.labels.filter(|_| self.account.is_some()).map(|mut labels| {
            // The fixture leaves them out, as they are those of the machine that recorded it.
            labels.retain(|label| !["arm64", "x64"].contains(&label.as_str()));
            labels.sort();
            labels
        });
        // Nothing keeps in what runs on the machine itself. Swift says nothing there, and Rust says no.
        if self.runtime == "host" {
            for guard in [&mut self.softnet, &mut self.sandbox, &mut self.runner_sudo] {
                guard.take_if(|is_on| !*is_on);
            }
        }
        self
    }

    fn has(&self, asked: &[String]) -> bool {
        let own = self.labels.as_deref().unwrap_or_default();
        asked.iter().all(|label| own.contains(label))
    }

    fn is_macos_vm(&self, pass: &Pass) -> bool {
        self.runtime == "tart" && !pass.linux_images.contains(self.image.as_deref().unwrap_or("base"))
    }
}

impl From<VmRecord> for Start {
    fn from(record: VmRecord) -> Self {
        Self {
            account: record.platform,
            runtime: record.runtime.unwrap(),
            image: record.image,
            pool: record.pool,
            is_idle: false,
            isolation: record.isolation,
            runners: record.runners,
            softnet: record.softnet,
            sandbox: record.sandbox,
            runner_sudo: record.runner_sudo,
            outside_runner: record.outside_runner,
            cpus: record.cpus,
            memory_gb: record.memory_gb,
            labels: record.registered_labels,
        }
        .plain()
    }
}

/// What Rust does otherwise than Swift on purpose. "Shadow, cutover and rollback" in
/// `docs/plans/rust-flutter/06-fleet-engine.md` has the reasons.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum Deviation {
    /// macOS runs no third macOS VM, and Swift starts one that fails.
    ThirdMacosVm,
    /// Swift starts a runner for a job that asks for a label which this runner does not have.
    RunnerThatCannotTakeTheJob,
    /// And where another pool has that label, Rust starts one there.
    JobGoesToThePoolWithItsLabels,
    /// Rust cannot keep the runner of a strict Bitbucket job outside a VM or an Apple container yet, and refuses it.
    BitbucketOutsideRunner,
}

/// What one pass of Rust had that Swift's did not, and the other way round.
#[derive(Default)]
struct Outcome {
    deviations: Vec<Deviation>,
    differences: Vec<String>,
}

impl Outcome {
    fn compare<T: Debug + PartialEq>(&mut self, what: &str, swift: &T, rust: &T) {
        if swift != rust {
            self.differences
                .push(format!("{what}\n    swift: {swift:?}\n    rust:  {rust:?}"));
        }
    }

    /// Compares what started, in any order. `hopeless` are the jobs with their labels that no runner takes where Swift
    /// puts them.
    fn compare_starts(
        &mut self,
        pass: &Pass,
        mut hopeless: Vec<(&Place, Vec<String>)>,
        swift: &[Start],
        rust: &[Start],
    ) {
        let mut elsewhere = hopeless.clone();
        let mut only_rust = rust.to_vec();
        let mut only_swift = Vec::new();
        for start in swift {
            match only_rust.iter().position(|other| other == start) {
                Some(same) => drop(only_rust.swap_remove(same)),
                None => only_swift.push(start),
            }
        }
        let macos_vms = rust.iter().filter(|start| start.is_macos_vm(pass)).count();
        let mut freed = 0;
        for start in only_swift {
            let is_for = |place: &Place| {
                (Some(&place.account), &place.runtime, &place.pool)
                    == (start.account.as_ref(), &start.runtime, &start.pool)
            };
            let deviation = if start.outside_runner == Some(true) && start.runtime != "docker" {
                Deviation::BitbucketOutsideRunner
            } else if let Some(job) = hopeless
                .iter()
                .position(|(place, asked)| is_for(place) && !start.has(asked))
            {
                hopeless.swap_remove(job);
                Deviation::RunnerThatCannotTakeTheJob
            } else if start.is_macos_vm(pass) && macos_vms == 2 {
                Deviation::ThirdMacosVm
            } else {
                self.differences.push(format!("only swift starts {start:?}"));
                continue;
            };
            self.deviations.push(deviation);
            freed += 1;
        }
        // Another account may get the room of what Rust does not start.
        for start in only_rust {
            let takes = |(place, asked): &&(&Place, Vec<String>)| {
                Some(&place.account) == start.account.as_ref() && start.has(asked)
            };
            if let Some(job) = elsewhere.iter().position(|job| takes(&job)) {
                elsewhere.swap_remove(job);
                self.deviations.push(Deviation::JobGoesToThePoolWithItsLabels);
            } else if freed > 0 {
                freed -= 1;
            } else {
                self.differences.push(format!("only rust starts {start:?}"));
            }
        }
    }
}

fn passes() -> Vec<Pass> {
    let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/decisions/engine.jsonl");
    let path = std::env::var_os("KINHIN_REPLAY_PASSES").map_or(fixture, Into::into);
    let text = std::fs::read_to_string(path).unwrap();
    text.lines().map(|line| serde_json::from_str(line).unwrap()).collect()
}

fn leak(text: &str) -> &'static str {
    Box::leak(text.to_owned().into_boxed_str())
}

/// A new engine with the queues of `queue`, which has not started.
fn engine(pass: &Pass, queue: &Queue) -> World {
    let scope = |account: &Account| if account.org_scope { "acme" } else { "acme/api" };
    let accounts = queue.accounts.iter();
    let accounts = accounts.map(|account| (leak(&account.name), scope(account)));
    let os = if pass.os == "macos" {
        HostOs::MacOs
    } else {
        HostOs::Linux
    };
    let setup = Setup::new(Mode::Paused).whole(pass.config.clone(), os, accounts.collect());
    let world = setup.build();
    world.disk_gb.store(pass.free_disk_gb, Ordering::SeqCst);
    if let Some(tart) = &world.tart {
        tart.linux_images.lock().unwrap().clone_from(&pass.linux_images);
    }
    for account in &queue.accounts {
        let forge = world.account(&account.name);
        let is_old = pass.old_servers.contains(&account.name);
        forge.fake().set_limited_to_one_job(Some(!is_old));
        forge.covers_many.store(account.org_scope, Ordering::SeqCst);
        forge.queue_jobs(account.jobs.iter().cloned().map(ForgeJob::from).collect());
    }
    world
}

/// The reason in the text of a refusal. What helps, which follows, is not the same on every system.
fn reason(text: &str) -> String {
    text.split(". ").next().unwrap_or_default().to_owned()
}

/// Makes `pass` again and compares what comes of it.
async fn replay(pass: &Pass) -> Outcome {
    let (mut queue, mut starts, mut skips) = (None, Vec::new(), BTreeSet::new());
    for line in &pass.trace {
        assert_eq!(line.v, 1);
        match &line.decision {
            Decision::Queue(read) => queue = Some(read.clone()),
            Decision::Start(start) => starts.push(start.clone().plain()),
            Decision::Skip(skip) => drop(skips.insert(skip.reason.clone())),
        }
    }
    let queue = queue.unwrap();
    let world = engine(pass, &queue);
    world.engine.start().await.unwrap();
    // The queue is there a moment before the instances are. The next look at it comes after them.
    world
        .until_so("the first pass", |status| status.queue_polled_at.is_some())
        .await;
    let first = world.engine.status().queue_polled_at.unwrap();
    let polls = || world.forge().control().count(ForgeOperation::QueuedJobs);
    let has_room = Cell::new(true);
    let is_second = |status: &FleetStatus| {
        has_room.set(has_room.get() && status.disk_pressure_notice.is_none());
        polls() > 1
    };
    world.until_so("the second pass", is_second).await;
    let status = world.engine.status();
    let mut outcome = Outcome::default();

    // Where the jobs run. No runner takes the `hopeless` ones where Swift puts them.
    let (of_pools, off) = (pass.pool_labels(false), pass.pool_labels(true));
    let mut hopeless = Vec::new();
    outcome.compare("how many jobs wait", &queue.placed.len(), &status.queued_jobs.len());
    for (place, rust) in queue.placed.iter().zip(&status.queued_jobs) {
        outcome.compare(
            "which job is next",
            &(&place.account, &place.id),
            &(&rust.account, &rust.id),
        );
        let mut accounts = queue.accounts.iter();
        let account = accounts.find(|account| account.name == place.account).unwrap();
        let job = account.jobs.iter().find(|job| place.is_of(job)).unwrap();
        let is_in_pool = rust.pool == RuntimeId::AppleContainer && job.asks_for(&of_pools);
        if rust.unservable.is_some() || job.asks_for(&off) || (is_in_pool && place.runtime == "tart") {
            hopeless.push((place, job.labels.clone().unwrap_or_default()));
        } else {
            let swift = (place.runtime.as_str(), &place.image);
            outcome.compare("where a job runs", &swift, &(rust.pool.as_str(), &rust.image));
        }
    }

    // What starts, and how it is built.
    let records = status.records.iter().cloned();
    let begun = records.filter(|record| record.created_at.timestamp().seconds_since(first) < 1.0);
    let begun: Vec<_> = begun.map(Start::from).collect();
    outcome.compare_starts(pass, hopeless, &starts, &begun);
    outcome.compare("whether the disk has room", &!skips.contains("disk"), &has_room.get());

    // What `isolation: strict` refuses.
    let known = world
        .settings()
        .strict_refusals(|account| pass.old_servers.contains(account));
    let refusal = |keys: &[String]| {
        let mut entries = known.entries.iter();
        entries.find(|(key, _)| keys.contains(key)).map(|(_, why)| reason(why))
    };
    let places = queue.placed.iter().map(|place| {
        let (account, runtime) = (&place.account, place.runtime.as_str());
        let part = if runtime == "appleContainer" {
            "container"
        } else {
            runtime
        };
        let pool = place.pool.as_ref();
        let part = pool.map_or_else(|| part.to_owned(), |pool| format!("container.pools.{pool}"));
        let keys = [
            format!("accounts.{account}"),
            format!("accounts.{account} on {runtime}"),
            part,
        ];
        (&place.refused, refusal(&keys))
    });
    let accounts = queue.accounts.iter();
    let accounts = accounts.map(|account| (&account.refused, refusal(&[format!("accounts.{}", account.name)])));
    for (swift, rust) in places.chain(accounts) {
        let swift = swift.as_deref().map(reason);
        if swift.is_none()
            && rust
                .as_ref()
                .is_some_and(|why| why.contains("the Rust engine cannot keep"))
        {
            outcome.deviations.push(Deviation::BitbucketOutsideRunner);
        } else {
            outcome.compare("what strict refuses", &swift, &rust);
        }
    }
    world.engine.stop().await;
    outcome
}

#[tokio::test(start_paused = true)]
async fn rust_does_what_swift_did() {
    let passes = passes();
    let (mut found, mut same, mut deviations) = (Vec::new(), 0, BTreeMap::<_, BTreeSet<_>>::new());
    for (number, pass) in (1..).zip(&passes) {
        let outcome = replay(pass).await;
        same += usize::from(outcome.deviations.is_empty() && outcome.differences.is_empty());
        for deviation in outcome.deviations {
            deviations.entry(deviation).or_default().insert(pass.name.as_str());
        }
        for difference in outcome.differences {
            found.push(format!("line {number}, {}: {difference}", pass.name));
        }
    }
    println!(
        "{same} of {} passes are the same, and in the others: {deviations:?}",
        passes.len()
    );
    let shown = found.iter().take(SHOWN).cloned().collect::<Vec<_>>().join("\n");
    assert!(found.is_empty(), "{} differences:\n{shown}", found.len());
    // An empty or cut fixture would pass without a look at anything.
    assert!(
        passes.len() >= 200 && same * 2 > passes.len(),
        "{same} of {}",
        passes.len()
    );
    // Nowhere else. One that is gone fails too, so that it leaves the list.
    let another_pool = BTreeSet::from(["labels of another pool"]);
    let expected = BTreeMap::from([
        (
            Deviation::ThirdMacosVm,
            BTreeSet::from(["more than two macos vms", "the machine itself"]),
        ),
        (
            Deviation::RunnerThatCannotTakeTheJob,
            BTreeSet::from(["a pool that is off", "labels of another pool"]),
        ),
        (Deviation::JobGoesToThePoolWithItsLabels, another_pool),
        (Deviation::BitbucketOutsideRunner, BTreeSet::from(["bitbucket in vms"])),
    ]);
    assert_eq!(deviations, expected);
}

/// The comparison itself: it sees one runner more, one less and one with other guards.
#[tokio::test(start_paused = true)]
async fn another_start_is_a_difference() {
    let mut passes = passes();
    let pass = passes
        .iter_mut()
        .find(|pass| pass.name == "strict container pools")
        .unwrap();
    let starts = |line: &Line| matches!(line.decision, Decision::Start(_));
    let at = pass.trace.iter().position(starts).unwrap();
    assert_eq!(replay(pass).await.differences, [""; 0]);

    let mut start = pass.trace.remove(at);
    let differences = replay(pass).await.differences;
    assert!(
        matches!(&differences[..], [one] if one.starts_with("only rust starts")),
        "{differences:?}"
    );

    if let Decision::Start(start) = &mut start.decision {
        start.isolation = Some("shared".to_owned());
    }
    pass.trace.push(start);
    assert_eq!(replay(pass).await.differences.len(), 2);
}
