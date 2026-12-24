//! What the Swift daemon answers, read by the Rust client. The files in `tests/swift` are the payloads of a debug
//! build of `kinhin` at commit 237a9abe on Linux: its fleet ran one job of a real Gitea in Docker, and a second one
//! waited. Only the prefix of the instance names, the address of the forge, the name of the image and the support
//! directory were replaced; the order of the keys and the escapes are Swift's.
#![cfg(test)]

use std::fs;
use std::path::Path;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_daemon::{Client, Connect, Error, Stream};
use kinhin_schema::Base64Json;
use kinhin_schema::rpc::PipelineLogRequest;
use serde::Serialize;
use serde_json::{Value, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt, duplex};

const VM: &str = "kinhin-1798095765-727488a6";

/// A daemon that answers every request with one payload.
struct Swift(Vec<u8>);

#[async_trait]
impl Connect for Swift {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        let (ours, mut theirs) = duplex(64 * 1024);
        let payload = Base64Json::from_document(self.0.clone());
        tokio::spawn(async move {
            let mut request = vec![0; 4096];
            let length = theirs.read(&mut request).await.unwrap();
            let request: Value = serde_json::from_slice(&request[..length]).unwrap();
            let answer = json!({"id": request["id"], "ok": true, "payload": payload});
            theirs.write_all(format!("{answer}\n").as_bytes()).await.unwrap();
        });
        Ok(Box::new(ours))
    }
}

fn payload(name: &str) -> Vec<u8> {
    let folder = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/swift");
    fs::read(folder.join(format!("{name}.json"))).unwrap()
}

fn swift(name: &str) -> Client {
    Client::over(Arc::new(Swift(payload(name))))
}

/// Nothing of the payload is lost or changed when Rust writes it again.
fn assert_whole(name: &str, read: &impl Serialize) {
    let original: Value = serde_json::from_slice(&payload(name)).unwrap();
    assert_eq!(numbers_as_doubles(json!(read)), numbers_as_doubles(original), "{name}");
}

/// Swift writes a whole double without a decimal point, Rust with one.
fn numbers_as_doubles(value: Value) -> Value {
    match value {
        Value::Number(number) => json!(number.as_f64()),
        Value::Array(items) => items.into_iter().map(numbers_as_doubles).collect(),
        Value::Object(fields) => fields
            .into_iter()
            .map(|(key, value)| (key, numbers_as_doubles(value)))
            .collect(),
        other => other,
    }
}

#[tokio::test]
async fn a_status_of_swift_is_read_whole() {
    let status = swift("status").status(true).await.unwrap();
    assert_whole("status", &status);
    assert_eq!((status.running, status.queue_depth, status.desired), (true, 1, 1));
    assert_eq!(status.records[0].id, VM);
    assert_eq!(status.records[0].phase.as_str(), "busy");
    assert_eq!(status.queued_jobs.unwrap().len(), 1);
}

#[tokio::test]
async fn the_version_and_methods_of_swift_are_read_whole() {
    let ping = swift("ping").ping().await.unwrap();
    assert_whole("ping", &ping);
    assert_eq!(ping.protocol, Some(1));
}

#[tokio::test]
async fn the_log_of_swift_is_read_whole() {
    let entries = swift("logs").logs().await.unwrap();
    assert_whole("logs", &entries);
    assert_eq!(entries.last().unwrap().component, VM);
}

#[tokio::test]
async fn the_pipeline_of_swift_is_read_whole() {
    let detail = swift("pipeline-detail").pipeline_detail(VM).await.unwrap().unwrap();
    assert_whole("pipeline-detail", &detail);
    let asked = PipelineLogRequest {
        id: VM.to_owned(),
        job_id: detail.jobs[0].id.clone(),
        step_index: None,
    };
    let log = swift("pipeline-log").pipeline_log(&asked).await.unwrap().unwrap();
    assert_whole("pipeline-log", &log);
    assert!(log.text.ends_with("tick 14\n"));
}

/// The Rust daemon has neither yet, but the Rust command may talk to a Swift daemon.
#[tokio::test]
async fn what_only_swift_serves_is_read_whole() {
    let healing = swift("healing-status").healing_status().await.unwrap();
    assert_whole("healing-status", &healing);
    let telemetry = swift("telemetry-status").telemetry_status().await.unwrap();
    assert_whole("telemetry-status", &telemetry);
}
