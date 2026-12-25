//! The requests about scale sets. Ported from `GitHubScaleSetClient.swift`.
//!
//! Three credentials are in play. The account's token gives a registration token, that gives an admin token for the Actions
//! service, and a session with a scale set comes with a token for its message queue. The last two end within hours.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{ForgeId, Secret, Timestamp, counted};
use reqwest::header::{HeaderName, HeaderValue};
use reqwest::{Method, StatusCode, Url};
use serde::de::DeserializeOwned;
use serde_json::json;

use super::super::GitHubForge;
use super::endpoint::{self, SessionId};
use super::error::ScaleSetError;
use super::models::{
    Acquired, JitConfig, List, Message, MessageAnswer, Registration, RequestId, RunnerGroup, ScaleSet, SessionAnswer,
    Statistics, expiry,
};
use crate::Error;
use crate::http::{Answer, Call, MAX_RESPONSE_BYTES, Services, Style, Transport};
use crate::json::decode;

/// How long before its end an admin token is replaced, in seconds.
const ADMIN_MARGIN: f64 = 60.0;
/// How long one is used that does not say when it ends, in seconds.
const ADMIN_LIFETIME: f64 = 600.0;
/// The waits before a registration token that GitHub does not know yet is sent again. It can take a moment until every
/// server there knows a new one.
const NEW_TOKEN_WAITS: [Duration; 3] = [Duration::from_secs(1), Duration::from_secs(2), Duration::from_secs(4)];
/// How many runners a scale set has at most, for GitHub to hand out no more jobs than that.
const CAPACITY: HeaderName = HeaderName::from_static("x-scalesetmaxcapacity");

/// The scale sets of one account.
pub(super) struct Service {
    account: GitHubForge,
    /// Held while a token is made, so that requests that start together get the same one.
    admin: tokio::sync::Mutex<Option<Admin>>,
}

/// The way to the Actions service.
#[derive(Clone)]
struct Admin {
    service: Url,
    transport: Arc<Transport>,
    /// In seconds since 1970.
    good_until: f64,
}

/// An open session, which receives the messages of a scale set.
#[derive(Clone)]
pub(super) struct Session {
    pub(super) id: SessionId,
    /// The number of the scale set.
    pub(super) set: i64,
    queue: Url,
    transport: Arc<Transport>,
    pub(super) statistics: Option<Statistics>,
}

impl Service {
    pub(super) fn new(account: GitHubForge) -> Self {
        Self {
            account,
            admin: tokio::sync::Mutex::default(),
        }
    }

    pub(super) const fn account(&self) -> &GitHubForge {
        &self.account
    }

    pub(super) fn services(&self) -> &Services {
        self.account.client().services()
    }

    /// The number of the scale set `name` in the runner group `group`, which is made if there is none. Its name is the one
    /// label it needs: a workflow can only ask for that.
    pub(super) async fn ensure(&self, name: &str, group: &str) -> Result<i64, Error> {
        let group = self.group(group).await?;
        let query = [("runnerGroupId", &*group.to_string()), ("name", name)];
        let mut found: List<ScaleSet> = self.read("scale sets", "/runnerscalesets", &query).await?;
        let count = found.value.len();
        if count > 1 {
            let problem = format!("scale-set lookup for '{name}' returned {count} results");
            return Err(ScaleSetError::Service(problem).into());
        }
        let labels = json!([{ "name": name, "type": "System" }]);
        let Some(set) = found.value.pop() else {
            let body = json!({ "name": name, "runnerGroupId": group, "labels": labels });
            let made = self
                .send(Method::POST, "/runnerscalesets", &[], Some(body.to_string()))
                .await?;
            return Ok(decode::<ScaleSet>(ForgeId::GitHub, "new scale set", &made.body)?.id);
        };
        if !set.has_label(name) {
            let path = format!("/runnerscalesets/{}", set.id);
            let body = json!({ "labels": labels }).to_string();
            let changed = self.send(Method::PATCH, &path, &[], Some(body)).await?;
            let changed = decode::<ScaleSet>(ForgeId::GitHub, "scale set", &changed.body);
            if !changed.is_ok_and(|set| set.has_label(name)) {
                let text = format!("GitHub did not confirm the label '{name}' of the scale set '{name}'");
                self.services().log.warn("scaleset", &text);
            }
        }
        Ok(set.id)
    }

    /// Some servers ignore the filter and some answer with nothing, so the names are compared here.
    async fn group(&self, name: &str) -> Result<i64, Error> {
        for query in [&[("groupName", name)][..], &[]] {
            let groups: List<RunnerGroup> = self.read("runner groups", "/runnergroups/", query).await?;
            let exact = groups.value.iter().find(|group| group.name == name);
            let alike = || groups.value.iter().find(|group| group.name.eq_ignore_ascii_case(name));
            if let Some(group) = exact.or_else(alike) {
                return Ok(group.id);
            }
        }
        let problem = format!("runner group '{name}' was not found; create it in GitHub before attaching");
        Err(ScaleSetError::Service(problem).into())
    }

