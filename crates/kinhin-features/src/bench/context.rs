//! What the suites of a run share: its guests, its clock and what becomes of a script that fails. `BenchmarkContext.swift`.

use std::path::PathBuf;
use std::time::Duration;

use kinhin_config::ToolchainPlatform;
use kinhin_core::command::failure_excerpt;
use kinhin_domain::bench::{BenchmarkOptions, BenchmarkOutcome as Outcome, BenchmarkStep, BenchmarkSuiteResult};
use kinhin_domain::{HostOs, InstanceId, IsolationPolicy, JobOrigin, RepoRoute, RuntimeId, ShellResult};
use tokio_util::sync::CancellationToken;

use super::options::Profile;
use super::place::{Guest, Instances, Place};
use super::progress::Progress;
use super::{Bench, BenchError, COMPONENT, scripts};

/// How long a script may take that only asks.
pub(super) const SHORT: Duration = Duration::from_mins(2);
/// How long most scripts may take.
pub(super) const USUAL: Duration = Duration::from_mins(10);
/// How many lines and characters of the output say what went wrong when nothing else does.
const LINES: usize = 8;
const CHARACTERS: usize = 700;
/// Prints the name of the system.
const WHICH_SYSTEM: &str = "uname -s";

/// One run.
pub(super) struct Run<'a> {
    pub(super) bench: &'a Bench,
    pub(super) options: &'a BenchmarkOptions,
    pub(super) profile: Profile,
    /// The folder of the run on this machine.
    pub(super) scratch: PathBuf,
    /// The end of the id of the run, which is in the names of its instances.
    pub(super) short: String,
    pub(super) progress: &'a Progress,
    pub(super) instances: Instances,
    pub(super) cancel: &'a CancellationToken,
}

/// One script that is timed.
pub(super) struct Timed<'a> {
    pub(super) name: &'a str,
    /// Runs first, and is not timed.
    pub(super) setup: Option<String>,
    pub(super) script: String,
    /// How many bytes it moves, unless it says so itself.
    pub(super) bytes: Option<f64>,
    pub(super) timeout: Duration,
}

impl<'a> Timed<'a> {
    pub(super) fn new(name: &'a str, script: impl Into<String>) -> Self {
        Self {
            name,
            setup: None,
            script: script.into(),
            bytes: None,
            timeout: USUAL,
        }
    }

    pub(super) fn after(self, setup: String) -> Self {
        Self {
            setup: Some(setup),
            ..self
        }
    }

    pub(super) fn moving(self, bytes: f64) -> Self {
        Self {
            bytes: Some(bytes),
            ..self
        }
    }

    pub(super) fn within(self, timeout: Duration) -> Self {
        Self { timeout, ..self }
    }
}

/// A step that took `milliseconds`.
pub(super) fn step(name: &str, milliseconds: f64) -> BenchmarkStep {
    BenchmarkStep {
        duration_ms: milliseconds,
        max_ms: None,
        min_ms: None,
        name: name.to_owned(),
        note: None,
        samples: None,
        skipped: None,
        throughput: None,
    }
}

/// A step that was done several times: the median, and the bounds.
pub(super) fn summarized(name: &str, mut samples: Vec<f64>, note: Option<&str>) -> BenchmarkStep {
    samples.sort_by(f64::total_cmp);
    let middle = samples.len() / 2;
    let upper = samples.get(middle).copied().unwrap_or_default();
    let lower = samples.get(middle.saturating_sub(1)).copied();
    let median = match lower {
        Some(lower) if samples.len().is_multiple_of(2) => f64::midpoint(lower, upper),
        _ => upper,
    };
    BenchmarkStep {
        min_ms: samples.first().copied(),
        max_ms: samples.last().copied(),
        samples: i64::try_from(samples.len()).ok(),
        note: note.map(str::to_owned),
        ..step(name, median)
    }
}

/// A step that did not run.
pub(super) fn left_out(name: &str, why: Option<String>) -> BenchmarkStep {
    BenchmarkStep {
        note: why,
        skipped: Some(true),
        ..step(name, 0.0)
    }
}

