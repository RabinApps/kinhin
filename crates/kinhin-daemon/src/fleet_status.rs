//! The engine's status as `status` answers it. `FleetEngine.status` and `Daemon.answerWithoutEngine`.

use std::collections::BTreeMap;

use kinhin_domain::{JobResources, ResourceUsage, Timestamp};
use kinhin_fleet::{Alert, AttachedForge, FleetStatus, QueuedJob, Usage};
use kinhin_plan::cadence::Slowdown;
use kinhin_schema::rpc;

use crate::healing;

/// `status` on the wire. `is_partitioned` says whether the config has `runtimes:`: only then does Swift list the share
/// of each runtime.
pub(crate) fn on_the_wire(status: FleetStatus, is_partitioned: bool) -> rpc::FleetStatus {
    let runtime = status.runtime.as_str();
    let rate_limit_reset_at = status.slowdown.and_then(|slowdown| match slowdown {
        Slowdown::ApiBudget(reset) => Some(reset.into()),
        Slowdown::Idle => None,
    });
    // Before the first look at the queue nothing is known about it, which is not the same as an empty one.
    let has_looked = status.queue_polled_at.is_some();
    let last_error = status.last_error().map(str::to_owned);
    rpc::FleetStatus {
        alerts: (!status.alerts.is_empty()).then(|| status.alerts.iter().map(alert).collect()),
        auto_resume: Some(status.auto_resume),
        capacity_by_runtime: is_partitioned.then(|| {
            let shares = status.capacity_by_runtime.iter();
            shares
                .map(|(runtime, cap)| (runtime.as_str().to_owned(), cap.to_string()))
                .collect()
        }),
        capacity_cap: status.capacity_cap,
        // The service knows the file.
        config_changed: None,
        current_poll_interval: status.current_poll_interval.map(i64::from),
        desired: status.desired,
        disk_pressure_notice: status.disk_pressure_notice,
        draining: Some(status.draining),
        forges: Some(status.forges.into_iter().map(forge).collect()),
        healing: Some(healing::on_the_wire(status.healing)),
        host: None,
        image_notice: status.image_notice,
        job_capacity: status.job_capacity,
        last_error,
        paused: status.paused,
        poll_interval: Some(i64::from(status.poll_interval)),
        poll_slowdown: status.slowdown.map(|slowdown| slowdown.as_str().to_owned()),
        queue_by_forge: has_looked.then(|| counts(status.queue_by_forge)),
        queue_by_repo: status.queue_by_repo.map(counts),
        queue_depth: number(status.queue_depth),
        queue_polled_at: status.queue_polled_at.map(Into::into),
        queued_jobs: has_looked.then(|| status.queued_jobs.into_iter().map(queued_job).collect()),
        rate_limit_reset_at,
        records: status.records.into_iter().map(record).collect(),
        running: status.running,
        running_by_repo: status.running_by_repo.map(counts),
        start_retry_at: status.start_retry_at.map(Into::into),
        // They run beside the fleet, which knows nothing of them.
        machine_job: None,
        running_tasks: None,
        runtime: Some(runtime.to_owned()),
        updated_at: status.updated_at.into(),
    }
}

/// Adds the CPU and memory in use, as far as they were measured.
pub(crate) fn add_usage(status: &mut rpc::FleetStatus, usage: &Usage) {
    status.host = usage.host.map(|host| rpc::HostUsage {
        cpu_percent: host.cpu_percent,
        memory_total_gb: host.memory_total_gb,
        memory_used_gb: host.memory_used_gb,
    });
    for record in &mut status.records {
        record.usage = usage.by_instance.get(&record.id).copied().map(resource_usage);
    }
}

pub(crate) fn resource_usage(usage: ResourceUsage) -> rpc::ResourceUsage {
    rpc::ResourceUsage {
        cpu_percent: usage.cpu_percent,
        disk_used_gb: usage.disk_used_gb,
        memory_limit_mb: usage.memory_limit_mb,
        memory_used_mb: usage.memory_used_mb,
    }
}

/// Adds what is wrong with the config file since the fleet of `status` was made from it. An alert of the fleet itself
/// stays the newest one, which is `lastError`.
pub(crate) fn add_file_problem(status: &mut rpc::FleetStatus, problem: String) {
    status.last_error.get_or_insert_with(|| problem.clone());
    let alert = rpc::FleetStatusAlert {
        message: problem,
        source: "config".to_owned(),
    };
    status.alerts.get_or_insert_default().insert(0, alert);
}

