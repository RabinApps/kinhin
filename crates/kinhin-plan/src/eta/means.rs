//! Typical durations.

use std::collections::{BTreeMap, HashMap};

use kinhin_domain::RuntimeId;

use super::JobSample;

/// The mean, or `None` without values.
pub(super) fn mean(values: impl IntoIterator<Item = f64>) -> Option<f64> {
    let (sum, count) = values
        .into_iter()
        .fold((0.0, 0.0), |(sum, count), value| (sum + value, count + 1.0));
    (count > 0.0).then(|| sum / count)
}

/// The median of sorted values, or `None` without values.
pub(super) fn median(sorted: &[f64]) -> Option<f64> {
    let middle = if sorted.len().is_multiple_of(2) { 2 } else { 1 };
    let before = sorted.len().saturating_sub(1) / 2;
    mean(sorted.iter().skip(before).take(middle).copied())
}

/// How long a job typically takes.
#[derive(Clone, Debug, PartialEq)]
pub struct JobMeans {
    overall: f64,
    by_runtime: BTreeMap<RuntimeId, f64>,
}

impl JobMeans {
    /// The means of `samples`. A runtime has its own once it has `min_samples` samples. `None` when there are fewer than
    /// `min_samples` in all, or none.
    #[must_use]
    pub fn new(samples: &[JobSample], min_samples: usize) -> Option<Self> {
        if samples.len() < min_samples {
            return None;
        }
        let mut grouped: BTreeMap<RuntimeId, Vec<f64>> = BTreeMap::new();
        for sample in samples {
            if let Some(runtime) = sample.runtime {
                grouped.entry(runtime).or_default().push(sample.seconds);
            }
        }
        let by_runtime = grouped
            .into_iter()
            .filter(|(_, seconds)| seconds.len() >= min_samples)
            .filter_map(|(runtime, seconds)| mean(seconds).map(|mean| (runtime, mean)))
            .collect();
        mean(samples.iter().map(|sample| sample.seconds)).map(|overall| Self { overall, by_runtime })
    }

    /// The mean over all runtimes, in seconds.
    #[must_use]
    pub const fn overall(&self) -> f64 {
        self.overall
    }

    /// Whether `runtime` has a mean of its own.
    #[must_use]
    pub fn has(&self, runtime: RuntimeId) -> bool {
        self.by_runtime.contains_key(&runtime)
    }

    /// The mean for `runtime` in seconds, or the overall mean when it has none of its own.
    #[must_use]
    pub fn of(&self, runtime: Option<RuntimeId>) -> f64 {
        runtime
            .and_then(|runtime| self.by_runtime.get(&runtime))
            .copied()
            .unwrap_or(self.overall)
    }
}

/// One finished step that counts towards an estimate.
#[derive(Clone, Debug, PartialEq)]
pub struct StepSample {
    /// The step's name, as the forge writes it.
    pub name: String,
    /// Where its job ran, when that is known.
    pub runtime: Option<RuntimeId>,
    /// How long it took.
    pub seconds: f64,
}

/// How long a step with a given name typically takes. Names match whatever their case and outer white space.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct StepMeans {
    /// By runtime and name. `None` holds the mean over all samples.
    means: HashMap<(Option<RuntimeId>, String), f64>,
}

impl StepMeans {
    /// The means of `samples`. One sample is enough. A step without a name has none.
    #[must_use]
    pub fn new(samples: &[StepSample]) -> Self {
        let mut grouped: HashMap<(Option<RuntimeId>, String), Vec<f64>> = HashMap::new();
        for sample in samples {
            let name = normalized(&sample.name);
            if name.is_empty() {
                continue;
            }
            if let Some(runtime) = sample.runtime {
                let key = (Some(runtime), name.clone());
                grouped.entry(key).or_default().push(sample.seconds);
            }
            grouped.entry((None, name)).or_default().push(sample.seconds);
        }
        let means = grouped
            .into_iter()
            .filter_map(|(key, seconds)| mean(seconds).map(|mean| (key, mean)))
            .collect();
        Self { means }
    }

    /// The mean in seconds of the step `name` on `runtime`, or on any runtime when it never ran there.
    #[must_use]
    pub fn of(&self, runtime: Option<RuntimeId>, name: &str) -> Option<f64> {
        let name = normalized(name);
        self.means
            .get(&(runtime, name.clone()))
            .or_else(|| self.means.get(&(None, name)))
            .copied()
    }
}

fn normalized(name: &str) -> String {
    name.trim().to_lowercase()
}

#[cfg(test)]
mod tests {
    use kinhin_domain::Timestamp;

    use super::*;

    fn job(seconds: f64, runtime: Option<RuntimeId>) -> JobSample {
        JobSample {
            seconds,
            runtime,
            captured_at: Timestamp::from_unix_seconds(1_800_000_000.0).unwrap(),
        }
    }

    #[test]
    fn the_median_is_the_middle_or_the_mean_of_the_two_middles() {
        for (sorted, expected) in [
            (vec![], None),
            (vec![5.0], Some(5.0)),
            (vec![1.0, 4.0], Some(2.5)),
            (vec![1.0, 2.0, 9.0], Some(2.0)),
            (vec![1.0, 2.0, 4.0, 9.0], Some(3.0)),
        ] {
            assert_eq!(median(&sorted), expected, "{sorted:?}");
        }
    }

    #[test]
    fn a_runtime_with_too_few_samples_uses_the_overall_mean() {
        let samples = [
            job(10.0, Some(RuntimeId::Docker)),
            job(20.0, Some(RuntimeId::Docker)),
            job(90.0, Some(RuntimeId::Tart)),
            job(40.0, None),
        ];
        let means = JobMeans::new(&samples, 2).unwrap();
        assert_eq!(Some(means.overall()), Some(40.0));
        assert!(means.has(RuntimeId::Docker));
        assert!(!means.has(RuntimeId::Tart));
        let of = |runtime| Some(means.of(runtime));
        assert_eq!(of(Some(RuntimeId::Docker)), Some(15.0));
        assert_eq!(of(Some(RuntimeId::Tart)), Some(40.0));
        assert_eq!(of(None), Some(40.0));
    }

    #[test]
    fn too_few_samples_give_no_means() {
        assert_eq!(JobMeans::new(&[job(10.0, None)], 2), None);
        assert_eq!(JobMeans::new(&[], 0), None);
    }

    #[test]
    fn a_step_prefers_its_own_runtime_and_ignores_case_and_white_space() {
        let step = |name: &str, runtime, seconds| StepSample {
            name: name.to_owned(),
            runtime,
            seconds,
        };
        let means = StepMeans::new(&[
            step("Build", Some(RuntimeId::Docker), 10.0),
            step(" build\n", Some(RuntimeId::Tart), 30.0),
            step("BUILD", None, 80.0),
            step("  ", Some(RuntimeId::Tart), 1.0),
        ]);
        assert_eq!(means.of(Some(RuntimeId::Docker), "build "), Some(10.0));
        assert_eq!(means.of(Some(RuntimeId::Host), "build"), Some(40.0));
        assert_eq!(means.of(None, "build"), Some(40.0));
        assert_eq!(means.of(None, "test"), None);
        assert_eq!(means.of(Some(RuntimeId::Tart), ""), None);
    }
}
