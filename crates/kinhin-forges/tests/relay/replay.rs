//! Replays the transcripts in `Tests/RelayContract/transcripts`, which its README explains. `RelayTranscriptReplayTests`

use std::time::Duration;

use kinhin_domain::{ForgeListener as _, ResourceUsage, RuntimeId};
use kinhin_forges::relay::{PoolFacts, RelayError, RelaySnapshot};
use serde_json::{Value, json};

use crate::contract::{Contract, folder};
use crate::relay::{Machine, Options, Relay, mac};

fn runtime(id: &str) -> RuntimeId {
    let all = [
        RuntimeId::Tart,
        RuntimeId::AppleContainer,
        RuntimeId::Docker,
        RuntimeId::Host,
    ];
    all.into_iter().find(|runtime| runtime.as_str() == id).unwrap()
}

/// Whether `actual` has all of `expected`. `*` is any value, and `<absent>` is none.
fn contains(actual: Option<&Value>, expected: &Value) -> bool {
    match (actual, expected) {
        (None, expected) => expected == "<absent>",
        (Some(_), Value::String(text)) if text == "*" => true,
        (Some(Value::Object(actual)), Value::Object(expected)) => {
            expected.iter().all(|(key, value)| contains(actual.get(key), value))
        }
        (Some(Value::Array(actual)), Value::Array(expected)) => {
            actual.len() == expected.len() && actual.iter().zip(expected).all(|(a, e)| contains(Some(a), e))
        }
        (Some(actual), expected) => actual == expected || (actual.is_number() && actual.as_f64() == expected.as_f64()),
    }
}

fn options(setup: &Value) -> Options {
    let mut options = Options::default();
    if let Some(pools) = setup["pools"].as_object() {
        let number = |pool: &Value, key: &str, usual: u64| pool[key].as_u64().unwrap_or(usual);
        let pools = pools.iter().map(|(id, pool)| {
            let facts = PoolFacts {
                slots: number(pool, "slots", 1).try_into().unwrap(),
                room: number(pool, "slots", 1).try_into().unwrap(),
                cpus: number(pool, "cpus", 4).try_into().unwrap(),
                memory_mb: number(pool, "memoryMB", 8192).try_into().unwrap(),
            };
            (runtime(id), facts)
        });
        options.facts = mac(&[]);
        options.facts.pools = pools.collect();
    }
    if let Some(version) = setup["kinhinVersion"].as_str() {
        version.clone_into(&mut options.version);
    }
    if let Some(limit) = setup["claimTimeoutMs"].as_u64() {
        options.claim_limit = Duration::from_millis(limit);
    }
    if setup["failSave"] == true {
        options.save_token = Some(std::sync::Arc::new(|_| Err("keychain locked".to_owned())));
    }
    options
}

fn state(snapshot: &RelaySnapshot, machine: &Machine, relay: &Relay) -> Value {
    let error = match &snapshot.problem {
        None => "none".to_owned(),
        Some(RelayError::Revoked) => "revoked".to_owned(),
        Some(RelayError::Replaced) => "replaced".to_owned(),
        Some(RelayError::UpdateRequired { minimum, .. }) => format!("updateRequired:{minimum}"),
        Some(RelayError::Rejected(why)) => format!("rejected:{why}"),
        Some(other) => other.to_string(),
    };
    let finished = snapshot.finished.iter();
    let finished: Vec<_> = finished
        .map(|run| json!({"routeId": run.route_id, "conclusion": run.conclusion}))
        .collect();
    let tokens = relay.tokens();
    json!({
        "connected": snapshot.is_connected, "paused": snapshot.is_paused, "pausedBy": snapshot.paused_by,
        "queued": snapshot.queued, "running": snapshot.running, "connections": tokens.len(), "tokens": tokens,
        "saved": *machine.saved.lock().unwrap(), "finished": finished, "error": error,
        "waiting": {
            "jobs": snapshot.waiting.jobs, "spilled": snapshot.waiting.spilled, "message": snapshot.waiting.message,
        },
    })
}

fn act(step: &Value, action: &str, machine: &Machine) {
    let runner = step["runner"].as_str().unwrap_or("vm-1");
    let number = |key: &str, usual: u64| step[key].as_u64().unwrap_or(usual).try_into().unwrap();
    let listener = &machine.listener;
    match action {
        "claim" => {
            let run = listener.claim(runner, step["pool"].as_str().map(runtime));
            let config = run.as_ref().map(|run| run.jit_config.expose().as_str());
            assert_eq!(config, step["expect"].as_str());
            if let Some(saves) = step["savesCache"].as_bool() {
                assert_eq!(run.unwrap().job.unwrap().saves_cache, Some(saves));
            }
        }
        "started" => listener.runner_started(runner, number("cpus", 4), number("memoryMB", 8192)),
        "usage" => {
            let usage = ResourceUsage {
                cpu_percent: step["cpuPercent"].as_f64(),
                memory_used_mb: step["memoryMB"].as_i64(),
                ..ResourceUsage::default()
            };
            listener.record_usage(runner, &usage);
        }
        "ended" => {
            let message = step["message"].as_str().map(ToOwned::to_owned);
            listener.runner_ended(runner, step["succeeded"].as_bool().unwrap_or(true), message);
        }
        "tick" => {
            machine.rig.clock.advance(Duration::from_secs(1));
            listener.beat();
        }
        "drain" => listener.set_draining(step["on"].as_bool().unwrap_or(true)),
        other => panic!("unknown step {other}"),
    }
}

async fn replay(name: &str, transcript: &Value) {
    let mut relay = Relay::start().await;
    if let Some(minimum) = transcript["setup"]["clients"]["min"].as_str() {
        relay.needs(minimum);
    }
    let machine = Machine::new(&relay, options(&transcript["setup"]));
    machine.listener.start().await;
    let contract = Contract::load();
    for (index, step) in transcript["steps"].as_array().unwrap().iter().enumerate() {
        println!("{name}, step {index}: {step}");
        if let Some(frame) = step.get("server") {
            let problems = contract.problems(frame, "SocketServerFrame");
            assert!(problems.is_empty() || step["offContract"] == true, "{problems:?}");
            relay.send(frame);
        } else if let Some(expected) = step.get("client") {
            let frame = relay.hear().await;
            assert!(contains(Some(&frame), expected), "kinhin sent {frame}");
        } else if let Some(action) = step["engine"].as_str() {
            act(step, action, &machine);
        } else if let Some(code) = step["close"].as_u64() {
            let reason = step["reason"].as_str().unwrap_or_default();
            relay.close(code.try_into().unwrap(), reason).await;
        } else {
            let expected = step.get("expect").expect("a step that is known");
            let is_there = |snapshot: &RelaySnapshot| contains(Some(&state(snapshot, &machine, &relay)), expected);
            machine.until(is_there).await;
        }
    }
    machine.listener.stop().await;
    let is_status = |frame: &Value| frame["tag"] == "Status" || frame["_tag"] == "Ping";
    let mut rest = relay.rest();
    rest.retain(|frame| !is_status(frame));
    assert_eq!(rest, Vec::<Value>::new(), "{name}: kinhin also sent this");
}

#[tokio::test]
async fn every_transcript_replays() {
    let files = std::fs::read_dir(folder().join("transcripts")).unwrap();
    let mut files: Vec<_> = files.map(|file| file.unwrap().path()).collect();
    files.sort();
    assert!(files.len() >= 13, "{files:?}");
    for file in files {
        let transcript = serde_json::from_slice(&std::fs::read(&file).unwrap()).unwrap();
        replay(&file.file_name().unwrap().to_string_lossy(), &transcript).await;
    }
}