/// The status of a daemon that has no fleet, because of `reason`. The alert tells it from a fleet the user stopped.
pub(crate) fn without_fleet(reason: &str, now: Timestamp) -> rpc::FleetStatus {
    rpc::FleetStatus {
        alerts: Some(vec![rpc::FleetStatusAlert {
            message: reason.to_owned(),
            source: "startup".to_owned(),
        }]),
        auto_resume: None,
        capacity_by_runtime: None,
        capacity_cap: 0,
        config_changed: None,
        current_poll_interval: None,
        desired: 0,
        disk_pressure_notice: None,
        draining: None,
        forges: None,
        healing: None,
        host: None,
        image_notice: None,
        job_capacity: 0,
        last_error: Some(reason.to_owned()),
        paused: false,
        poll_interval: None,
        poll_slowdown: None,
        queue_by_forge: None,
        queue_by_repo: None,
        queue_depth: 0,
        queue_polled_at: None,
        queued_jobs: None,
        rate_limit_reset_at: None,
        records: Vec::new(),
        running: false,
        running_by_repo: None,
        machine_job: None,
        running_tasks: None,
        runtime: None,
        start_retry_at: None,
        updated_at: now.into(),
    }
}

pub(crate) fn number(count: usize) -> i64 {
    i64::try_from(count).unwrap_or(i64::MAX)
}

fn counts(counts: BTreeMap<String, usize>) -> BTreeMap<String, i64> {
    counts.into_iter().map(|(name, count)| (name, number(count))).collect()
}

fn alert(alert: &Alert) -> rpc::FleetStatusAlert {
    rpc::FleetStatusAlert {
        message: alert.message.as_str().to_owned(),
        source: alert.source.clone(),
    }
}

fn forge(attached: AttachedForge) -> rpc::AttachedForge {
    rpc::AttachedForge {
        account: attached.account,
        attributes_by_repo: attached.attributes_by_repo,
        forge: attached.forge.as_str().to_owned().into(),
    }
}

fn queued_job(job: QueuedJob) -> rpc::FleetJobsReportEntry {
    rpc::FleetJobsReportEntry {
        enqueued_at: job.enqueued_at.map(Into::into),
        forge: job.account,
        id: Some(job.id),
        image: job.image,
        name: job.name,
        pinned: job.pinned.then_some(true),
        pool: Some(job.pool.as_str().to_owned()),
        position: Some(number(job.position)),
        repo: job.repo,
        runner: None,
        started_at: None,
        resources: job.resources.map(job_resources),
        unservable: job.unservable,
        vm: None,
    }
}

fn job_resources(asked: JobResources) -> rpc::JobResources {
    rpc::JobResources {
        cpus: asked.cpus,
        memory_gb: asked.memory_gb,
    }
}

