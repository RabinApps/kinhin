use base64::Engine;
use serde::Serialize;
use serde_json::{json, Value};
use std::sync::Arc;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

#[derive(Serialize)]
#[allow(non_snake_case)]
struct Record { id: String, phase: &'static str, createdAt: f64, updatedAt: f64, runnerName: String, ip: String, runtime: &'static str, job: &'static str, cpus: u32, memoryGB: u32, repos: [&'static str; 2] }
fn record(i: usize) -> Record {
    Record { id: format!("kinhin-1797000000-{:08x}", i), phase: "busy", createdAt: 819347862.5, updatedAt: 819347999.25, runnerName: format!("runner-{i}"), ip: format!("192.168.64.{}", i % 250), runtime: "tart", job: "build — acme/web", cpus: 4, memoryGB: 8, repos: ["acme/web", "acme/api"] }
}
fn status(n: usize) -> String { serde_json::to_string(&json!({"running": true, "records": (0..n).map(record).collect::<Vec<_>>()})).unwrap() }

async fn handle(method: &str, big: &str) -> Option<String> {
    match method {
        "ping" => Some(json!({"pong": true, "protocol": 1}).to_string()),
        "status" => Some(status(20)),
        "status500" => Some(status(500)),
        "spawn" => {
            let out = tokio::process::Command::new("/bin/cat").arg(std::env::var("FIXTURE").unwrap()).output().await.ok()?;
            let v: Vec<Value> = serde_json::from_slice(&out.stdout).ok()?;
            Some(json!({"count": v.len()}).to_string())
        }
        "heavy" => { let v: Value = serde_json::from_str(big).ok()?; Some(json!({"count": v["jobs"].as_array()?.len()}).to_string()) }
        _ => None,
    }
}

#[tokio::main]
async fn main() {
    let path = std::env::args().nth(1).unwrap();
    let big = Arc::new(serde_json::to_string(&json!({"jobs": (0..12000).map(record).collect::<Vec<_>>()})).unwrap());
    let socket = tokio::net::UnixSocket::new_stream().unwrap();
    socket.bind(&path).unwrap();
    let listener = socket.listen(128).unwrap();
    loop {
        let (stream, _) = listener.accept().await.unwrap();
        let big = big.clone();
        tokio::spawn(async move {
            let (r, mut w) = stream.into_split();
            let mut line = String::new();
            if BufReader::new(r).read_line(&mut line).await.unwrap_or(0) == 0 { return; }
            let Ok(req) = serde_json::from_str::<Value>(&line) else { return };
            let body = handle(req["method"].as_str().unwrap_or(""), &big).await;
            let mut resp = json!({"id": req["id"], "ok": body.is_some()});
            if let Some(b) = body { resp["payload"] = base64::engine::general_purpose::STANDARD.encode(b).into(); }
            let _ = w.write_all(format!("{resp}\n").as_bytes()).await;
        });
    }
}
