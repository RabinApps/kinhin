//! The recipe service in memory: it keeps versions, never uses a number again, and refuses a save whose `parent` is not the
//! latest. `FakeRecipeService`. The tests of other crates include this file.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, Mutex};

use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, Respond, ResponseTemplate};

pub const WORKSPACE: &str = "0b6f1f0e-8a55-4c6e-9d0a-0d8f5b1f2a11";
/// Every other token is refused.
pub const TOKEN: &str = "test-token-123456";
const TIME: &str = "2026-12-27T21:00:00.000Z";

#[derive(Clone)]
struct Version {
    number: u64,
    document: String,
    /// The list of the parts of its finished image.
    content: Option<String>,
    /// How many bytes those parts take in the storage.
    size: usize,
}

#[derive(Clone, Default)]
struct Stored {
    name: String,
    versions: Vec<Version>,
    last: u64,
}

#[derive(Default)]
struct State {
    recipes: BTreeMap<String, Stored>,
    /// The methods and paths that were asked for, after the start that all have.
    asked: Vec<String>,
    workspaces: Vec<Value>,
    chunks: BTreeMap<String, Vec<u8>>,
    /// The bytes that a workspace may store.
    limit: usize,
    /// How often all chunks are lost when an image is put.
    loses_chunks: usize,
    /// The answers to give first to those who ask for chunks.
    chunk_failures: Vec<(u16, &'static str)>,
    /// How many requests are still answered as they should be, and the answer to the one after them.
    twist: Option<(usize, u16, Value)>,
}

#[derive(Clone)]
struct Answers(Arc<Mutex<State>>);

/// The service at an address of this machine.
pub struct Service {
    server: MockServer,
    state: Answers,
}

#[allow(dead_code, reason = "each crate that includes this uses some of it")]
impl Service {
    pub async fn start() -> Self {
        let state = State {
            workspaces: vec![json!({ "id": WORKSPACE, "role": "owner", "name": "Acme" })],
            limit: 20 << 30,
            ..State::default()
        };
        let state = Answers(Arc::new(Mutex::new(state)));
        let server = MockServer::start().await;
        Mock::given(any()).respond_with(state.clone()).mount(&server).await;
        Self { server, state }
    }

    pub fn address(&self) -> String {
        self.server.uri()
    }

    pub fn set_workspaces(&self, workspaces: Vec<Value>) {
        self.state.0.lock().unwrap().workspaces = workspaces;
    }

    /// What was asked since the last call.
    pub fn take_asked(&self) -> Vec<String> {
        std::mem::take(&mut self.state.0.lock().unwrap().asked)
    }

    /// Changes what is stored, as a server that breaks or lies could.
    pub fn chunks<T>(&self, change: impl FnOnce(&mut BTreeMap<String, Vec<u8>>) -> T) -> T {
        change(&mut self.state.0.lock().unwrap().chunks)
    }

    /// A workspace may store so many bytes.
    pub fn limit(&self, bytes: usize) {
        self.state.0.lock().unwrap().limit = bytes;
    }

    /// The next `times` that an image is put, every chunk is gone by then.
    pub fn lose_chunks(&self, times: usize) {
        self.state.0.lock().unwrap().loses_chunks = times;
    }

