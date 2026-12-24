//! The engine's estimates as `eta_status` answers them. `FleetEngine.etaStatus`.

use kinhin_fleet::EtaStatus;
use kinhin_plan::eta::{Confidence, Estimate};
use kinhin_schema::rpc;

use crate::fleet_status::number;

/// `eta_status` on the wire.
pub(crate) fn on_the_wire(status: EtaStatus) -> rpc::EtaStatus {
    let (queue_depth, job_capacity) = (number(status.queue_depth), number(status.job_capacity));
    let (queue_clear, running) = status
        .estimate
        .map(|estimate| estimates(estimate, queue_depth, job_capacity))
        .unzip();
    rpc::EtaStatus {
        enabled: status.enabled,
        lookback_days: Some(i64::from(status.lookback_days)),
        min_samples: Some(number(status.min_samples)),
        queue_clear,
        running_job_estimates: running,
        samples: Some(number(status.samples)),
        store_built: status.is_built,
    }
}

fn estimates(
    estimate: Estimate,
    queue_depth: i64,
    effective_job_capacity: i64,
) -> (rpc::QueueClearEta, Vec<rpc::RunningJobEta>) {
    let queued = estimate.queued.into_iter().map(|job| rpc::QueueJobEta {
        estimated_finish_seconds: Some(job.finish_seconds),
        id: Some(job.id),
    });
    let running = estimate.running.into_iter().map(|job| rpc::RunningJobEta {
        estimated_remaining_seconds: Some(job.remaining_seconds),
        runner: job.runner,
        vm: job.vm,
    });
    let queue_clear = rpc::QueueClearEta {
        confidence: Some(Confidence::as_str(estimate.confidence).to_owned().into()),
        effective_job_capacity,
        estimated_clear_seconds: estimate.clear_seconds,
        job_estimates: Some(queued.collect()),
        median_duration_seconds: Some(estimate.median_seconds),
        queue_depth,
        samples: number(estimate.samples),
        typical_duration_seconds: Some(estimate.mean_seconds),
    };
    (queue_clear, running.collect())
}

#[cfg(test)]
mod tests {
    use kinhin_plan::eta::{QueuedEstimate, RunningEstimate};
    use serde_json::json;

    use super::*;

    /// The names are those of Swift's `ETAStatus`.
    #[test]
    fn every_field_has_its_place() {
        let estimate = Estimate {
            samples: 1,
            mean_seconds: 2.5,
            median_seconds: 3.5,
            clear_seconds: Some(4.5),
            confidence: Confidence::Medium,
            queued: vec![QueuedEstimate {
                id: "job-1".to_owned(),
                finish_seconds: 5.5,
            }],
            running: vec![RunningEstimate {
                vm: "vm".to_owned(),
                runner: "vm-r1".to_owned(),
                remaining_seconds: 6.5,
            }],
        };
        let status = EtaStatus {
            enabled: true,
            is_built: true,
            samples: 7,
            min_samples: 8,
            lookback_days: 9,
            queue_depth: 10,
            job_capacity: 11,
            estimate: Some(estimate),
        };
        let expected = json!({
            "enabled": true, "storeBuilt": true, "samples": 7, "minSamples": 8, "lookbackDays": 9,
            "queueClear": {
                "samples": 1, "typicalDurationSeconds": 2.5, "medianDurationSeconds": 3.5, "queueDepth": 10,
                "effectiveJobCapacity": 11, "estimatedClearSeconds": 4.5, "confidence": "medium",
                "jobEstimates": [{"id": "job-1", "estimatedFinishSeconds": 5.5}],
            },
            "runningJobEstimates": [{"vm": "vm", "runner": "vm-r1", "estimatedRemainingSeconds": 6.5}],
        });
        assert_eq!(serde_json::to_value(on_the_wire(status)).unwrap(), expected);
    }
}
