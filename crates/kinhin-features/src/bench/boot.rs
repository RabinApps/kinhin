//! The boot suite: how long each runtime takes from nothing to a guest that runs a command. `BootBenchmark.swift`.

use kinhin_domain::bench::{BenchmarkStep, BenchmarkSuiteResult};
use kinhin_domain::{InstanceId, LinuxPlatform, RuntimeId, VmPhases};

use super::BenchError;
use super::context::{Run, SHORT, skipped, suite, summarized};
use super::place::{Place, platform_name};

pub(super) const NAME: &str = "boot";

/// How each start went, in milliseconds.
type Samples = Vec<f64>;

impl Run<'_> {
    pub(super) async fn boot(
        &self,
        runtime: RuntimeId,
        place: &Place,
    ) -> Result<Vec<BenchmarkSuiteResult>, BenchError> {
        let first = match place {
            Place::Vm(vms) => self.boot_vms(place, &**vms).await?,
            Place::Host(_) => self.boot_host(place).await?,
            Place::Container(_) => self.boot_containers(runtime, place, self.platform_of(runtime)).await?,
        };
        let mut results = vec![first];
        if runtime == RuntimeId::Docker && super::options::is_thorough(self.options) {
            results.push(self.boot_emulated().await?);
        }
        Ok(results)
    }

    fn iteration(&self, what: &str, iteration: u32) {
        self.progress
            .step(format!("{what} {iteration}/{}", self.profile.iterations));
    }

    /// Waits until a command succeeds in `id`.
    async fn answers(&self, place: &Place, id: &InstanceId, step: &str) -> Result<(), BenchError> {
        let address = place.ready(id, self.boot_timeout(), self.cancel).await?;
        let result = place.exec(id, address.as_deref(), "true", SHORT, self.cancel).await?;
        if result.succeeded() {
            Ok(())
        } else {
            Err(BenchError::step(step, self.detail(&result)))
        }
    }

    async fn boot_vms(&self, place: &Place, vms: &dyn VmPhases) -> Result<BenchmarkSuiteResult, BenchError> {
        let mut result = suite(NAME, RuntimeId::Tart);
        let done = self.time_vms(place, vms).await;
        let done = done.map(|steps| result.steps = steps);
        self.conclude(result, done)
    }

    async fn time_vms(&self, place: &Place, vms: &dyn VmPhases) -> Result<Vec<BenchmarkStep>, BenchError> {
        let (route, timeout) = (self.route(RuntimeId::Tart), self.boot_timeout());
        let (mut clone, mut boot, mut ssh, mut total) =
            (Samples::new(), Samples::new(), Samples::new(), Samples::new());
        let (mut warm_stop, mut warm_boot) = (Samples::new(), Samples::new());
        for iteration in 1..=self.profile.iterations {
            let id = self.new_instance(place)?;
            self.iteration("iteration", iteration);
            let cloning = async { Ok(vms.clone_image(&id, &route, self.cancel).await?) };
            let ((), cloned) = self.time(cloning).await?;
            let booting = async {
                vms.provision(&id, &route, self.cancel).await?;
                Ok(vms.address(&id, timeout, self.cancel).await?)
            };
            let (_, booted) = self.time(booting).await?;
            let ((), ready) = self.time(self.answers(place, &id, "IP-to-SSH-ready")).await?;
            // The same VM once more. Its host key is pinned already.
            self.iteration("warm boot", iteration);
            let stopping = async { Ok(vms.stop(&id, self.cancel).await?) };
            let ((), stopped) = self.time(stopping).await?;
            let again = async {
                vms.provision(&id, &route, self.cancel).await?;
                self.answers(place, &id, "warm-boot").await
            };
            let ((), restarted) = self.time(again).await?;
            clone.push(cloned);
            boot.push(booted);
            ssh.push(ready);
            total.push(cloned + booted + ready);
            warm_stop.push(stopped);
            warm_boot.push(restarted);
            self.release(&id).await;
        }
        Ok(vec![
            summarized("clone", clone, None),
            summarized("boot-to-IP", boot, None),
            summarized("IP-to-SSH-ready", ssh, None),
            summarized("cold-boot-total", total, None),
            summarized("warm-stop", warm_stop, None),
            summarized("warm-boot", warm_boot, Some("stop → start → SSH-ready")),
        ])
    }

    /// The platform that the runners of `runtime` have.
    fn platform_of(&self, runtime: RuntimeId) -> LinuxPlatform {
        let config = &self.bench.config;
        let own = if runtime == RuntimeId::Docker {
            config.docker.as_ref().map(|docker| docker.platform.architecture())
        } else {
            let container = config.container.as_ref();
            container.map(|container| container.default_pool().platform)
        };
        own.unwrap_or(self.bench.native())
    }

    async fn boot_containers(
        &self,
        runtime: RuntimeId,
        place: &Place,
        platform: LinuxPlatform,
    ) -> Result<BenchmarkSuiteResult, BenchError> {
        let mut result = suite(NAME, runtime);
        result.platform = Some(platform.as_str().to_owned());
        if platform != self.bench.native() {
            result.notes.push("emulated".to_owned());
        }
        let done = self.time_starts(runtime, place, "exec-ready").await;
        let done = done.map(|[start, ready, total]| {
            result.steps = vec![
                summarized("start", start, Some("create + start")),
                summarized("exec-ready", ready, Some("running → first exec exits 0")),
                summarized("boot-total", total, None),
            ];
        });
        self.conclude(result, done)
    }

    async fn boot_host(&self, place: &Place) -> Result<BenchmarkSuiteResult, BenchError> {
        let mut result = suite(NAME, RuntimeId::Host);
        result.platform = Some(platform_name(self.usual_platform(RuntimeId::Host)).to_owned());
        result.notes.push("unisolated".to_owned());
        let done = self.time_starts(RuntimeId::Host, place, "ready").await;
        let done = done.map(|[spawn, ready, _]| {
            result.steps = vec![
                summarized("spawn", spawn, Some("work directory ready (no VM)")),
                summarized("ready", ready, Some("first exec in the scratch work directory")),
            ];
        });
        self.conclude(result, done)
    }

    /// Starts an instance again and again: how long it took to make it, then until it answered, and both together.
    async fn time_starts(&self, runtime: RuntimeId, place: &Place, ready: &str) -> Result<[Samples; 3], BenchError> {
        let route = self.route(runtime);
        let mut samples = [Samples::new(), Samples::new(), Samples::new()];
        for iteration in 1..=self.profile.iterations {
            let id = self.new_instance(place)?;
            self.iteration("iteration", iteration);
            let ((), started) = self.time(place.start(&id, &route, self.cancel)).await?;
            let ((), answered) = self.time(self.answers(place, &id, ready)).await?;
            for (samples, sample) in samples.iter_mut().zip([started, answered, started + answered]) {
                samples.push(sample);
            }
            self.release(&id).await;
        }
        Ok(samples)
    }

    /// The same image for the other architecture, if this machine has one: what emulation costs.
    async fn boot_emulated(&self) -> Result<BenchmarkSuiteResult, BenchError> {
        let runtime = RuntimeId::Docker;
        let other = match self.bench.native() {
            LinuxPlatform::Amd64 => LinuxPlatform::Arm64,
            LinuxPlatform::Arm64 => LinuxPlatform::Amd64,
        };
        let name = other.as_str();
        if self.platform_of(runtime) == other {
            let why = format!("the configured platform already is {name}");
            return Ok(skipped(NAME, runtime, why));
        }
        let image = self.bench.image(runtime);
        let words = ["image", "inspect", "--format", "{{.Os}}/{{.Architecture}}", image];
        let found = self.bench.ask("docker", &words, self.cancel).await?;
        if found.is_none_or(|found| found.stdout.trim() != name) {
            let noun = self.bench.noun();
            let why = format!("no {name} image '{image}' on this {noun} (emulation pass)");
            return Ok(BenchmarkSuiteResult {
                platform: Some(name.to_owned()),
                ..skipped(NAME, runtime, why)
            });
        }
        let place = Place::Container(self.bench.guests.docker(Some(other)));
        self.boot_containers(runtime, &place, other).await
    }
}
