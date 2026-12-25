//! The casual and the large suite: what jobs usually do, timed in a guest that both share. `WorkflowBenchmark.swift`.

use std::time::Duration;

use kinhin_domain::bench::{BenchmarkStep, BenchmarkSuiteResult};

use super::context::{Run, SHORT, Timed, USUAL, bytes, left_out, suite, summarized};
use super::place::Guest;
use super::{BenchError, scripts};

/// How long a build or a pass over a large file may take.
const LONG: Duration = Duration::from_mins(30);
const QUARTER: Duration = Duration::from_mins(15);

impl Run<'_> {
    pub(super) async fn casual(&self, guest: &Guest) -> Result<BenchmarkSuiteResult, BenchError> {
        let mut result = suite("casual", guest.runtime);
        result.platform = Some(guest.platform_name().to_owned());
        let done = self.time_casual(guest, &mut result.steps).await;
        self.conclude(result, done)
    }

    async fn time_casual(&self, guest: &Guest, steps: &mut Vec<BenchmarkStep>) -> Result<(), BenchError> {
        steps.push(self.exec_overhead(guest).await?);
        let moved = bytes(self.profile.tree_mb);
        for (name, script) in [
            ("file-create", scripts::create_tree(self.profile.tree_mb)),
            ("tar-gzip", scripts::TAR_GZIP.to_owned()),
            ("untar", scripts::UNTAR.to_owned()),
            ("checksum", scripts::HASH_TREE.to_owned()),
        ] {
            steps.push(self.step(guest, Timed::new(name, script).moving(moved)).await?);
        }
        let commit = Timed::new("git-commit", scripts::GIT_COMMIT);
        let commit = commit.after(scripts::git_setup(self.profile.git_files));
        steps.push(self.step(guest, commit).await?);
        steps.push(self.swift_build(guest).await?);
        self.clean(guest, "rm -rf tree base.bin tree.tgz untar repo swiftpkg")
            .await;
        Ok(())
    }

    async fn swift_build(&self, guest: &Guest) -> Result<BenchmarkStep, BenchError> {
        const NAME: &str = "swift-build";
        if !self.run(guest, scripts::HAS_SWIFT, USUAL).await?.succeeded() {
            let why = "no Swift toolchain in the image".to_owned();
            return Ok(left_out(NAME, Some(why)));
        }
        let build = Timed::new(NAME, scripts::SWIFT_BUILD).within(LONG);
        let build = build.after(scripts::swift_setup(self.profile.swift_files));
        self.step(guest, build).await
    }

    /// What the way into the guest costs, which every other step includes once.
    async fn exec_overhead(&self, guest: &Guest) -> Result<BenchmarkStep, BenchError> {
        const NAME: &str = "exec-overhead";
        self.progress.step(NAME);
        let mut samples = Vec::new();
        for _ in 0..self.profile.overhead_loops {
            let (result, took) = self.time(guest.exec("true", SHORT, self.cancel)).await?;
            if !result.succeeded() {
                return Err(BenchError::step(NAME, self.detail(&result)));
            }
            samples.push(took);
        }
        Ok(summarized(NAME, samples, Some("one empty command per sample")))
    }

    pub(super) async fn large(&self, guest: &Guest) -> Result<BenchmarkSuiteResult, BenchError> {
        let mut result = suite("large", guest.runtime);
        result.platform = Some(guest.platform_name().to_owned());
        let done = self.time_large(guest, &mut result.steps).await;
        self.conclude(result, done)
    }

    async fn time_large(&self, guest: &Guest, steps: &mut Vec<BenchmarkStep>) -> Result<(), BenchError> {
        let moved = bytes(self.profile.blob_mb);
        for (name, script) in [
            ("disk-write", scripts::disk_write(self.profile.blob_mb)),
            ("disk-read", scripts::DISK_READ.to_owned()),
            ("disk-checksum", scripts::HASH_BLOB.to_owned()),
        ] {
            let timed = Timed::new(name, script).moving(moved).within(LONG);
            steps.push(self.step(guest, timed).await?);
        }
        self.clean(guest, "rm -f blob.bin").await;
        let gzip = Timed::new("cpu-gzip", scripts::cpu_gzip(self.profile.cpu_mb)).within(QUARTER);
        let gzip = gzip.after(scripts::cpu_setup(self.profile.cpu_mb));
        steps.push(self.step(guest, gzip).await?);
        self.clean(guest, "rm -f rand.bin").await;
        if let Some(url) = &self.options.network_url {
            let clone = Timed::new("git-clone", scripts::git_clone(url.trim())).within(QUARTER);
            steps.push(self.step(guest, clone).await?);
            self.clean(guest, "rm -rf clone").await;
        }
        Ok(())
    }
}
