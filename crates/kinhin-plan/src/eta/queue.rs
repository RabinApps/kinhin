//! When the queue will be clear.

use std::collections::BTreeMap;

use kinhin_domain::{RuntimeId, Timestamp};

use super::JobSample;
use super::confidence::{Confidence, recency, runtime_mix, spread};
use super::means::{JobMeans, median};

/// The finished jobs, and the `eta:` settings that say how to use them.
#[derive(Clone, Copy, Debug)]
pub struct History<'a> {
    /// The samples of the last `lookback_days`, oldest first.
    pub samples: &'a [JobSample],
    /// How many samples an estimate needs, and a runtime for a mean of its own.
    pub min_samples: usize,
    /// How many days of samples count.
    pub lookback_days: u32,
}

/// What the fleet is doing now.
#[derive(Clone, Copy, Debug)]
pub struct Fleet<'a> {
    /// How many jobs wait.
    pub queue_depth: usize,
    /// The first jobs of the queue, in order. It can be shorter than `queue_depth`: the rest is then taken to need the
    /// same runtimes in the same proportions.
    pub queued: &'a [QueuedJob],
    /// The jobs that run.
    pub running: &'a [RunningJob],
    /// How many jobs the whole fleet can run at once.
    pub job_capacity: usize,
    /// How many jobs each runtime can run at once. One that is missing can run none.
    pub slots: &'a BTreeMap<RuntimeId, usize>,
}

/// A job that waits.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct QueuedJob {
    /// Its id in the published queue.
    pub id: Option<String>,
    /// Where it will run, when that is known.
    pub runtime: Option<RuntimeId>,
}

/// A job that runs.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RunningJob {
    /// The instance.
    pub vm: String,
    /// The runner in it.
    pub runner: String,
    /// The instance's runtime.
    pub runtime: RuntimeId,
    /// When it started, for the forges that say so.
    pub started_at: Option<Timestamp>,
}

/// When the queue will be clear, and what that rests on.
#[derive(Clone, Debug, PartialEq)]
pub struct Estimate {
    /// How many finished jobs it rests on.
    pub samples: usize,
    /// Their mean duration in seconds.
    pub mean_seconds: f64,
    /// Their median duration in seconds.
    pub median_seconds: f64,
    /// Seconds until the last queued job ends. `None` when nothing waits, or a waiting job has nowhere to run.
    pub clear_seconds: Option<f64>,
    /// How far to trust it.
    pub confidence: Confidence,
    /// The queued jobs that have an id and somewhere to run.
    pub queued: Vec<QueuedEstimate>,
    /// The running jobs.
    pub running: Vec<RunningEstimate>,
}

/// When one queued job will be done.
#[derive(Clone, Debug, PartialEq)]
pub struct QueuedEstimate {
    /// Its id in the published queue.
    pub id: String,
    /// Seconds from now.
    pub finish_seconds: f64,
}

/// When one running job will be done.
#[derive(Clone, Debug, PartialEq)]
pub struct RunningEstimate {
    /// The instance.
    pub vm: String,
    /// The runner in it.
    pub runner: String,
    /// Seconds from now. 0 for one that already took longer than usual.
    pub remaining_seconds: f64,
}

