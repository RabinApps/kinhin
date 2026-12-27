//! What the server knows about this machine: where its jobs come from, who may send some, and which ran.
//! `RelayClient+Machine.swift`.

use reqwest::{Method, StatusCode, Url};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use super::client::{Client, Reply};
use super::error::RelayError;
use super::server::RelayCredentials;
use crate::ForgeHttp;

/// Where the server has the machine that a token is for.
const ME: &str = "/api/machines/me";

/// One machine of a Relay server.
pub struct RelayMachine {
    client: Client,
    credentials: RelayCredentials,
}

/// Who may send jobs to a machine.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Sharing {
    /// Its owner.
    OnlyMe,
    /// Everyone in its workspaces.
    Anyone,
}

impl Sharing {
    /// Reads what a person writes.
    #[must_use]
    pub fn from_choice(choice: &str) -> Option<Self> {
        match choice.to_lowercase().as_str() {
            "only-me" | "only_me" | "me" => Some(Self::OnlyMe),
            "anyone" => Some(Self::Anyone),
            _ => None,
        }
    }

    /// How a person writes it.
    #[must_use]
    pub const fn choice(self) -> &'static str {
        match self {
            Self::OnlyMe => "only-me",
            Self::Anyone => "anyone",
        }
    }
}

/// A workspace of the machine's owner.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Workspace {
    /// Its id.
    pub id: String,
    /// Its name.
    pub name: String,
    /// Its name in addresses.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub slug: Option<String>,
}

/// The machine, as the list of its workspaces has it.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct WorkspacesMachine {
    /// Its id.
    pub id: String,
    /// Its name.
    pub name: String,
    /// Who may send jobs, as the server spells it.
    pub sharing: String,
}

/// Where the jobs of a machine come from.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct MachineWorkspaces {
    /// The machine.
    pub machine: WorkspacesMachine,
    /// The workspaces it takes jobs from.
    pub workspaces: Vec<Workspace>,
    /// Those of its owner that it does not.
    pub others: Vec<Workspace>,
}

/// Which jobs to list.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct JobsQuery {
    /// How many at most.
    pub limit: Option<i64>,
    /// Those that finished before this time, in milliseconds since 1970: the next page.
    pub before: Option<i64>,
    /// Those that finished after this time.
    pub since: Option<i64>,
    /// Those of this repository.
    pub repo: Option<String>,
    /// Those of this workflow.
    pub workflow: Option<String>,
    /// Those that ended like this: `success`, `failure` and so on.
    pub result: Option<String>,
}

/// The settings of a machine.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MachineSettings {
    /// Who may send jobs.
    pub sharing: Sharing,
    /// The ids of the workspaces it takes jobs from.
    pub workspaces: Vec<String>,
    /// The size of the tool cache of one repository.
    pub cache_gb: i64,
    /// The size of all of them.
    pub cache_total_gb: i64,
    /// After how many days without use one goes.
    pub cache_days: i64,
    /// The size of the Docker cache of one repository.
    pub docker_cache_gb: i64,
    /// Whether jobs in VMs may reach the local network.
    pub local_network: bool,
}

/// Another value for one of the [`MachineSettings`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SettingsChange(Value);

impl SettingsChange {
    /// What a person can change.
    pub const KEYS: [&str; 7] = [
        "sharing",
        "workspaces",
        "cache-gb",
        "cache-total-gb",
        "cache-days",
        "docker-cache-gb",
        "local-network",
    ];

