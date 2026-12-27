//! What goes over the connection: version 2 of Relay's machine protocol, an Effect RPC with JSON. `RelayWire.swift`;
//! `Tests/RelayContract/machine-contract.json` is the contract.
//!
//! The first request is `Connect`. It never ends: what the server has to say comes as chunks of its stream, and each is
//! acknowledged. A server that is newer may send what kinhin does not know, and that is skipped.

use kinhin_bootstrap::PushedRunner;
use kinhin_domain::Secret;
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use super::server::is_forge_server;
use super::usage::Usage;
use crate::json::lenient;

/// The version of the protocol. Relay has an older one, which kinhin does not speak.
pub(super) const PROTOCOL: u32 = 2;
/// The name of kinhin in the protocol.
pub(super) const CLIENT: &str = "kinhin";
/// What kinhin does beyond the least that the protocol asks for.
pub(super) const CAPABILITIES: [&str; 3] = ["rotatesToken", "hearsWaiting", "jobFinished"];
/// The servers besides GitHub whose jobs it runs. Not Forgejo: nobody has tried its runner for one job yet.
pub(super) const OTHER_FORGES: [&str; 2] = ["forge:gitea", "forge:gitlab"];

/// What a request is about.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
pub(super) enum Tag {
    Connect,
    Status,
    JobUpdate,
    TokenSaved,
}

/// What kinhin sends.
#[derive(Debug)]
pub(super) enum Outgoing {
    Request { tag: Tag, payload: Value },
    Ack(String),
    Ping,
}

impl Outgoing {
    pub(super) fn request(tag: Tag, payload: impl Serialize) -> Self {
        // What is sent are structs of numbers and texts, which are always JSON.
        let payload = serde_json::to_value(payload).unwrap_or_default();
        Self::Request { tag, payload }
    }

    /// The text to send. A request gets the number `id`.
    pub(super) fn encode(&self, id: u64) -> String {
        let frame = match self {
            Self::Request { tag, payload } => {
                json!({"_tag": "Request", "id": id.to_string(), "tag": tag, "payload": payload, "headers": []})
            }
            Self::Ack(request) => json!({"_tag": "Ack", "requestId": request}),
            Self::Ping => json!({"_tag": "Ping"}),
        };
        frame.to_string()
    }
}

/// How a run went.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub(super) enum RunState {
    Started,
    /// The runner ended by itself. How the job went is GitHub's to say.
    Finished,
    Failed,
    /// It never started here, so Relay can send it elsewhere.
    Declined,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct JobUpdate {
    pub(super) route_id: String,
    pub(super) state: RunState,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) message: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) usage: Option<Usage>,
}

/// One job for this machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Run {
    /// Relay's name for it.
    pub route_id: String,
    /// The pool it is for.
    pub(super) pool_id: String,
    /// What GitHub's runner starts with, or [`PushedRunner::to_config`] of another server's.
    pub jit_config: Secret<String>,
    /// The part of it that another server's runner logs in with.
    pub(super) token: Option<Secret<String>>,
    /// The job, to show it.
    pub job: Option<RunJob>,
}

/// What Relay tells about the job of a run.
#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RunJob {
    /// Its name.
    pub name: String,
    /// The workflow it is in.
    #[serde(default, deserialize_with = "lenient")]
    pub workflow: Option<String>,
    /// The repository, as `owner/name`.
    #[serde(default, deserialize_with = "lenient")]
    pub repo: Option<String>,
    /// Its page.
    #[serde(default, deserialize_with = "lenient")]
    pub url: Option<String>,
    /// Whether it may save to the caches of its repository. Only trusted runs may.
    #[serde(default, deserialize_with = "lenient")]
    pub saves_cache: Option<bool>,
}

/// The jobs that wait for room on this machine.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Waiting {
    /// How many there are.
    pub jobs: u64,
    /// Those that wait longest.
    pub queue: Vec<WaitingJob>,
    /// When jobs of the last hour went elsewhere because this machine was full, in milliseconds since 1970.
    pub spilled: Vec<i64>,
    /// The same in words.
    pub message: String,
}

/// A job that waits for room.
#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
pub struct WaitingJob {
    /// The repository.
    pub repo: String,
    /// Since when, in milliseconds since 1970.
    pub since: i64,
}