/// Estimates when the queue will be clear. `None` until `history` holds enough samples.
#[must_use]
pub fn estimate(history: &History<'_>, fleet: &Fleet<'_>, now: Timestamp) -> Option<Estimate> {
    let means = JobMeans::new(history.samples, history.min_samples)?;
    let mut sorted: Vec<f64> = history.samples.iter().map(|sample| sample.seconds).collect();
    sorted.sort_by(f64::total_cmp);

    let work = Work {
        remaining: fleet
            .running
            .iter()
            .map(|job| (job.runtime, remaining_seconds(job, &means, now)))
            .collect(),
        fleet,
        means: &means,
    };
    let needed = needed_runtimes(fleet);
    let fell_back = needed
        .keys()
        .any(|runtime| runtime.is_none_or(|runtime| !means.has(runtime)));
    let unknown = history.samples.iter().filter(|sample| sample.runtime.is_none()).count();
    let newest = history.samples.iter().map(|sample| sample.captured_at).max();
    let confidence = spread(&sorted)
        .min(recency(newest, history.lookback_days, now))
        .min(runtime_mix(unknown, history.samples.len(), fell_back));

    Some(Estimate {
        samples: history.samples.len(),
        mean_seconds: means.overall(),
        median_seconds: median(&sorted).unwrap_or_default(),
        clear_seconds: work.clear_seconds(&needed),
        confidence,
        queued: work.queued_estimates(),
        running: fleet
            .running
            .iter()
            .zip(&work.remaining)
            .map(|(job, (_, remaining))| RunningEstimate {
                vm: job.vm.clone(),
                runner: job.runner.clone(),
                remaining_seconds: *remaining,
            })
            .collect(),
    })
}

/// What a typical job still has to do. All of it when the forge did not say when it started.
fn remaining_seconds(job: &RunningJob, means: &JobMeans, now: Timestamp) -> f64 {
    let elapsed = job
        .started_at
        .map_or(0.0, |started| now.seconds_since(started).max(0.0));
    (means.of(Some(job.runtime)) - elapsed).max(0.0)
}

/// How many queued jobs need each runtime; `None` for those that do not say.
fn needed_runtimes(fleet: &Fleet<'_>) -> BTreeMap<Option<RuntimeId>, usize> {
    let mut needed: BTreeMap<Option<RuntimeId>, usize> = BTreeMap::new();
    for job in fleet.queued.iter().take(fleet.queue_depth) {
        *needed.entry(job.runtime).or_default() += 1;
    }
    let listed: usize = needed.values().sum();
    if listed == 0 {
        if fleet.queue_depth > 0 {
            needed.insert(None, fleet.queue_depth);
        }
        return needed;
    }
    // Scale the listed jobs up to the whole queue. What the division leaves over goes to the largest remainders, and
    // among equal ones by name, so that the answer does not change between two calls.
    let mut remainders = Vec::new();
    let mut assigned = 0;
    for (runtime, count) in &mut needed {
        let product = count.saturating_mul(fleet.queue_depth);
        *count = product / listed;
        assigned += *count;
        remainders.push((product % listed, *runtime));
    }
    remainders.sort_by_key(|(remainder, runtime)| (std::cmp::Reverse(*remainder), runtime.map(RuntimeId::as_str)));
    let left_over = fleet.queue_depth.saturating_sub(assigned);
    for (_, runtime) in remainders.into_iter().take(left_over) {
        *needed.entry(runtime).or_default() += 1;
    }
    needed
}

/// The job slots of one runtime, or of the whole fleet, with the seconds until each is free. Never empty.
struct Slots(Vec<f64>);

impl Slots {
    /// Gives the running jobs a slot each, in turn. More jobs than slots can run after a reload lowered the limit, and
    /// those share a slot. `None` without slots.
    fn new(slots: usize, running: &[f64]) -> Option<Self> {
        let free = |slot| running.iter().skip(slot).step_by(slots).sum();
        (slots > 0).then(|| Self((0..slots).map(free).collect()))
    }

    /// Runs a job in the slot that is free first, and returns when it ends.
    fn run(&mut self, seconds: f64) -> f64 {
        let first = self.0.iter_mut().min_by(|a, b| a.total_cmp(b));
        first.map_or(seconds, |slot| {
            *slot += seconds;
            *slot
        })
    }

    /// When the last job ends.
    fn end(&self) -> f64 {
        self.0.iter().copied().fold(0.0, f64::max)
    }
}

struct Work<'a> {
    fleet: &'a Fleet<'a>,
    means: &'a JobMeans,
    /// Per running job, its runtime and the seconds it still needs.
    remaining: Vec<(RuntimeId, f64)>,
}

