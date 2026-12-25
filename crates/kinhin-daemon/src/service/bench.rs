//! The `bench_*` methods.

use std::sync::Arc;

use kinhin_features::bench::validate;
use kinhin_schema::rpc::{BenchReportEntry, BenchReportsReply, BenchStartReply, BenchmarkOptions};

use super::{Fleet, Service};
use crate::bench::FleetOfDaemon;
use crate::{Answer, Refusal};

impl Service {
    /// Starts a benchmark, unless what is asked for makes no sense or another one runs.
    pub(super) async fn start_benchmark(&self, options: BenchmarkOptions) -> Result<Answer, Refusal> {
        if self.tasks.scheduler.is_draining() {
            return Err(Refusal::new("the daemon is about to restart, so it starts nothing new"));
        }
        let config = match self.fleet() {
            Fleet::Present(built) => Some(built.config.clone()),
            Fleet::Missing(_) => None,
        };
        let fleet = FleetOfDaemon {
            daemon: self.daemon.clone(),
            stop: self.stop.clone(),
        };
        let made = self.workshop.away(move |workshop| -> Result<_, Refusal> {
            validate(&options, &*workshop.os, &workshop.home)?;
            let config = config.map_or_else(|| workshop.config(), Ok)?;
            Ok((workshop.bench(config, Some(Arc::new(fleet)))?, options))
        });
        let (bench, options) = made.await.flatten()?;
        let run_id = bench.new_run_id()?;
        let id = run_id.clone();
        self.benchmarks.start(run_id.clone(), |progress, cancel| async move {
            bench.run(&id, &options, &progress, &cancel).await
        })?;
        Answer::with(&BenchStartReply { run_id })
    }

    /// Removes what a benchmark of a daemon left that was killed. Without a config there is nothing to look with.
    pub(crate) async fn clear_up_benchmarks(&self) {
        let made = self.workshop.away(|workshop| {
            let config = workshop.config().ok()?;
            workshop.bench(config, None).ok()
        });
        if let Ok(Some(bench)) = made.await {
            bench.clear_up().await;
        }
    }

    /// The runs that left a report, the newest first.
    pub(super) async fn bench_reports(&self) -> Result<Answer, Refusal> {
        let reports = self.workshop.away(|workshop| workshop.bench_reports().list()).await;
        let entry = |report: kinhin_schema::rpc::BenchmarkReport| BenchReportEntry {
            run_id: report.run_id,
            started_at: report.started_at,
        };
        reports.and_then(|reports| {
            let reports = reports.into_iter().map(entry).collect();
            Answer::with(&BenchReportsReply { reports })
        })
    }

    pub(super) async fn bench_report(&self, run_id: String) -> Result<Answer, Refusal> {
        let find = move |workshop: &crate::Workshop| workshop.bench_reports().find(&run_id).map_err(Refusal::from);
        let found = self.workshop.away(find).await.flatten()?;
        Answer::with(&found)
    }
}