/// GitHub's word that a job which ran here has ended.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FinishedRun {
    /// Relay's name for the run.
    pub route_id: String,
    /// GitHub's number of the job.
    pub job_id: Option<i64>,
    /// `success`, `failure`, `cancelled` and so on.
    pub conclusion: String,
    /// The same in words.
    pub message: String,
}

/// One thing the server says.
#[derive(Debug)]
pub(super) enum Item {
    Run(Run),
    Paused {
        paused: bool,
        by: Option<String>,
        message: String,
    },
    Waiting(Waiting),
    Finished(FinishedRun),
    Token(Secret<String>),
    UpgradeRequired {
        minimum: String,
        message: String,
    },
    /// A job that no runner here can take.
    Refused {
        route_id: String,
        why: String,
    },
    /// Of a kind that kinhin does not know.
    Unknown(String),
}

/// Every field an item can have.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Fields {
    #[serde(rename = "type")]
    kind: String,
    #[serde(default, deserialize_with = "lenient")]
    route_id: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    pool_id: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    jit_config: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    runner: Option<PushedRunner>,
    #[serde(default, deserialize_with = "lenient")]
    job: Option<RunJob>,
    #[serde(default, deserialize_with = "lenient")]
    paused: Option<bool>,
    #[serde(default, deserialize_with = "lenient")]
    by: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    message: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    jobs: Option<u64>,
    #[serde(default, deserialize_with = "lenient")]
    queue: Option<Vec<Value>>,
    #[serde(default, deserialize_with = "lenient")]
    spilled: Option<Vec<i64>>,
    #[serde(default, deserialize_with = "lenient")]
    job_id: Option<i64>,
    #[serde(default, deserialize_with = "lenient")]
    conclusion: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    token: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    minimum: Option<String>,
}

/// The runner of the job `route`, or why it cannot be started.
fn startable(runner: Option<PushedRunner>, route: &str) -> Result<PushedRunner, &'static str> {
    let runner = runner.ok_or("kinhin does not know its kind of runner")?;
    runner.check(route)?;
    if !is_forge_server(&runner.server) {
        return Err("its server is not at an https address");
    }
    Ok(runner)
}

impl Item {
    /// `None` when it lacks what it needs.
    fn read(item: &Value) -> Option<Self> {
        let fields: Fields = read(item)?;
        let filled = |text: Option<String>| text.filter(|text| !text.is_empty());
        let message = fields.message.unwrap_or_default();
        Some(match fields.kind.as_str() {
            "run" => Self::Run(Run {
                route_id: filled(fields.route_id)?,
                pool_id: filled(fields.pool_id)?,
                jit_config: Secret::new(filled(fields.jit_config)?),
                token: None,
                job: fields.job,
            }),
            "run_forge" => {
                let route_id = filled(fields.route_id)?;
                match startable(fields.runner, &route_id) {
                    Ok(runner) => Self::Run(Run {
                        route_id,
                        pool_id: filled(fields.pool_id)?,
                        jit_config: Secret::new(runner.to_config()),
                        token: Some(Secret::new(runner.token)),
                        job: fields.job,
                    }),
                    Err(why) => Self::Refused {
                        route_id,
                        why: format!("This job's runner cannot start here: {why}."),
                    },
                }
            }
            "paused" => Self::Paused {
                paused: fields.paused?,
                by: fields.by,
                message,
            },
            "waiting" => Self::Waiting(Waiting {
                jobs: fields.jobs?,
                queue: fields.queue.iter().flatten().filter_map(read).collect(),
                spilled: fields.spilled.unwrap_or_default(),
                message,
            }),
            "job_finished" => Self::Finished(FinishedRun {
                route_id: filled(fields.route_id)?,
                job_id: fields.job_id,
                conclusion: fields.conclusion.unwrap_or_else(|| "unknown".to_owned()),
                message,
            }),
            "token" => Self::Token(Secret::new(filled(fields.token)?)),
            "upgrade_required" => Self::UpgradeRequired {
                minimum: filled(fields.minimum)?,
                message,
            },
            _ => Self::Unknown(fields.kind),
        })
    }
}

/// Why the server refused a request.
#[derive(Debug, PartialEq, Eq)]
pub(super) struct Refusal {
    pub(super) code: String,
    pub(super) message: String,
}