    /// The next requests for chunks fail like this, the last one first.
    pub fn fail_chunks(&self, failures: Vec<(u16, &'static str)>) {
        self.state.0.lock().unwrap().chunk_failures = failures;
    }

    /// After `good` more requests, one gets this answer.
    pub fn twist(&self, good: usize, status: u16, answer: &Value) {
        self.state.0.lock().unwrap().twist = Some((good, status, answer.clone()));
    }

    /// Whether that answer was not given. It isn't any more.
    pub fn untwist(&self) -> bool {
        self.state.0.lock().unwrap().twist.take().is_some()
    }

    /// The list of the parts of the finished image of the newest version.
    pub fn content(&self, name: &str) -> Option<String> {
        let state = self.state.0.lock().unwrap();
        state.recipes[&name.to_lowercase()]
            .versions
            .last()
            .unwrap()
            .content
            .clone()
    }

    /// Puts such a list without the checks of the real service.
    pub fn set_content(&self, name: &str, content: &str) {
        let mut state = self.state.0.lock().unwrap();
        let stored = state.recipes.get_mut(&name.to_lowercase()).unwrap();
        stored.versions.last_mut().unwrap().content = Some(content.to_owned());
    }

    /// Saves as somebody else would, whatever the latest version is.
    pub fn put(&self, name: &str, document: &str) {
        self.state.0.lock().unwrap().append(name, document);
    }

    /// The newest document of a recipe.
    pub fn document(&self, name: &str) -> String {
        let state = self.state.0.lock().unwrap();
        state.recipes[&name.to_lowercase()]
            .versions
            .last()
            .unwrap()
            .document
            .clone()
    }
}

impl Respond for Answers {
    fn respond(&self, request: &Request) -> ResponseTemplate {
        let path = request.url.path();
        let Some(path) = path.strip_prefix("/api/images/v1/") else {
            return failure(404, "NOT_FOUND", None);
        };
        let mut state = self.0.lock().unwrap();
        state.asked.push(format!("{} {path}", request.method));
        let token = request
            .headers
            .get("Authorization")
            .map(|value| value.to_str().unwrap());
        if token != Some(&format!("Bearer {TOKEN}")) {
            return failure(401, "UNAUTHENTICATED", None);
        }
        if let Some((good, status, answer)) = state.twist.take() {
            if good == 0 {
                return ResponseTemplate::new(status).set_body_json(answer);
            }
            state.twist = Some((good - 1, status, answer));
        }
        let path: Vec<_> = path.split('/').collect();
        match path.as_slice() {
            ["me"] => ok(&json!({
                "caller": { "kind": "user", "id": "usr_1", "name": "Sam" }, "workspaces": state.workspaces
            })),
            ["workspaces", workspace, "recipes", rest @ ..] if state.has(workspace) => {
                state.recipes(request.method.as_str(), rest, &request.body)
            }
            ["workspaces", workspace, rest @ ..] if state.has(workspace) => {
                state.storage(request.method.as_str(), rest, &request.body)
            }
            _ => failure(404, "NOT_FOUND", None),
        }
    }
}

impl State {
    fn storage(&mut self, method: &str, rest: &[&str], body: &[u8]) -> ResponseTemplate {
        let used: usize = self.chunks.values().map(Vec::len).sum();
        match rest {
            ["usage"] => return ok(&json!({ "usedBytes": used, "limitBytes": self.limit })),
            ["activity"] if self.workspaces[0]["role"] == "member" => return failure(403, "FORBIDDEN", None),
            ["activity"] => {
                let event = |stored: &Stored| json!({ "at": TIME, "action": "saved", "recipe": stored.name, "version": stored.last, "by": "Sam" });
                let events: Vec<_> = self.recipes.values().map(event).collect();
                return ok(&json!({ "events": events }));
            }
            ["chunks", "check"] => {
                let asked: Value = serde_json::from_slice(body).unwrap();
                let asked: Vec<_> = asked["chunks"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .filter_map(Value::as_str)
                    .collect();
                let missing: Vec<_> = asked.iter().filter(|name| !self.chunks.contains_key(**name)).collect();
                return ok(&json!({ "missing": missing }));
            }
            _ => {}
        }
        let ["chunks", name] = rest else {
            return failure(404, "NOT_FOUND", None);
        };
        if let Some((status, code)) = self.chunk_failures.pop() {
            return failure(status, code, None);
        }
        if method == "GET" {
            return self.chunks.get(*name).map_or_else(
                || failure(404, "NOT_FOUND", None),
                |chunk| ResponseTemplate::new(200).set_body_bytes(chunk.clone()),
            );
        }
        assert_eq!(hash(body), *name);
        if used + body.len() > self.limit {
            return failure(409, "STORAGE_FULL", None);
        }
        self.chunks.insert((*name).to_owned(), body.to_owned());
        ResponseTemplate::new(204)
    }

    fn image(&mut self, method: &str, name: &str, number: u64, body: &[u8]) -> ResponseTemplate {
        let stored = self.recipes.get_mut(&name.to_lowercase()).unwrap();
        let version = stored
            .versions
            .iter_mut()
            .find(|version| version.number == number)
            .unwrap();
        if method == "DELETE" {
            version.content = None;
            return ResponseTemplate::new(204);
        }
        if method == "GET" {
            return version.content.as_ref().map_or_else(
                || failure(404, "NOT_FOUND", None),
                |content| {
                    ok(&json!({
                        "version": version.answer(name), "image": finished(content, version.size), "content": content,
                    }))
                },
            );
        }
        if self.loses_chunks > 0 {
            self.loses_chunks -= 1;
            self.chunks.clear();
        }
        let request: Value = serde_json::from_slice(body).unwrap();
        let content = request["content"].as_str().unwrap();
        assert_eq!(request["sha256"], hash(content.as_bytes()));
        let missing: Vec<_> = chunks_of(content)
            .into_iter()
            .filter(|chunk| !self.chunks.contains_key(chunk))
            .collect();
        if !missing.is_empty() {
            return failure(409, "MISSING_CHUNKS", Some(json!({ "missing": missing })));
        }
        let status = if version.content.as_deref() == Some(content) {
            200
        } else {
            201
        };
        version.content = Some(content.to_owned());
        let chunks: BTreeSet<_> = chunks_of(content).into_iter().collect();
        version.size = chunks.iter().map(|chunk| self.chunks[chunk].len()).sum();
        ResponseTemplate::new(status).set_body_json(json!({ "image": finished(content, version.size) }))
    }

    fn has(&self, workspace: &str) -> bool {
        self.workspaces.iter().any(|known| known["id"] == workspace)
    }

    fn append(&mut self, name: &str, document: &str) -> Value {
        let stored = self.recipes.entry(name.to_lowercase()).or_default();
        if stored.versions.is_empty() {
            name.clone_into(&mut stored.name);
        }
        stored.last += 1;
        let version = Version {
            number: stored.last,
            document: document.to_owned(),
            content: None,
            size: 0,
        };
        stored.versions.push(version.clone());
        version.answer(&stored.name)
    }

    fn recipes(&mut self, method: &str, rest: &[&str], body: &[u8]) -> ResponseTemplate {
        let Some(name) = rest.first() else {
            let recipes: Vec<_> = self.recipes.values().filter_map(Stored::summary).collect();
            return ok(&json!({ "recipes": recipes }));
        };
        if method == "POST" {
            return self.save(name, body);
        }
        let Some(stored) = self.recipes.get_mut(&name.to_lowercase()) else {
            return failure(404, "NOT_FOUND", None);
        };
        let Some(latest) = stored.versions.last().cloned() else {
            return failure(404, "NOT_FOUND", None);
        };
        match rest {
            [_] => {
                stored.versions.clear();
                ResponseTemplate::new(204)
            }
            [_, "versions"] => {
                let versions = stored.versions.iter().rev();
                let versions: Vec<_> = versions.map(|version| version.answer(&stored.name)).collect();
                ok(&json!({ "versions": versions }))
            }
            [_, "versions", number, "image"] => {
                let name = stored.name.clone();
                self.image(method, &name, number.parse().unwrap(), body)
            }
            [_, "versions", number] => {
                let number = number.parse().unwrap_or(latest.number);
                let found = stored.versions.iter().find(|version| version.number == number);
                found.map_or_else(
                    || failure(404, "NOT_FOUND", None),
                    |found| ok(&json!({ "version": found.answer(&stored.name), "document": found.document })),
                )
            }
            _ => failure(404, "NOT_FOUND", None),
        }
    }

    fn save(&mut self, name: &str, body: &[u8]) -> ResponseTemplate {
        let request: Value = serde_json::from_slice(body).unwrap();
        let document = request["document"].as_str().unwrap();
        assert_eq!(request["sha256"], hash(document.as_bytes()));
        let stored = self.recipes.get(&name.to_lowercase());
        let latest = stored.and_then(|stored| stored.versions.last());
        if let Some(same) = latest.filter(|latest| latest.document == document) {
            return ok(&json!({ "version": same.answer(name) }));
        }
        let latest = latest.map_or(0, |latest| latest.number);
        if request["parent"] != latest {
            return failure(409, "VERSION_CONFLICT", Some(json!({ "latestVersion": latest })));
        }
        ResponseTemplate::new(201).set_body_json(json!({ "version": self.append(name, document) }))
    }
}

impl Stored {
    fn summary(&self) -> Option<Value> {
        let latest = self.versions.last()?;
        let recipe: Value = serde_json::from_str(&latest.document).unwrap();
        let mut summary = json!({
            "name": self.name, "runtime": recipe["runtime"], "guest": recipe["guest"], "base": recipe["base"],
            "latestVersion": latest.number, "sha256": hash(latest.document.as_bytes()), "updatedAt": TIME, "updatedBy": "Sam",
        });
        if let Some(content) = &latest.content {
            summary["image"] = finished(content, latest.size);
        }
        Some(summary)
    }
}

impl Version {
    fn answer(&self, name: &str) -> Value {
        let mut answer = json!({
            "name": name, "version": self.number, "sha256": hash(self.document.as_bytes()), "createdAt": TIME, "createdBy": "Sam",
        });
        if let Some(content) = &self.content {
            answer["image"] = finished(content, self.size);
        }
        answer
    }
}

fn chunks_of(content: &str) -> Vec<String> {
    let content: Value = serde_json::from_str(content).unwrap();
    let blobs = content["blobs"].as_array().unwrap();
    let chunks = blobs.iter().flat_map(|blob| blob["chunks"].as_array().unwrap());
    chunks.map(|chunk| chunk.as_str().unwrap().to_owned()).collect()
}

/// What the service says about a finished image.
fn finished(content: &str, size: usize) -> Value {
    let platform = &serde_json::from_str::<Value>(content).unwrap()["platform"];
    json!({
        "platform": platform, "size": size, "sha256": hash(content.as_bytes()), "createdAt": TIME, "createdBy": "Sam",
    })
}

pub fn hash(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    digest
        .iter()
        .fold(String::new(), |text, byte| format!("{text}{byte:02x}"))
}

fn ok(body: &Value) -> ResponseTemplate {
    ResponseTemplate::new(200).set_body_json(body)
}

fn failure(status: u16, code: &str, details: Option<Value>) -> ResponseTemplate {
    let mut error = json!({ "code": code, "message": "The service said no." });
    if let Some(details) = details {
        error["details"] = details;
    }
    ResponseTemplate::new(status).set_body_json(json!({ "error": error }))
}