impl Work<'_> {
    /// The slots a job that needs `runtime` can use. A job that does not say can use any.
    fn slots(&self, runtime: Option<RuntimeId>) -> Option<Slots> {
        let count = runtime.map_or(self.fleet.job_capacity, |runtime| {
            self.fleet.slots.get(&runtime).copied().unwrap_or_default()
        });
        let running: Vec<f64> = self
            .remaining
            .iter()
            .filter(|(used, _)| runtime.is_none_or(|runtime| runtime == *used))
            .map(|(_, remaining)| *remaining)
            .collect();
        Slots::new(count, &running)
    }

    /// When the last of the queued jobs ends. `None` when there are none, or one has nowhere to run.
    fn clear_seconds(&self, needed: &BTreeMap<Option<RuntimeId>, usize>) -> Option<f64> {
        let ends: Option<Vec<f64>> = needed
            .iter()
            .map(|(runtime, count)| {
                self.slots(*runtime).map(|mut slots| {
                    for _ in 0..*count {
                        slots.run(self.means.of(*runtime));
                    }
                    slots.end()
                })
            })
            .collect();
        ends.and_then(|ends| ends.into_iter().max_by(f64::total_cmp))
    }

    fn queued_estimates(&self) -> Vec<QueuedEstimate> {
        let mut slots: BTreeMap<Option<RuntimeId>, Option<Slots>> = BTreeMap::new();
        let mut estimates = Vec::new();
        for job in self.fleet.queued.iter().take(self.fleet.queue_depth) {
            let slots = slots.entry(job.runtime).or_insert_with(|| self.slots(job.runtime));
            let finish = slots.as_mut().map(|slots| slots.run(self.means.of(job.runtime)));
            if let (Some(id), Some(finish_seconds)) = (&job.id, finish) {
                estimates.push(QueuedEstimate {
                    id: id.clone(),
                    finish_seconds,
                });
            }
        }
        estimates
    }
}

#[cfg(test)]
mod tests {
    use proptest::prelude::*;

    use super::*;
    use RuntimeId::{AppleContainer, Docker, Tart};

    const NOW: f64 = 1_800_000_000.0;

    fn at(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(seconds).unwrap()
    }

    fn sample(seconds: f64, runtime: Option<RuntimeId>) -> JobSample {
        JobSample {
            seconds,
            runtime,
            captured_at: at(NOW - 60.0),
        }
    }

    fn waiting(id: &str, runtime: Option<RuntimeId>) -> QueuedJob {
        QueuedJob {
            id: Some(id.to_owned()),
            runtime,
        }
    }

    fn running(vm: &str, runtime: RuntimeId, seconds_ago: Option<f64>) -> RunningJob {
        RunningJob {
            vm: vm.to_owned(),
            runner: format!("{vm}-r1"),
            runtime,
            started_at: seconds_ago.map(|seconds| at(NOW - seconds)),
        }
    }

    /// A fleet, and samples of 60 seconds on Tart unless a test says otherwise.
    struct Case {
        samples: Vec<JobSample>,
        min_samples: usize,
        depth: usize,
        queued: Vec<QueuedJob>,
        running: Vec<RunningJob>,
        slots: BTreeMap<RuntimeId, usize>,
    }

    impl Default for Case {
        fn default() -> Self {
            Self {
                samples: vec![sample(60.0, Some(Tart)); 2],
                min_samples: 1,
                depth: 0,
                queued: vec![],
                running: vec![],
                slots: BTreeMap::from([(Tart, 2)]),
            }
        }
    }

    impl Case {
        fn fleet(&self) -> Fleet<'_> {
            Fleet {
                queue_depth: self.depth,
                queued: &self.queued,
                running: &self.running,
                job_capacity: self.slots.values().sum(),
                slots: &self.slots,
            }
        }

        fn try_estimate(&self) -> Option<Estimate> {
            let history = History {
                samples: &self.samples,
                min_samples: self.min_samples,
                lookback_days: 30,
            };
            estimate(&history, &self.fleet(), at(NOW))
        }

