//! Scale sets against a fake Actions service. Its answers have the shape that GitHub's own client reads and that its tests
//! send (`github.com/actions/scaleset`).

mod demand;
mod requests;
mod sessions;

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use base64::Engine as _;
use base64::prelude::BASE64_URL_SAFE_NO_PAD;
use kinhin_core::os::SystemOs;
use kinhin_domain::{Forge as _, ForgeJob, ListenerForge as _, RuntimeId};
use kinhin_forges::github::{GitHubForge, ScaleSetForge, ScaleSetSettings, ScaleSetTarget};
use serde_json::{Value, json};
use tempfile::TempDir;
use tokio::sync::watch;
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

use crate::support::{Rig, line, owned};
use crate::{TOKEN, settings};

/// Longer than any test runs: the fake holds a request open that has no answer yet.
const LONG: Duration = Duration::from_mins(1);
/// The status of an answer that does not come.
const HELD: u16 = 0;
/// The status of an answer that asks to come back in ten minutes.
const LIMITED: u16 = 1;
const SETS: &str = "/_services/x/_apis/runtime/runnerscalesets";

/// What the fake knows.
#[derive(Default)]
struct Script {
    /// Answers for the next requests that begin so, before the usual ones.
    once: Vec<(String, u16, String)>,
    messages: VecDeque<(i64, String)>,
    /// `METHOD path?query`, the token's kind, the capacity and the body.
    log: Vec<String>,
    sessions: u32,
    tokens: u32,
    assigned: i64,
}

struct Fake {
    rig: Rig,
    uri: String,
    script: Arc<Mutex<Script>>,
    changes: watch::Sender<u64>,
    forge: ScaleSetForge,
    folder: TempDir,
    _server: MockServer,
}

fn target(name: &str, runtime: RuntimeId, labels: &[&str]) -> ScaleSetTarget {
    ScaleSetTarget {
        name: name.to_owned(),
        runtime,
        image: None,
        labels: owned(labels),
    }
}