fn record(record: kinhin_domain::VmRecord) -> rpc::VmRecord {
    let running_job = |job: kinhin_domain::RunningJobStamp| rpc::RunningJobStamp {
        enqueued_at: job.enqueued_at,
        job: job.job,
        repo: job.repo,
        runner: job.runner,
        started_at: job.started_at,
    };
    rpc::VmRecord {
        awaiting_job: record.awaiting_job,
        cpus: record.cpus,
        created_at: record.created_at,
        error: record.error.map(|error| error.as_str().to_owned()),
        id: record.id,
        image: record.image,
        ip: record.ip,
        isolation: record.isolation,
        job: record.job,
        memory_gb: record.memory_gb,
        outside_runner: record.outside_runner,
        phase: record.phase.as_str().to_owned().into(),
        requested: record.requested.map(job_resources),
        platform: record.platform,
        pool: record.pool,
        pooled: record.pooled,
        repos: record.repos,
        retiring: record.retiring,
        runner_name: record.runner_name,
        runner_sudo: record.runner_sudo,
        runners: record.runners,
        running_jobs: record
            .running_jobs
            .map(|jobs| jobs.into_iter().map(running_job).collect()),
        runtime: record.runtime,
        sandbox: record.sandbox,
        softnet: record.softnet,
        unattributed_reason: record.unattributed_reason,
        updated_at: record.updated_at,
        usage: record.usage.map(resource_usage),
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{ForgeId, RedactedText, RuntimeId, VmRecord};
    use kinhin_fleet::healing::HealingStatus;
    use kinhin_testkit::control::Unmasked;
    use serde_json::{Value, json};

    use super::*;

    fn at(seconds: u32) -> Timestamp {
        Timestamp::from_reference_seconds(f64::from(seconds)).unwrap()
    }

    /// Every field that a record can have.
    fn full_record() -> Value {
        json!({
            "id": "kinhin-1-deadbeef", "phase": "busy", "createdAt": 1.0, "updatedAt": 2.0, "runnerName": "a runner",
            "ip": "10.0.0.2", "platform": "gitea", "runtime": "docker", "job": "build", "pooled": true,
            "awaitingJob": false, "retiring": true, "image": "an image", "pool": "a pool", "cpus": 3, "memoryGB": 4, "requested": {"cpus": 3, "memoryGB": 4},
            "isolation": "shared", "outsideRunner": false, "runners": 2, "softnet": true, "sandbox": false,
            "runnerSudo": true, "repos": ["acme/api"],
            "runningJobs": [{
                "runner": "a runner", "job": "build", "repo": "acme/api", "enqueuedAt": 5.0, "startedAt": 6.0,
            }],
            "unattributedReason": "a reason", "error": "an error",
            "usage": {"cpuPercent": 7.5, "memoryUsedMB": 8, "memoryLimitMB": 9, "diskUsedGB": 10},
        })
    }

    fn full_status() -> FleetStatus {
        let counts = |count| [("acme/api".to_owned(), count)].into();
        FleetStatus {
            running: true,
            start_retry_at: Some(at(7)),
            paused: false,
            draining: true,
            auto_resume: true,
            poll_interval: 20,
            current_poll_interval: Some(60),
            slowdown: Some(Slowdown::ApiBudget(at(3))),
            queue_polled_at: Some(at(4)),
            queue_depth: 11,
            queue_by_forge: counts(12),
            queue_by_repo: Some(counts(13)),
            queued_jobs: vec![QueuedJob {
                id: "gitea-1".to_owned(),
                name: "test".to_owned(),
                repo: Some("acme/api".to_owned()),
                account: "gitea".to_owned(),
                enqueued_at: Some(at(5)),
                position: 2,
                pool: RuntimeId::Docker,
                image: Some("xcode".to_owned()),
                unservable: Some("no image".to_owned()),
                resources: Some(JobResources {
                    cpus: Some(8),
                    memory_gb: None,
                }),
                pinned: true,
            }],
            running_by_repo: Some(counts(14)),
            desired: 15,
            capacity_cap: 16,
            job_capacity: 17,
            capacity_by_runtime: [(RuntimeId::AppleContainer, 19), (RuntimeId::Docker, 18)].into(),
            runtime: RuntimeId::Docker,
            forges: vec![AttachedForge {
                account: "gitea".to_owned(),
                forge: ForgeId::Gitea,
                attributes_by_repo: true,
            }],
            records: vec![serde_json::from_value(full_record()).unwrap()],
            alerts: ["the first", "the last"]
                .map(|message| Alert {
                    source: format!("about {message}"),
                    message: RedactedText::new(message, &Unmasked),
                })
                .into(),
            image_notice: Some("baking an image".to_owned()),
            disk_pressure_notice: Some("the disk is full".to_owned()),
            healing: HealingStatus {
                enabled: true,
                automatic: true,
                advisor: None,
                events: Vec::new(),
            },
            updated_at: at(6),
        }
    }

    #[test]
    fn every_field_has_its_place() {
        let status = serde_json::to_value(on_the_wire(full_status(), true)).unwrap();
        let expected = json!({
            "running": true, "paused": false, "draining": true, "autoResume": true, "pollInterval": 20,
            "currentPollInterval": 60, "pollSlowdown": "API budget low", "rateLimitResetAt": 3.0,
            "queuePolledAt": 4.0, "queueDepth": 11, "queueByForge": {"acme/api": 12}, "queueByRepo": {"acme/api": 13},
            "queuedJobs": [{
                "id": "gitea-1", "name": "test", "repo": "acme/api", "forge": "gitea", "enqueuedAt": 5.0,
                "position": 2, "pool": "docker", "image": "xcode",
                "unservable": "no image", "pinned": true, "resources": {"cpus": 8},
            }],
            "runningByRepo": {"acme/api": 14}, "desired": 15, "capacityCap": 16, "jobCapacity": 17,
            "capacityByRuntime": {"appleContainer": "19", "docker": "18"}, "runtime": "docker",
            "forges": [{"account": "gitea", "forge": "gitea", "attributesByRepo": true}],
            "records": [full_record()],
            "alerts": [
                {"source": "about the first", "message": "the first"},
                {"source": "about the last", "message": "the last"},
            ],
            "lastError": "the last", "imageNotice": "baking an image",
            "diskPressureNotice": "the disk is full", "updatedAt": 6.0, "startRetryAt": 7.0,
            "healing": {"enabled": true, "automatic": true, "events": []},
        });
        assert_eq!(status, expected);
    }

    /// The record in the test above has all of them: a key that the domain does not know would be lost here.
    #[test]
    fn the_full_record_is_one() {
        let record: VmRecord = serde_json::from_value(full_record()).unwrap();
        assert_eq!(serde_json::to_value(record).unwrap(), full_record());
    }

    #[test]
    fn what_is_not_known_is_left_out() {
        let status = FleetStatus {
            slowdown: Some(Slowdown::Idle),
            queue_polled_at: None,
            alerts: Vec::new(),
            ..full_status()
        };
        let status = on_the_wire(status, false);
        assert_eq!(status.poll_slowdown.as_deref(), Some("idle"));
        assert_eq!(status.rate_limit_reset_at, None);
        assert_eq!((status.queue_by_forge, status.queued_jobs), (None, None));
        assert_eq!((status.alerts, status.last_error), (None, None));
        assert_eq!(status.capacity_by_runtime, None);
    }
}