        fn estimate(&self) -> Estimate {
            self.try_estimate().unwrap()
        }

        fn finishes(&self) -> Vec<(String, f64)> {
            let queued = self.estimate().queued;
            queued.into_iter().map(|job| (job.id, job.finish_seconds)).collect()
        }
    }

    fn finish(id: &str, seconds: f64) -> (String, f64) {
        (id.to_owned(), seconds)
    }

    #[test]
    fn too_few_samples_give_no_estimate() {
        let case = Case {
            min_samples: 3,
            ..Case::default()
        };
        assert_eq!(case.try_estimate(), None);
    }

    #[test]
    fn an_empty_queue_has_typical_times_and_nothing_to_clear() {
        let case = Case {
            samples: [60.0, 10.0, 20.0].map(|seconds| sample(seconds, Some(Tart))).to_vec(),
            // A listed job that the depth no longer counts.
            queued: vec![waiting("a", Some(Tart))],
            ..Case::default()
        };
        assert_eq!(
            case.estimate(),
            Estimate {
                samples: 3,
                mean_seconds: 30.0,
                median_seconds: 20.0,
                clear_seconds: None,
                confidence: Confidence::Low,
                queued: vec![],
                running: vec![],
            }
        );
    }

    #[test]
    fn queued_jobs_take_the_slot_that_is_free_first() {
        let case = Case {
            depth: 3,
            queued: ["a", "b", "c"].map(|id| waiting(id, Some(Tart))).to_vec(),
            running: vec![running("vm", Tart, Some(30.0))],
            ..Case::default()
        };
        assert_eq!(
            case.finishes(),
            [finish("a", 60.0), finish("b", 90.0), finish("c", 120.0)]
        );
        assert_eq!(case.estimate().clear_seconds, Some(120.0));
        assert_eq!(case.estimate().confidence, Confidence::High);
    }

    #[test]
    fn a_running_job_needs_what_is_left_of_the_typical_time() {
        let case = Case {
            running: vec![
                running("half", Tart, Some(30.0)),
                running("late", Tart, Some(500.0)),
                running("unknown", Tart, None),
                running("future", Tart, Some(-5.0)),
            ],
            ..Case::default()
        };
        let left: Vec<_> = case
            .estimate()
            .running
            .into_iter()
            .map(|job| (job.vm, job.runner, job.remaining_seconds))
            .collect();
        let expected = [("half", 30.0), ("late", 0.0), ("unknown", 60.0), ("future", 60.0)]
            .map(|(vm, seconds)| (vm.to_owned(), format!("{vm}-r1"), seconds));
        assert_eq!(left, expected);
    }

    #[test]
    fn more_running_jobs_than_slots_share_them() {
        let case = Case {
            depth: 1,
            queued: vec![waiting("a", Some(Tart))],
            running: ["1", "2", "3"].map(|vm| running(vm, Tart, None)).to_vec(),
            ..Case::default()
        };
        // Slot 1 holds two running jobs and slot 2 one, so the queued job follows in slot 2.
        assert_eq!(case.estimate().clear_seconds, Some(120.0));
    }

    #[test]
    fn each_runtime_uses_its_own_times_slots_and_running_jobs() {
        let case = Case {
            samples: vec![sample(60.0, Some(Tart)), sample(600.0, Some(Docker))],
            depth: 3,
            queued: vec![
                waiting("slow", Some(Docker)),
                waiting("quick", Some(Tart)),
                QueuedJob {
                    id: None,
                    runtime: Some(Tart),
                },
            ],
            running: vec![running("vm", Tart, None)],
            slots: BTreeMap::from([(Tart, 1), (Docker, 1)]),
            ..Case::default()
        };
        assert_eq!(case.finishes(), [finish("slow", 600.0), finish("quick", 120.0)]);
        assert_eq!(case.estimate().clear_seconds, Some(600.0));
    }

    #[test]
    fn a_runtime_without_samples_uses_the_overall_mean_and_lowers_confidence() {
        let case = Case {
            depth: 1,
            queued: vec![waiting("a", Some(AppleContainer))],
            slots: BTreeMap::from([(AppleContainer, 1)]),
            ..Case::default()
        };
        assert_eq!(case.estimate().clear_seconds, Some(60.0));
        assert_eq!(case.estimate().confidence, Confidence::Medium);
    }

    #[test]
    fn a_job_that_can_run_nowhere_leaves_the_queue_without_an_end() {
        for runtime in [Some(Docker), None] {
            let case = Case {
                depth: 2,
                queued: vec![waiting("a", runtime), waiting("b", Some(Tart))],
                slots: BTreeMap::from([(Tart, usize::from(runtime.is_some()))]),
                ..Case::default()
            };
            let expected = if runtime.is_some() {
                vec![finish("b", 60.0)]
            } else {
                vec![]
            };
            assert_eq!(case.finishes(), expected, "{runtime:?}");
            assert_eq!(case.estimate().clear_seconds, None, "{runtime:?}");
        }
    }

    #[test]
    fn a_queue_without_a_list_can_use_every_slot_after_every_running_job() {
        let case = Case {
            depth: 4,
            running: vec![running("vm", Tart, None), running("container", Docker, None)],
            slots: BTreeMap::from([(Tart, 1), (Docker, 1)]),
            ..Case::default()
        };
        assert_eq!(case.estimate().clear_seconds, Some(180.0));
        assert_eq!(case.estimate().confidence, Confidence::Medium);
        assert_eq!(case.estimate().queued, []);
    }

    #[test]
    fn the_rest_of_a_long_queue_needs_what_its_head_needs() {
        let case = |depth, runtimes: &[Option<RuntimeId>]| {
            let queued: Vec<_> = runtimes.iter().map(|runtime| waiting("a", *runtime)).collect();
            needed_runtimes(
                &Case {
                    depth,
                    queued,
                    ..Case::default()
                }
                .fleet(),
            )
        };
        assert_eq!(
            case(10, &[Some(Tart), Some(Tart), Some(Docker)]),
            BTreeMap::from([(Some(Tart), 7), (Some(Docker), 3)])
        );
        // Equal remainders: the job without a runtime comes first, then the names in order.
        assert_eq!(
            case(5, &[Some(Tart), None, Some(AppleContainer)]),
            BTreeMap::from([(None, 2), (Some(AppleContainer), 2), (Some(Tart), 1)])
        );
    }

    fn any_runtime() -> impl Strategy<Value = Option<RuntimeId>> {
        prop::sample::select(vec![None, Some(Tart), Some(Docker), Some(AppleContainer)])
    }

    proptest! {
        #[test]
        fn every_queued_job_is_counted_once(depth in 0_usize..500, runtimes in prop::collection::vec(any_runtime(), 0..40)) {
            let queued: Vec<_> = runtimes.into_iter().map(|runtime| waiting("a", runtime)).collect();
            let case = Case { depth, queued, ..Case::default() };
            prop_assert_eq!(needed_runtimes(&case.fleet()).values().sum::<usize>(), depth);
        }

        #[test]
        fn a_fully_listed_queue_is_clear_when_its_last_job_is_done(
            jobs in 1_usize..40,
            slots in 1_usize..8,
            started in prop::collection::vec(0.0..90.0_f64, 0..8),
        ) {
            let case = Case {
                depth: jobs,
                queued: vec![waiting("a", Some(Tart)); jobs],
                running: started.into_iter().map(|ago| running("vm", Tart, Some(ago))).collect(),
                slots: BTreeMap::from([(Tart, slots)]),
                ..Case::default()
            };
            let last = case.finishes().into_iter().map(|(_, seconds)| seconds).fold(0.0, f64::max);
            let running = Slots::new(slots, &case.estimate().running.iter().map(|job| job.remaining_seconds).collect::<Vec<_>>());
            prop_assert_eq!(case.estimate().clear_seconds, running.map(|running| running.end().max(last)));
        }
    }
}