    /// Reads what a person writes. `None` when `key` is not one of [`KEYS`](Self::KEYS) or cannot be `value`.
    #[must_use]
    pub fn new(key: &str, value: &str) -> Option<Self> {
        let number = |least: i64, most: i64| {
            let number = value.parse().ok()?;
            (least..=most).contains(&number).then_some(number)
        };
        let change = match key {
            "sharing" => json!({"sharing": Sharing::from_choice(value)?}),
            "workspaces" => {
                let ids = value.split(',').map(str::trim).filter(|id| !id.is_empty());
                json!({"workspaces": ids.collect::<Vec<_>>()})
            }
            "cache-gb" => json!({"cacheGb": number(0, 10_000)?}),
            "cache-total-gb" => json!({"cacheTotalGb": number(0, 10_000)?}),
            "cache-days" => json!({"cacheDays": number(1, 365)?}),
            "docker-cache-gb" => json!({"dockerCacheGb": number(0, 10_000)?}),
            "local-network" => match value {
                "true" | "on" | "yes" => json!({"localNetwork": true}),
                "false" | "off" | "no" => json!({"localNetwork": false}),
                _ => return None,
            },
            _ => return None,
        };
        Some(Self(change))
    }
}

impl RelayMachine {
    /// The machine that `credentials` are for.
    #[must_use]
    pub fn new(http: ForgeHttp, credentials: RelayCredentials) -> Self {
        http.services().redactor.register_secret(credentials.token.expose());
        let server = credentials.server.clone();
        Self {
            client: Client { http, server },
            credentials,
        }
    }

    /// Asks whether the server knows the machine.
    ///
    /// # Errors
    /// [`RelayError::Revoked`] when it does not, and when it gives no usable answer. So for the others.
    pub async fn check(&self) -> Result<(), RelayError> {
        self.call(Method::GET, self.at(""), None, "reading the machine")
            .await
            .map(drop)
    }

