//! `fleet.json` as the Swift app writes it (`StateFixtureTests.testFleet`).
#![expect(clippy::unwrap_used, reason = "helpers of these tests")]

use kinhin_domain::{InstanceNaming, RedactedText, Redactor, RunningJobStamp, RuntimeId, Timestamp, VmPhase, VmRecord};
use serde_json::{Value, json};

const FIXTURE: &str = include_str!("../../../Tests/Fixtures/state/fleet.json");

/// `value` with every number as a double: Swift writes a whole date without a decimal point, Rust with one.
fn normalized(value: Value) -> Value {
    match value {
        Value::Number(number) => json!(number.as_f64()),
        Value::Array(items) => items.into_iter().map(normalized).collect(),
        Value::Object(fields) => fields
            .into_iter()
            .map(|(key, value)| (key, normalized(value)))
            .collect(),
        other => other,
    }
}

/// The record `StateFixtureTests` made the sample from.
fn sample() -> VmRecord {
    let id = "kinhin-1797000000-a1b2".to_owned();
    let mut record = VmRecord::new(
        id.clone(),
        VmPhase::Busy,
        Timestamp::from_unix_seconds(1_797_000_000.0).unwrap(),
    );
    record.platform = Some("github".to_owned());
    record.set_runtime_id(Some(RuntimeId::Tart));
    record.runner_name = Some(id.clone());
    record.ip = Some("192.168.64.5".to_owned());
    record.job = Some("build".to_owned());
    record.cpus = Some(4);
    record.memory_gb = Some(8);
    record.repos = Some(vec!["acme/web".to_owned()]);
    record.running_jobs = Some(vec![RunningJobStamp {
        runner: id,
        job: "build".to_owned(),
        repo: Some("acme/web".to_owned()),
        enqueued_at: None,
        started_at: None,
    }]);
    record
}

#[test]
fn swifts_sample_loads_with_the_values_it_was_made_from() {
    let records: Vec<VmRecord> = serde_json::from_str(FIXTURE).unwrap();
    assert_eq!(records, [sample()]);
    assert!(InstanceNaming::default().existing_instance_id(&records[0].id).is_ok());
}

#[test]
fn swifts_sample_is_written_back_with_equal_values() {
    let records: Vec<VmRecord> = serde_json::from_str(FIXTURE).unwrap();
    let written = serde_json::to_string(&records).unwrap();
    let (written, original): (Value, Value) = (
        serde_json::from_str(&written).unwrap(),
        serde_json::from_str(FIXTURE).unwrap(),
    );
    assert_eq!(normalized(written), normalized(original));
}

struct Mask;

impl Redactor for Mask {
    fn redact(&self, text: &str) -> String {
        text.replace("secret", "[REDACTED]")
    }
}

#[test]
fn every_field_uses_swifts_name() {
    let mut record = sample();
    record.phase = VmPhase::Failed;
    record.pooled = Some(true);
    record.awaiting_job = Some(true);
    record.retiring = Some(false);
    record.image = Some("tahoe-p1".to_owned());
    record.pool = Some("big".to_owned());
    record.isolation = Some("strict".to_owned());
    record.outside_runner = Some(true);
    record.runners = Some(2);
    record.softnet = Some(true);
    record.sandbox = Some(false);
    record.runner_sudo = Some(false);
    record.unattributed_reason = Some("elsewhere".to_owned());
    record.usage = Some(kinhin_domain::ResourceUsage::default());
    record.error = Some(RedactedText::new("boom secret", &Mask));
    let started_at = Timestamp::from_reference_seconds(2.5).unwrap();
    let job = &mut record.running_jobs.as_mut().unwrap()[0];
    job.enqueued_at = Some(Timestamp::from_reference_seconds(1.0).unwrap().into());
    job.started_at = Some(started_at.into());

    let expected = json!({
        "id": "kinhin-1797000000-a1b2", "phase": "failed", "createdAt": 818_692_800.0, "updatedAt": 818_692_800.0,
        "runnerName": "kinhin-1797000000-a1b2", "ip": "192.168.64.5", "platform": "github", "runtime": "tart",
        "job": "build", "pooled": true, "awaitingJob": true, "retiring": false, "image": "tahoe-p1", "pool": "big",
        "cpus": 4, "memoryGB": 8, "isolation": "strict", "outsideRunner": true, "runners": 2, "softnet": true,
        "sandbox": false, "runnerSudo": false, "repos": ["acme/web"],
        "runningJobs": [{
            "runner": "kinhin-1797000000-a1b2", "job": "build", "repo": "acme/web", "enqueuedAt": 1.0, "startedAt": 2.5,
        }],
        "unattributedReason": "elsewhere", "usage": {}, "error": "boom [REDACTED]",
    });
    let written = serde_json::to_value(&record).unwrap();
    assert_eq!(written, expected);
    assert_eq!(serde_json::from_value::<VmRecord>(written).unwrap(), record);
}

#[test]
fn fields_of_a_newer_daemon_null_and_foreign_ids_are_tolerated() {
    let record: VmRecord = serde_json::from_value(json!({
        "id": "orchard-1", "phase": "ready", "createdAt": 1, "updatedAt": 2, "ip": null, "runtime": "firecracker",
        "invented": {"later": true},
    }))
    .unwrap();
    assert_eq!(
        (record.id.as_str(), record.ip.as_deref(), record.runtime_id()),
        ("orchard-1", None, None)
    );
}

#[test]
fn a_record_without_a_required_field_or_with_an_unknown_phase_does_not_load() {
    let complete = json!({"id": "kinhin-1", "phase": "ready", "createdAt": 1.0, "updatedAt": 1.0});
    assert!(serde_json::from_value::<VmRecord>(complete.clone()).is_ok());
    for field in ["id", "phase", "createdAt", "updatedAt"] {
        let mut record = complete.clone();
        record.as_object_mut().unwrap().remove(field);
        let error = serde_json::from_value::<VmRecord>(record).unwrap_err();
        assert_eq!(error.to_string(), format!("missing field `{field}`"));
    }
    let mut record = complete;
    record["phase"] = json!("hibernating");
    assert!(serde_json::from_value::<VmRecord>(record).is_err());
}