    /// The jobs that GitHub counts on the scale set for.
    pub(super) async fn statistics(&self, set: i64) -> Result<Option<Statistics>, Error> {
        let set: ScaleSet = self.read("scale set", &format!("/runnerscalesets/{set}"), &[]).await?;
        Ok(set.statistics)
    }

    /// Makes a runner that takes one job of the scale set. Returns what it starts with.
    pub(super) async fn jit_config(&self, set: i64, runner: &str) -> Result<Secret<String>, Error> {
        let path = format!("/runnerscalesets/{set}/generatejitconfig");
        let body = json!({ "name": runner, "workFolder": "_work" }).to_string();
        let answer = self.send(Method::POST, &path, &[], Some(body)).await?;
        let JitConfig { encoded } = decode(ForgeId::GitHub, "generatejitconfig", &answer.body)?;
        self.services().redactor.register_registration_secret(&encoded);
        Ok(Secret::new(encoded))
    }

    /// Opens a session. GitHub allows one for each scale set.
    pub(super) async fn open_session(&self, set: i64) -> Result<Session, Error> {
        let body = json!({ "ownerName": self.owner() }).to_string();
        let path = format!("/runnerscalesets/{set}/sessions");
        self.session(set, Method::POST, &path, Some(body)).await
    }

    /// Who the session says it is of.
    pub(super) fn owner(&self) -> &str {
        self.account.client().credentials().owner()
    }

    /// The same session with a new token for its queue.
    pub(super) async fn refresh_session(&self, set: i64, id: &SessionId) -> Result<Session, Error> {
        self.session(set, Method::PATCH, &session_path(set, id), None).await
    }

    pub(super) async fn delete_session(&self, session: &Session) -> Result<(), Error> {
        let path = session_path(session.set, &session.id);
        self.send(Method::DELETE, &path, &[], None).await.map(drop)
    }

    async fn session(&self, set: i64, method: Method, path: &str, body: Option<String>) -> Result<Session, Error> {
        let answer = self.send(method, path, &[], body).await.map_err(|error| match error {
            Error::Http { status: 409, .. } => ScaleSetError::Conflict.into(),
            error => error,
        })?;
        let answer: SessionAnswer = decode(ForgeId::GitHub, "session", &answer.body)?;
        let id = SessionId::new(answer.session_id);
        Ok(Session {
            id: id.ok_or_else(|| ScaleSetError::Service("invalid session id".to_owned()))?,
            set,
            queue: endpoint::queue(&answer.message_queue_url, self.account.client().credentials())?,
            transport: self.transport(&Secret::new(answer.message_queue_access_token))?,
            statistics: answer.statistics,
        })
    }

    /// Waits for the message after `last`. GitHub answers with none after most of a minute. It hands out no more jobs than
    /// `slots` allows.
    pub(super) async fn next_message(
        &self,
        session: &Session,
        last: Option<i64>,
        slots: usize,
    ) -> Result<Option<Message>, Error> {
        let url = endpoint::next_message(&session.queue, last);
        let call = Call::new(Method::GET, url, MAX_RESPONSE_BYTES);
        let call = call.with_header(CAPACITY, HeaderValue::from(slots)).held_open();
        let answer = session.transport.call(call).await.map_err(expired)?;
        if answer.status != StatusCode::OK {
            return Ok(None);
        }
        let message: MessageAnswer = decode(ForgeId::GitHub, "message", &answer.body)?;
        Ok(Some(message.into()))
    }

    /// Takes a message out of the queue.
    pub(super) async fn delete_message(&self, session: &Session, message: i64) -> Result<(), Error> {
        let url = endpoint::message(&session.queue, message);
        let deleted = session
            .transport
            .call(Call::new(Method::DELETE, url, MAX_RESPONSE_BYTES))
            .await;
        match deleted {
            // An earlier attempt got through and its answer did not.
            Ok(_) | Err(Error::NotFound { .. }) => Ok(()),
            Err(error) => Err(expired(error)),
        }
    }