/// A JSON web token that ends in `seconds`.
fn admin_token(number: u32, seconds: u64) -> String {
    let claims = format!(r#"{{"exp":{}}}"#, 1_798_115_445 + seconds);
    format!("admin{number}.{}.c2ln", BASE64_URL_SAFE_NO_PAD.encode(claims))
}

impl Script {
    fn answer(&mut self, uri: &str, request: &Request) -> ResponseTemplate {
        let header = |name: &str| {
            request
                .headers
                .get(name)
                .map(|value| value.to_str().unwrap().to_owned())
        };
        let line = line(request);
        let token = header("authorization").unwrap();
        let token = token.split('.').next().unwrap();
        let capacity = header("x-scalesetmaxcapacity")
            .map(|slots| format!(" slots={slots}"))
            .unwrap_or_default();
        let body = String::from_utf8_lossy(&request.body);
        self.log
            .push(format!("{line} [{token}]{capacity} {body}").trim_end().to_owned());
        let (path, _) = line.split_once('?').unwrap_or((&line, ""));
        if let Some(index) = self.once.iter().position(|(start, ..)| line.starts_with(start)) {
            let (_, status, body) = self.once.remove(index);
            if status == HELD {
                return ResponseTemplate::new(200).set_delay(LONG);
            }
            if status == LIMITED {
                return ResponseTemplate::new(403).insert_header("retry-after", "600");
            }
            return ResponseTemplate::new(status).set_body_raw(body, "application/json");
        }
        let asked = request.url.query_pairs().find(|(name, _)| name == "name");
        let name = asked.map_or_else(|| "kinhin".to_owned(), |(_, name)| name.into_owned());
        let statistics = json!({ "totalAvailableJobs": 0, "totalAcquiredJobs": 0, "totalAssignedJobs": self.assigned,
            "totalRunningJobs": 0, "totalRegisteredRunners": 0, "totalBusyRunners": 0, "totalIdleRunners": 0 });
        let set = json!({ "id": 5, "name": name, "runnerGroupId": 1, "runnerGroupName": "Default",
            "labels": [{ "type": "System", "name": name }], "statistics": statistics });
        let (method, path) = path.split_once(' ').unwrap();
        let answer = |status, body: Value| ResponseTemplate::new(status).set_body_json(body);
        match (method, path.strip_prefix(SETS).unwrap_or(path)) {
            ("POST", "/api/v3/repos/acme/web/actions/runners/registration-token") => answer(
                201,
                json!({ "token": "REGISTRATION", "expires_at": "2026-12-24T13:30:45Z" }),
            ),
            ("POST", "/api/v3/actions/runner-registration") => {
                self.tokens += 1;
                let url = format!("{uri}/_services/x/");
                answer(
                    200,
                    json!({ "url": url, "token": admin_token(self.tokens, 3_600 * u64::from(self.tokens)) }),
                )
            }
            ("GET", "/_services/x/_apis/runtime/runnergroups/") => answer(
                200,
                json!({ "count": 1, "value": [{ "id": 1, "name": "Default", "isDefault": true }] }),
            ),
            ("GET", "") => answer(200, json!({ "count": 1, "value": [set] })),
            ("GET", "/5") => answer(200, set),
            ("POST", "/5/sessions") => {
                self.sessions += 1;
                let id = format!("s{}", self.sessions);
                answer(200, session(uri, &id, "queue1", Some(&statistics)))
            }
            ("PATCH", path) => {
                let id = path.strip_prefix("/5/sessions/").unwrap();
                answer(200, session(uri, id, "queue2", Some(&statistics)))
            }
            ("POST", "/5/acquirejobs") => {
                let ids: Vec<i64> = serde_json::from_slice(&request.body).unwrap();
                answer(200, json!({ "count": ids.len(), "value": ids }))
            }
            ("POST", "/5/generatejitconfig") => {
                let name = serde_json::from_slice::<Value>(&request.body).unwrap()["name"].clone();
                let runner = json!({ "id": 9, "name": name, "runnerScaleSetId": 5 });
                answer(200, json!({ "runner": runner, "encodedJITConfig": "Sml0" }))
            }
            ("GET", "/queue") => {
                let last = request.url.query_pairs().find(|(name, _)| name == "lastMessageId");
                let last = last.map_or(-1, |(_, id)| id.parse().unwrap());
                let next = self.messages.iter().find(|(id, _)| *id > last);
                next.map_or_else(
                    || ResponseTemplate::new(202).set_delay(LONG),
                    |(_, body)| ResponseTemplate::new(200).set_body_raw(body.clone(), "application/json"),
                )
            }
            ("DELETE", path) => {
                let id = path.strip_prefix("/queue/").and_then(|id| id.parse::<i64>().ok());
                self.messages.retain(|(own, _)| Some(*own) != id);
                ResponseTemplate::new(204)
            }
            _ => ResponseTemplate::new(404),
        }
    }
}

fn session(uri: &str, id: &str, token: &str, statistics: Option<&Value>) -> Value {
    json!({ "sessionId": id, "ownerName": "acme", "messageQueueUrl": format!("{uri}/queue?api=1"),
        "messageQueueAccessToken": token, "statistics": statistics })
}

/// A job event. `rest` is added to it.
fn event(kind: &str, request: i64, rest: &Value) -> Value {
    let mut event = json!({ "messageType": kind, "runnerRequestId": request, "repositoryName": "web",
        "ownerName": "acme", "jobDisplayName": format!("job-{request}"), "queueTime": "2026-12-24T12:00:00Z",
        "requestLabels": ["kinhin"] });
    event
        .as_object_mut()
        .unwrap()
        .extend(rest.as_object().cloned().unwrap_or_default());
    event
}

impl Fake {
    async fn new() -> Self {
        Self::with(&[target("kinhin", RuntimeId::Docker, &["linux"])], LONG).await
    }

    async fn with(targets: &[ScaleSetTarget], grace: Duration) -> Self {
        let server = MockServer::start().await;
        let (uri, script) = (server.uri(), Arc::new(Mutex::new(Script::default())));
        let changes = watch::Sender::new(0);
        let (address, answers, seen) = (uri.clone(), Arc::clone(&script), changes.clone());
        let respond = move |request: &Request| {
            let answer = answers.lock().unwrap().answer(&address, request);
            seen.send_modify(|count| *count += 1);
            answer
        };
        Mock::given(any()).respond_with(respond).mount(&server).await;
        let (rig, folder) = (Rig::new(), TempDir::new().unwrap());
        let account = GitHubForge::new(rig.client("acme/web", &uri), settings());
        let targets = targets.to_vec();
        let forge = ScaleSetForge::new(
            account,
            ScaleSetSettings {
                grace,
                ..ScaleSetSettings::new(targets, Arc::new(SystemOs), folder.path().join("state"))
            },
        );
        let woken = changes.clone();
        forge.notify(Arc::new(move || woken.send_modify(|count| *count += 1)));
        Self {
            rig,
            uri,
            script,
            changes,
            forge,
            folder,
            _server: server,
        }
    }

    /// Another forge on the same server and files, as after a restart.
    fn again(&self) -> ScaleSetForge {
        let account = GitHubForge::new(self.rig.client("acme/web", &self.uri), settings());
        let targets = vec![target("kinhin", RuntimeId::Docker, &["linux"])];
        let settings = ScaleSetSettings::new(targets, Arc::new(SystemOs), self.folder.path().join("state"));
        ScaleSetForge::new(account, settings)
    }

    fn script(&self) -> std::sync::MutexGuard<'_, Script> {
        self.script.lock().unwrap()
    }

    /// Answers the next request that begins with `start` so.
    fn once(&self, start: &str, status: u16, body: &str) {
        self.script().once.push((start.to_owned(), status, body.to_owned()));
    }

    fn message(&self, id: i64, assigned: i64, events: &[Value]) {
        let body = json!({ "messageId": id, "messageType": "RunnerScaleSetJobMessages",
            "body": serde_json::to_string(events).unwrap(), "statistics": { "totalAssignedJobs": assigned } });
        self.script().messages.push_back((id, body.to_string()));
    }

    fn offer(&self, slots: usize) {
        self.forge
            .offer(&BTreeMap::from([(RuntimeId::Docker, slots)]), &BTreeSet::new());
    }

    /// Waits until `is_so`, looking again after each request and each change.
    async fn until(&self, is_so: impl Fn(&Self) -> bool) {
        let mut changes = self.changes.subscribe();
        let wait = async {
            while !is_so(self) {
                changes.changed().await.unwrap();
            }
        };
        let waited = tokio::time::timeout(LONG, wait).await;
        assert!(waited.is_ok(), "{:#?} {:#?}", self.script().log, self.rig.log());
    }

    /// The requests that contain `part`.
    fn seen(&self, part: &str) -> Vec<String> {
        let script = self.script();
        script.log.iter().filter(|line| line.contains(part)).cloned().collect()
    }

    async fn until_seen(&self, part: &str) {
        self.until(|fake| !fake.seen(part).is_empty()).await;
    }

    async fn jobs(&self) -> Vec<ForgeJob> {
        self.forge.queued_jobs().await.unwrap()
    }

    /// Whether some line of the log has `part`.
    fn logged(&self, part: &str) -> bool {
        self.rig.log().iter().any(|line| line.contains(part))
    }

    async fn names(&self) -> Vec<String> {
        self.jobs().await.into_iter().map(|job| job.name).collect()
    }

    async fn problem(&self) -> String {
        self.forge.queued_jobs().await.unwrap_err().to_string()
    }

    fn session_file(&self) -> PathBuf {
        self.folder.path().join("state/scaleset-session-work-kinhin.json")
    }

    /// No credential is in what a person can see.
    fn assert_no_token_in(texts: &[String]) {
        for text in texts {
            for token in [TOKEN, "REGISTRATION", "admin1", "admin2", "queue1", "queue2", "Sml0"] {
                assert!(!text.contains(token), "{text}");
            }
        }
    }
}