    /// Where its jobs come from.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn workspaces(&self) -> Result<MachineWorkspaces, RelayError> {
        let what = "choosing workspaces";
        let reply = self.call(Method::GET, self.at("/workspaces"), None, what).await?;
        read(reply.body, "workspaces")
    }

    /// Takes jobs from the workspace `id` from now on, or no more.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn set_workspace(&self, id: &str, is_used: bool) -> Result<MachineWorkspaces, RelayError> {
        let mut url = self.at("/workspaces");
        // It is http or https, which always have segments.
        let added = url.path_segments_mut().map(|mut segments| {
            segments.push(id);
        });
        added.ok();
        let method = if is_used { Method::PUT } else { Method::DELETE };
        let reply = self.call(method, url, None, "choosing workspaces").await?;
        read(reply.body, "workspaces")
    }

    /// Changes who may send jobs. Returns what the server has then.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn set_sharing(&self, sharing: Sharing) -> Result<Sharing, RelayError> {
        let body = json!({"sharing": sharing});
        let mut reply = self
            .call(Method::PUT, self.at("/sharing"), Some(&body), "sharing")
            .await?;
        read(take(&mut take(&mut reply.body, "machine"), "sharing"), "sharing")
    }

    /// Has Relay send no more jobs, or send them again. One that runs goes on.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn set_paused(&self, is_paused: bool) -> Result<(), RelayError> {
        let (path, what) = if is_paused {
            ("/pause", "pausing")
        } else {
            ("/resume", "resuming")
        };
        self.call(Method::POST, self.at(path), Some(&json!({})), what)
            .await
            .map(drop)
    }

    /// The jobs of the last week, as the server lists them: `{active, jobs, next}`.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn jobs(&self, query: &JobsQuery) -> Result<Value, RelayError> {
        let number = |value: Option<i64>| value.map(|value| value.to_string());
        let pairs = [
            ("limit", number(query.limit)),
            ("before", number(query.before)),
            ("since", number(query.since)),
            ("repo", query.repo.clone()),
            ("workflow", query.workflow.clone()),
            ("result", query.result.clone()),
        ];
        let mut url = self.at("/jobs");
        for (name, value) in pairs {
            if let Some(value) = value {
                url.query_pairs_mut().append_pair(name, &value);
            }
        }
        let reply = self.call(Method::GET, url, None, "listing jobs").await?;
        Ok(reply.body)
    }

    /// One job: `{job, steps, failure}`. `None` when it did not run here, or longer than a week ago.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn job(&self, id: i64) -> Result<Option<Value>, RelayError> {
        let url = self.at(&format!("/jobs/{id}"));
        let Some(mut body) = self.find(url, "reading a job").await? else {
            return Ok(None);
        };
        let [job, steps, mut failure] = ["job", "steps", "failure"].map(|key| take(&mut body, key));
        let has_failed = job.get("conclusion").is_some_and(|conclusion| conclusion == "failure");
        if has_failed && failure.is_null() {
            let url = self.at(&format!("/jobs/{id}/failure"));
            failure = self.find(url, "reading a job's failure").await?.unwrap_or_default();
        }
        Ok(Some(json!({"job": job, "steps": steps, "failure": failure})))
    }

    /// Its settings.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn settings(&self) -> Result<MachineSettings, RelayError> {
        self.exchange_settings(Method::GET, None).await
    }

    /// Changes one of its settings. Returns all that the server has then.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn change_settings(&self, change: &SettingsChange) -> Result<MachineSettings, RelayError> {
        self.exchange_settings(Method::PUT, Some(&change.0)).await
    }

    async fn exchange_settings(&self, method: Method, body: Option<&Value>) -> Result<MachineSettings, RelayError> {
        let url = self.at("/settings");
        let mut reply = self.call(method, url, body, "machine settings").await?;
        read(take(&mut reply.body, "values"), "settings")
    }

    /// Tells the people behind Relay something.
    ///
    /// # Errors
    /// Those of [`check`](Self::check).
    pub async fn send_feedback(&self, message: &str, category: &str) -> Result<(), RelayError> {
        let body = json!({"message": message, "category": category, "contact": true});
        self.call(Method::POST, self.at("/feedback"), Some(&body), "sending feedback")
            .await
            .map(drop)
    }

    fn at(&self, path: &str) -> Url {
        self.credentials.server.at(&format!("{ME}{path}"))
    }

    /// Reads what may not be there.
    async fn find(&self, url: Url, what: &'static str) -> Result<Option<Value>, RelayError> {
        let reply = self.exchange(Method::GET, url, None).await?;
        if reply.status == StatusCode::NOT_FOUND {
            return Ok(None);
        }
        Ok(Some(self.checked(reply, what)?.body))
    }

    async fn call(
        &self,
        method: Method,
        url: Url,
        body: Option<&Value>,
        what: &'static str,
    ) -> Result<Reply, RelayError> {
        let reply = self.exchange(method, url, body).await?;
        self.checked(reply, what)
    }

    async fn exchange(&self, method: Method, url: Url, body: Option<&Value>) -> Result<Reply, RelayError> {
        self.client
            .exchange(method, url, body, Some(&self.credentials.token))
            .await
    }

    /// An answer that says yes. Its body is an object, an empty one when the server sent something else.
    fn checked(&self, mut reply: Reply, what: &'static str) -> Result<Reply, RelayError> {
        match reply.status {
            status if status.is_success() => {
                if !reply.body.is_object() {
                    reply.body = json!({});
                }
                Ok(reply)
            }
            StatusCode::UNAUTHORIZED => Err(RelayError::Revoked),
            StatusCode::NOT_FOUND | StatusCode::METHOD_NOT_ALLOWED => Err(RelayError::NotOnServer(what)),
            status => Err(RelayError::Refused {
                what,
                status: status.as_u16(),
                reason: self.client.reason(&reply),
            }),
        }
    }
}

/// The member `key` of `body`, or nothing.
fn take(body: &mut Value, key: &str) -> Value {
    body.get_mut(key).map(Value::take).unwrap_or_default()
}

fn read<T: DeserializeOwned>(body: Value, what: &'static str) -> Result<T, RelayError> {
    serde_json::from_value(body).map_err(|_| RelayError::UnexpectedResponse(what))
}