    /// Takes on the offered jobs `requests`. Returns those this scale set got: somebody else may have been faster. To
    /// ask again for one that it has already does nothing.
    pub(super) async fn acquire(&self, session: &Session, requests: &[RequestId]) -> Result<Vec<i64>, Error> {
        let numbers: Vec<_> = requests.iter().map(|request| request.0).collect();
        let service = self.admin().await?.service;
        let url = endpoint::runtime(&service, &format!("/runnerscalesets/{}/acquirejobs", session.set), &[]);
        let call = Call::new(Method::POST, url, MAX_RESPONSE_BYTES).with_json(json!(numbers).to_string());
        let answer = session.transport.call(call).await.map_err(expired)?;
        let acquired = decode::<Acquired>(ForgeId::GitHub, "acquirejobs", &answer.body);
        Ok(acquired.map_or_else(
            |error| {
                // GitHub took the request, so the jobs are this scale set's as far as anyone can tell.
                let jobs = counted(numbers.len(), "job", "jobs");
                let text = format!("acquired {jobs} but could not read the reply: {error}");
                self.services().log.warn("scaleset", &text);
                numbers.clone()
            },
            |acquired| acquired.value,
        ))
    }

    async fn read<T: DeserializeOwned>(
        &self,
        what: &'static str,
        path: &str,
        query: &[(&str, &str)],
    ) -> Result<T, Error> {
        decode(
            ForgeId::GitHub,
            what,
            &self.send(Method::GET, path, query, None).await?.body,
        )
    }

    /// Sends a request with the admin token. One that is refused before its time is replaced once.
    async fn send(
        &self,
        method: Method,
        path: &str,
        query: &[(&str, &str)],
        body: Option<String>,
    ) -> Result<Answer, Error> {
        let call = |admin: &Admin| {
            let url = endpoint::runtime(&admin.service, path, query);
            let call = Call::new(method.clone(), url, MAX_RESPONSE_BYTES);
            match &body {
                Some(body) => call.with_json(body.clone()),
                None => call,
            }
        };
        let admin = self.admin().await?;
        match admin.transport.call(call(&admin)).await {
            Err(Error::Unauthorized { .. }) => {
                self.forget(&admin).await;
                let admin = self.admin().await?;
                admin.transport.call(call(&admin)).await
            }
            answer => answer,
        }
    }

    async fn forget(&self, refused: &Admin) {
        let mut latest = self.admin.lock().await;
        // Another request may have replaced it already.
        latest.take_if(|latest| Arc::ptr_eq(&latest.transport, &refused.transport));
    }

    async fn admin(&self) -> Result<Admin, Error> {
        let mut latest = self.admin.lock().await;
        let now = self.services().now().map_or(f64::INFINITY, Timestamp::unix_seconds);
        if let Some(admin) = latest.as_ref().filter(|admin| now + ADMIN_MARGIN < admin.good_until) {
            return Ok(admin.clone());
        }
        let Registration { url, token } = self
            .register()
            .await
            .map_err(|error| ScaleSetError::AdminToken(Box::new(error)))?;
        let admin = Admin {
            service: endpoint::service(&url, self.account.client().credentials())?,
            good_until: expiry(&token).unwrap_or(now + ADMIN_LIFETIME),
            transport: self.transport(&Secret::new(token))?,
        };
        *latest = Some(admin.clone());
        Ok(admin)
    }

    async fn register(&self) -> Result<Registration, Error> {
        let client = self.account.client();
        let token = client.fetch_registration_token().await?.token;
        let style = Style::github_registration(&token).ok_or(Error::Unauthorized { forge: ForgeId::GitHub })?;
        let transport = Transport::new(client.http().clone(), style);
        let body = json!({ "url": client.credentials().registration_url(), "runner_event": "register" }).to_string();
        let mut waits = NEW_TOKEN_WAITS.into_iter();
        loop {
            let url = client.url("/actions/runner-registration");
            let call = Call::new(Method::POST, url, MAX_RESPONSE_BYTES).with_json(body.clone());
            match (transport.call(call).await, waits.next()) {
                (Err(Error::Unauthorized { .. } | Error::Forbidden { .. }), Some(wait)) => {
                    self.services().pacer.pause(wait).await;
                }
                (answer, _) => return decode(ForgeId::GitHub, "runner-registration", &answer?.body),
            }
        }
    }

    /// Sends with `token`, which nobody has seen before.
    fn transport(&self, token: &Secret<String>) -> Result<Arc<Transport>, Error> {
        self.services().redactor.register_registration_secret(token.expose());
        let style = Style::github_actions(token).ok_or(Error::Unauthorized { forge: ForgeId::GitHub })?;
        Ok(Arc::new(Transport::new(self.account.client().http().clone(), style)))
    }
}

fn session_path(set: i64, id: &SessionId) -> String {
    format!("/runnerscalesets/{set}/sessions/{}", id.as_str())
}

/// What a refused token means where only that of the queue is sent.
fn expired(error: Error) -> Error {
    match error {
        Error::Unauthorized { .. } => ScaleSetError::TokenExpired.into(),
        error => error,
    }
}