/// What the server sends.
#[derive(Debug)]
pub(super) enum Incoming {
    /// A part of the stream of `request`. `unread` of its items could not be read.
    Chunk {
        request: String,
        items: Vec<Item>,
        unread: usize,
    },
    /// The end of `request`, and why it was refused, if it was.
    Exit {
        request: String,
        refusal: Option<Refusal>,
    },
    Pong,
    /// Of a kind that kinhin does not know.
    Unknown(String),
}

impl Incoming {
    /// `None` when it is no message of the protocol.
    pub(super) fn read(text: &str) -> Option<Self> {
        let frame: Value = serde_json::from_str(text).ok()?;
        Some(match frame.get("_tag")?.as_str()? {
            "Chunk" => {
                let values = frame.get("values")?.as_array()?;
                let items: Vec<_> = values.iter().filter_map(Item::read).collect();
                Self::Chunk {
                    request: request(&frame)?,
                    unread: values.len() - items.len(),
                    items,
                }
            }
            "Exit" => {
                let exit = frame.get("exit")?;
                let is_success = exit.get("_tag").and_then(Value::as_str) == Some("Success");
                Self::Exit {
                    request: request(&frame)?,
                    refusal: (!is_success).then(|| Refusal::read(exit)),
                }
            }
            "Pong" => Self::Pong,
            other => Self::Unknown(other.to_owned()),
        })
    }
}

impl Refusal {
    /// The first error that a failed exit names.
    fn read(exit: &Value) -> Self {
        let causes = exit.get("cause").and_then(Value::as_array);
        let error = causes.into_iter().flatten().find_map(|cause| cause.get("error"));
        let text = |key: &str| error.and_then(|error| error.get(key)?.as_str());
        Self {
            code: text("code").unwrap_or("unknown").to_owned(),
            message: text("message").unwrap_or("the request failed").to_owned(),
        }
    }
}

/// The request that a frame answers. Its number is a text; one that is a number is read, too.
fn request(frame: &Value) -> Option<String> {
    let id = frame.get("requestId")?;
    id.as_str()
        .map(ToOwned::to_owned)
        .or_else(|| id.as_u64().map(|id| id.to_string()))
}