/// The result of a suite that has measured nothing yet.
pub(super) fn suite(name: &str, runtime: RuntimeId) -> BenchmarkSuiteResult {
    BenchmarkSuiteResult {
        error: None,
        name: name.to_owned(),
        notes: Vec::new(),
        platform: None,
        runtime: runtime.as_str().to_owned(),
        skip_reason: None,
        status: Outcome::Ran,
        steps: Vec::new(),
        toolchains: None,
    }
}

pub(super) fn skipped(name: &str, runtime: RuntimeId, why: impl Into<String>) -> BenchmarkSuiteResult {
    BenchmarkSuiteResult {
        status: Outcome::Skipped,
        skip_reason: Some(why.into()),
        ..suite(name, runtime)
    }
}

/// Bytes of `megabytes`.
pub(super) fn bytes(megabytes: u32) -> f64 {
    f64::from(megabytes) * 1_048_576.0
}

impl Run<'_> {
    pub(super) fn boot_timeout(&self) -> Duration {
        let seconds = self.bench.config.guest.boot_timeout;
        Duration::from_secs(u64::try_from(seconds).unwrap_or_default())
    }

    /// What a guest is made by: the usual image, and as isolated as the config wants the runners.
    pub(super) fn route(&self, runtime: RuntimeId) -> RepoRoute {
        let image = self.bench.image(runtime);
        RepoRoute {
            isolation: IsolationPolicy::resolve(self.bench.config.fleet.isolation, JobOrigin::Trusted),
            ..RepoRoute::new("kinhin/bench", image, true, self.boot_timeout())
        }
    }

    /// Fails once the run is cancelled.
    pub(super) fn go_on(&self) -> Result<(), BenchError> {
        if self.cancel.is_cancelled() {
            Err(BenchError::Cancelled)
        } else {
            Ok(())
        }
    }

    /// Does `work` and says how many milliseconds it took.
    pub(super) async fn time<T>(
        &self,
        work: impl Future<Output = Result<T, BenchError>>,
    ) -> Result<(T, f64), BenchError> {
        let start = self.bench.clock.elapsed();
        let done = work.await?;
        let took = self.bench.clock.elapsed().saturating_sub(start);
        Ok((done, took.as_secs_f64() * 1000.0))
    }

    /// A name for an instance in `place`, which is noted at once: whatever becomes of it, the run removes it.
    pub(super) fn new_instance(&self, place: &Place) -> Result<InstanceId, BenchError> {
        let name = format!("{}{}-{}", self.bench.prefix(), self.short, self.instances.next_number());
        let id = self.bench.naming.instance_id(&name);
        let id = id.map_err(|error| BenchError::Runtime(error.to_string()))?;
        self.instances.note(id.clone(), place.clone());
        Ok(id)
    }

    pub(super) async fn release(&self, id: &InstanceId) {
        self.instances.release(id, &self.bench.log).await;
    }

    /// A guest that answers.
    pub(super) async fn acquire(&self, runtime: RuntimeId, place: &Place) -> Result<Guest, BenchError> {
        match self.acquire_once(runtime, place).await {
            // Now and then a VM never gets an address. A second one is a better answer than a suite that failed.
            Err(error) if runtime == RuntimeId::Tart && !self.cancel.is_cancelled() => {
                let text = format!("a VM did not come up ({error}); trying a fresh one");
                self.bench.log.warn(COMPONENT, &text);
                self.acquire_once(runtime, place).await
            }
            result => result,
        }
    }

    async fn acquire_once(&self, runtime: RuntimeId, place: &Place) -> Result<Guest, BenchError> {
        let id = self.new_instance(place)?;
        self.progress.step(format!("boot {}", runtime.as_str()));
        place.start(&id, &self.route(runtime), self.cancel).await?;
        let address = place.ready(&id, self.boot_timeout(), self.cancel).await?;
        let guest = Guest {
            runtime,
            place: place.clone(),
            id,
            address,
            platform: self.usual_platform(runtime),
        };
        if runtime != RuntimeId::Tart {
            return Ok(guest);
        }
        let answer = guest.exec(WHICH_SYSTEM, SHORT, self.cancel).await?;
        let platform = match answer.stdout.trim() {
            "Darwin" => ToolchainPlatform::MacOs,
            "Linux" => ToolchainPlatform::Linux,
            _ => return Err(BenchError::step("guest detection", self.detail(&answer))),
        };
        Ok(Guest { platform, ..guest })
    }

    pub(super) fn usual_platform(&self, runtime: RuntimeId) -> ToolchainPlatform {
        if runtime == RuntimeId::Host && self.bench.facts.os == HostOs::MacOs {
            ToolchainPlatform::MacOs
        } else {
            ToolchainPlatform::Linux
        }
    }

    /// Runs `script` in the folder for the benchmark, untimed.
    pub(super) async fn run(&self, guest: &Guest, script: &str, timeout: Duration) -> Result<ShellResult, BenchError> {
        guest.run(script, timeout, self.cancel).await
    }

    /// Runs a script and times it from here, so that it includes the way into the guest.
    pub(super) async fn step(&self, guest: &Guest, timed: Timed<'_>) -> Result<BenchmarkStep, BenchError> {
        let Timed {
            name,
            setup,
            script,
            bytes,
            timeout,
        } = timed;
        self.progress.step(name);
        if let Some(setup) = setup {
            let result = self.run(guest, &setup, timeout).await?;
            if !result.succeeded() {
                return Err(BenchError::step(format!("{name} (setup)"), self.detail(&result)));
            }
        }
        let (result, took) = self.time(self.run(guest, &script, timeout)).await?;
        if result.exit_code == scripts::CANNOT_RUN {
            return Ok(left_out(name, scripts::last_line(&result.stdout)));
        }
        if !result.succeeded() {
            return Err(BenchError::step(name, self.detail(&result)));
        }
        let moved = scripts::reported_bytes(&result.stdout).or(bytes);
        Ok(BenchmarkStep {
            throughput: moved.filter(|_| took > 0.0).map(|moved| moved / (took / 1000.0)),
            ..step(name, took)
        })
    }

    /// Frees disk in the guest. When that fails it only costs room.
    pub(super) async fn clean(&self, guest: &Guest, script: &str) {
        let cleaned = self.run(guest, script, Duration::from_mins(5)).await;
        if let Err(error) = cleaned {
            let text = format!("removing benchmark files failed: {error}");
            self.bench.log.warn(guest.id.as_str(), &text);
        }
    }

    /// Why `result` is a failure, masked and short.
    pub(super) fn detail(&self, result: &ShellResult) -> String {
        let redactor = &self.bench.redactor;
        let printed = redactor.tail(&result.stdout, CHARACTERS);
        let lines: Vec<&str> = printed.lines().filter(|line| !line.trim().is_empty()).collect();
        if result.stderr.is_empty() && !lines.is_empty() {
            let first = lines.len().saturating_sub(LINES);
            return lines.into_iter().skip(first).collect::<Vec<_>>().join("\n");
        }
        failure_excerpt(result, redactor)
    }

    /// `result` of a suite whose work ended with `done`. Only a cancelled one ends the run.
    pub(super) fn conclude(
        &self,
        result: BenchmarkSuiteResult,
        done: Result<(), BenchError>,
    ) -> Result<BenchmarkSuiteResult, BenchError> {
        let Err(error) = done else { return Ok(result) };
        self.go_on()?;
        let text = format!("{} on {} failed: {error}", result.name, result.runtime);
        self.bench.log.warn(COMPONENT, &text);
        Ok(BenchmarkSuiteResult {
            status: Outcome::Failed,
            error: Some(error.to_string()),
            ..result
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // BenchmarkReportTests: the median of an even and an odd number of samples.
    #[test]
    fn several_samples_become_one_step() {
        let of = |samples: &[f64]| {
            let step = summarized("x", samples.to_vec(), Some("n"));
            (step.duration_ms, step.min_ms, step.max_ms, step.samples)
        };
        assert_eq!(of(&[3.0, 1.0, 2.0]), (2.0, Some(1.0), Some(3.0), Some(3)));
        assert_eq!(of(&[4.0, 1.0]), (2.5, Some(1.0), Some(4.0), Some(2)));
        assert_eq!(of(&[5.0]), (5.0, Some(5.0), Some(5.0), Some(1)));
        assert_eq!(of(&[]), (0.0, None, None, Some(0)));
    }
}