fn read<T: DeserializeOwned>(value: &Value) -> Option<T> {
    T::deserialize(value).ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Each item, if it can be read, and how many cannot.
    fn items(values: &Value) -> (Vec<Option<Item>>, usize) {
        let items: Vec<_> = values.as_array().unwrap().iter().map(Item::read).collect();
        let text = json!({"_tag": "Chunk", "requestId": "0", "values": values}).to_string();
        let unread = items.iter().filter(|item| item.is_none()).count();
        let frame = format!("{:?}", Incoming::read(&text));
        assert!(frame.contains(&format!("unread: {unread} }}")), "{frame}");
        (items, unread)
    }

    // RelayContractTests.testKinhinKnowsEveryStreamItemType
    #[test]
    fn every_kind_of_item_in_the_contract_is_known() {
        let contract = include_str!("../../../../Tests/RelayContract/machine-contract.json");
        let contract: Value = serde_json::from_str(contract).unwrap();
        let schemas = &contract["components"]["schemas"];
        let kinds = schemas["SocketItem"]["anyOf"].as_array().unwrap();
        assert_eq!(kinds.len(), 6);
        for kind in kinds {
            let name = kind["$ref"].as_str().unwrap().rsplit('/').next().unwrap();
            let kind = &schemas[name]["properties"]["type"]["enum"][0];
            let (_, unread) = items(&json!([{"type": kind}]));
            assert_eq!(
                unread, 1,
                "{kind} lacks its fields, so only a kind that is unknown can be read"
            );
        }
        assert_eq!(
            schemas["ConnectPayload"]["properties"]["protocol"]["enum"],
            json!([PROTOCOL])
        );
    }

    // RelayWireTests.testChunkItemsDecodeAndUnknownOnesAreSkipped
    #[test]
    fn an_item_is_read_as_far_as_it_makes_sense() {
        let (items, unread) = items(&json!([
            {"type": "run", "routeId": "r1", "poolId": "tart", "jitConfig": "abc", "future": 1,
             "job": {"name": "build", "workflow": null, "repo": "o/r", "savesCache": true}},
            {"type": "run", "routeId": "r2", "poolId": "tart", "jitConfig": "abc", "job": "build"},
            {"type": "waiting", "jobs": 2, "queue": [{"repo": "o/r", "since": 5}, {"repo": 1}], "spilled": [1]},
            {"type": "job_finished", "routeId": "r1"},
            {"type": "paused", "paused": true, "by": "Sam"},
            {"type": "pool_changed"},
            {"type": "run", "routeId": "r3", "poolId": "tart", "jitConfig": ""},
            {"type": "run", "routeId": "r4"},
            {"kind": "run"}
        ]));
        assert_eq!((items.len(), unread), (9, 3));
        let shown: Vec<_> = items.iter().flatten().map(|item| format!("{item:?}")).collect();
        for (item, parts) in shown.iter().zip([
            &[
                "name: \"build\"",
                "workflow: None",
                "repo: Some(\"o/r\")",
                "saves_cache: Some(true)",
            ][..],
            &["route_id: \"r2\"", "job: None"],
            &["jobs: 2, queue: [WaitingJob { repo: \"o/r\", since: 5 }], spilled: [1]"],
            &["conclusion: \"unknown\"", "job_id: None"],
            &["paused: true, by: Some(\"Sam\")"],
            &["Unknown(\"pool_changed\")"],
        ]) {
            for part in parts {
                assert!(item.contains(part), "{item} has no {part}");
            }
            assert!(!item.contains("abc"), "{item} shows the JIT config");
        }
    }

    #[test]
    fn a_job_of_another_server_needs_a_route_and_a_pool() {
        let runner = json!({"forge": "gitlab", "server": "https://git.example.com", "id": "7", "token": "s3cret",
            "name": "relay", "label": "rr-r1"});
        let (items, unread) = items(&json!([
            {"type": "run_forge", "routeId": "r1", "poolId": "tart", "runner": runner},
            {"type": "run_forge", "routeId": "r1", "runner": runner},
            {"type": "run_forge", "poolId": "tart", "runner": runner},
        ]));
        assert_eq!((items.len(), unread), (3, 2));
        assert!(!format!("{items:?}").contains("s3cret"));
    }

    // RelayWireTests.testExitsPongsAndOtherFrames
    #[test]
    fn a_refused_request_says_why() {
        let error = json!({"code": "invalid_message", "message": "bad"});
        for (exit, expected) in [
            (json!({"_tag": "Success"}), "None"),
            (
                json!({"_tag": "Failure", "cause": [{"_tag": "Die"}, {"_tag": "Fail", "error": error}]}),
                "Some(Refusal { code: \"invalid_message\", message: \"bad\" })",
            ),
            (
                json!({"_tag": "Failure", "cause": [{"error": {}}]}),
                "Some(Refusal { code: \"unknown\", message: \"the request failed\" })",
            ),
            (
                json!({}),
                "Some(Refusal { code: \"unknown\", message: \"the request failed\" })",
            ),
        ] {
            let frame = Incoming::read(&json!({"_tag": "Exit", "requestId": 2, "exit": exit}).to_string());
            let expected = format!("Some(Exit {{ request: \"2\", refusal: {expected} }})");
            assert_eq!(format!("{frame:?}"), expected);
        }
    }

    #[test]
    fn what_is_not_of_the_protocol_is_no_frame() {
        for text in [
            "not json",
            "[]",
            r#"{"_tag":1}"#,
            r#"{"_tag":"Chunk"}"#,
            r#"{"_tag":"Chunk","values":1}"#,
            r#"{"_tag":"Chunk","values":[]}"#,
            r#"{"_tag":"Chunk","values":[],"requestId":[]}"#,
            r#"{"_tag":"Exit"}"#,
            r#"{"_tag":"Exit","exit":{}}"#,
        ] {
            assert!(Incoming::read(text).is_none(), "{text}");
        }
        for (tag, expected) in [("Pong", "Some(Pong)"), ("Defect", "Some(Unknown(\"Defect\"))")] {
            assert_eq!(
                format!("{:?}", Incoming::read(&json!({"_tag": tag}).to_string())),
                expected
            );
        }
    }
}
