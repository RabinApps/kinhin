//! The requests kinhin sends to Bitbucket. Ported from `BitbucketClient.swift`.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{FinishedJob, ForgeId, ForgeRateLimit, Secret, Timestamp};
use reqwest::{Method, Url};
use serde::de::DeserializeOwned;

use super::BitbucketCredentials;
use super::labels::SELF_HOSTED;
use super::models::{Active, CreatedRunner, Named, NewRunner, Page, Pipeline, Repository, Runner, Step};
use super::pipelines_file::{Files, PipelinesFile};
use crate::cache::{Absence, SharedList};
use crate::history::{is_since, newest};
use crate::http::encoding::segment;
use crate::http::pagination::{PAGES, trusted};
use crate::http::{Call, MAX_RESPONSE_BYTES, Services, Style, Transport};
use crate::json::decode;
use crate::{Error, ForgeHttp, RepoRef};

const FORGE: ForgeId = ForgeId::Bitbucket;
/// How long the runners are good, and the pipelines of an account with one repository. Every instance looks each second,
/// and a token is good for about 1000 requests an hour. Swift asks again after three seconds.
const TTL: Duration = Duration::from_secs(15);
/// How long the pipelines of a workspace are good: each look costs a request for each repository.
const WORKSPACE_TTL: Duration = Duration::from_mins(1);
/// How long the list of repositories is good.
const REPOSITORIES_TTL: Duration = Duration::from_secs(30);
/// How many repositories of a workspace are looked at: those where something happened last.
const REPOSITORIES: usize = 20;
/// How many finished pipelines of each repository a look at the past reads.
const FINISHED_PIPELINES: usize = 5;
/// The most bytes of a pipelines file.
const FILE_BYTES: usize = 1 << 20;
const FILE: &str = "bitbucket-pipelines.yml";

/// A repository.
#[derive(Clone)]
struct Place {
    /// `workspace/slug`.
    name: String,
    /// Its address.
    path: String,
}

impl Place {
    /// `name` can be anything that an answer has.
    fn new(name: String) -> Result<Self, Error> {
        let (workspace, slug) = name.split_once('/').unwrap_or((&name, ""));
        let path = format!(
            "/2.0/repositories/{}/{}",
            segment(FORGE, workspace)?,
            segment(FORGE, slug)?
        );
        Ok(Self { name, path })
    }

    fn pipelines(&self) -> String {
        format!("{}/pipelines/", self.path)
    }
}

/// A client for one account on Bitbucket.
pub struct BitbucketClient {
    credentials: BitbucketCredentials,
    transport: Transport,
    runners: SharedList<Runner>,
    /// Whether the token may not list the runners.
    no_runners: Absence,
    active: SharedList<Active>,
    repositories: SharedList<Place>,
    files: Files,
}

impl BitbucketClient {
    /// A client that sends its requests over `http`.
    ///
    /// # Errors
    /// [`Error::Unauthorized`] when the token cannot be sent, such as when it holds a line break.
    pub fn new(http: ForgeHttp, credentials: BitbucketCredentials) -> Result<Self, Error> {
        let token = &credentials.unified.token;
        http.services().redactor.register_secret(token.expose());
        let Some(style) = Style::bearer(FORGE, token) else {
            return Err(Error::Unauthorized { forge: FORGE });
        };
        let has_one = credentials.scope().repository.is_some();
        Ok(Self {
            transport: Transport::new(http, style),
            runners: SharedList::new(TTL),
            no_runners: Absence::default(),
            active: SharedList::new(if has_one { TTL } else { WORKSPACE_TTL }),
            repositories: SharedList::new(REPOSITORIES_TTL),
            files: Files::default(),
            credentials,
        })
    }

    pub(super) const fn credentials(&self) -> &BitbucketCredentials {
        &self.credentials
    }

    pub(super) const fn services(&self) -> &Services {
        self.transport.http().services()
    }

    pub(super) fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.transport.rate_limit()
    }

    /// What the account has, for the user to pick from: the repositories the token can see, or its own one.
    ///
    /// # Errors
    /// [`Error`] when Bitbucket does not list them.
    pub async fn list_scopes(&self) -> Result<Vec<RepoRef>, Error> {
        let reference = |full_name: String| RepoRef {
            full_name,
            is_private: false,
            has_actions_enabled: None,
        };
        if self.credentials.scope().repository.is_some() {
            return Ok(vec![reference(self.credentials.unified.scope.clone())]);
        }
        let found: Vec<Repository> = self
            .paged("repositories", &self.repositories_path(), "role=contributor&")
            .await?;
        let mut found: Vec<_> = found.into_iter().map(|found| reference(found.full_name)).collect();
        RepoRef::sort(&mut found);
        Ok(found)
    }

    /// Checks that the token can see the scope. Returns the ids of the workspace and of the one repository.
    pub(super) async fn resolve_scope(&self) -> Result<(String, Option<String>), Error> {
        let scope = self.credentials.scope();
        let address = format!("/2.0/workspaces/{}", scope.workspace);
        let workspace = self.get::<Named>("workspace", &address);
        if scope.repository.is_none() {
            let found = known(workspace.await, || format!("workspace {}", scope.workspace))?;
            return Ok((found.uuid, None));
        }
        // First, because a token of the repository may not see the workspace.
        let name = &self.credentials.unified.scope;
        let found: Result<Named, _> = self.get("repository", &format!("/2.0/repositories/{name}")).await;
        let found = known(found, || format!("repository {name}"))?;
        Ok((workspace.await?.uuid, Some(found.uuid)))
    }

    /// The runners of the scope, at most a few seconds old; `None` when the token may not list them.
    pub(super) async fn runners(&self) -> Result<Option<Vec<Runner>>, Error> {
        let clock = &*self.services().clock;
        if self.no_runners.is_known(clock.elapsed()) {
            return Ok(None);
        }
        let path = self.runners_path();
        match self.runners.get(clock, self.paged("runners", &path, "")).await {
            Ok(runners) => Ok(Some(runners)),
            Err(Error::NotFound { .. } | Error::Forbidden { .. }) => {
                self.no_runners.record(clock.elapsed());
                let text = "this token cannot list runners; watching running steps instead";
                self.services().log.info(FORGE.as_str(), text);
                Ok(None)
            }
            Err(error) => Err(error),
        }
    }

    /// Whether the token may not list the runners, as far as is known.
    pub(super) fn has_no_runners(&self) -> bool {
        self.no_runners.is_known(self.services().clock.elapsed())
    }

    /// Has the next [`runners`](Self::runners) ask Bitbucket.
    pub(super) fn forget_runners(&self) {
        self.runners.invalidate();
    }

    /// Makes a runner. Returns its id, and the id and the secret it starts with, which Bitbucket never shows again.
    pub(super) async fn create_runner(
        &self,
        name: &str,
        labels: &[String],
    ) -> Result<(String, String, Secret<String>), Error> {
        // A struct of texts can always be written.
        let json = serde_json::to_string(&NewRunner { labels, name }).unwrap_or_default();
        let call = Call::new(Method::POST, self.url(&self.runners_path()), MAX_RESPONSE_BYTES).with_json(json);
        let created = self.transport.call(call).await;
        self.forget_runners();
        let created: CreatedRunner = decode(FORGE, "created runner", &created?.body)?;
        let uuid = created.uuid.clone();
        let Some((client, secret)) = created.into_client() else {
            // Nobody can ever start it.
            self.discard_runner(&uuid, &format!("deleting runner {name} created without a secret"))
                .await;
            return Err(Error::MissingBitbucketSecret(name.to_owned()));
        };
        self.services().redactor.register_registration_secret(&secret);
        Ok((uuid, client, Secret::new(secret)))
    }

    /// Deletes a runner that is of no use. One that stays costs nothing but a line in Bitbucket's list.
    pub(super) async fn discard_runner(&self, uuid: &str, task: &str) {
        if let Err(error) = self.delete_runner(uuid).await {
            self.warn(&format!("{task} failed: {error}"));
        }
    }

    /// Deletes a runner. One that is gone is as good as deleted.
    pub(super) async fn delete_runner(&self, uuid: &str) -> Result<(), Error> {
        let url = self.url(&format!("{}/{}", self.runners_path(), segment(FORGE, uuid)?));
        let deleted = self.transport.send(Method::DELETE, url, MAX_RESPONSE_BYTES).await;
        self.forget_runners();
        match deleted {
            Err(Error::NotFound { .. }) => {
                let text = format!("runner {uuid} is already gone");
                self.services().log.info(FORGE.as_str(), &text);
                Ok(())
            }
            deleted => deleted.map(drop),
        }
    }

    /// The pipelines that are under way with their steps, at most as old as the limit of requests makes them.
    pub(super) async fn active(&self) -> Result<Vec<Active>, Error> {
        self.active.get(&*self.services().clock, self.read_active()).await
    }

    /// Has the next [`active`](Self::active) ask Bitbucket.
    pub(super) fn forget_active(&self) {
        self.active.invalidate();
    }

    async fn read_active(&self) -> Result<Vec<Active>, Error> {
        let mut active = Vec::new();
        for repository in self.watched().await? {
            let path = repository.pipelines();
            // The newest ones, of which only the first can still be under way.
            let pipelines: Vec<Pipeline> = self.first_page("pipelines", &path, "sort=-created_on&").await?;
            for pipeline in pipelines.into_iter().filter(Pipeline::is_active) {
                let steps = self.steps(&repository, &pipeline).await?;
                active.push(self.with_labels(pipeline, repository.clone(), steps).await);
            }
        }
        Ok(active)
    }

    async fn steps(&self, repository: &Place, pipeline: &Pipeline) -> Result<Vec<Step>, Error> {
        let pipeline = segment(FORGE, &pipeline.uuid)?;
        let path = format!("{}{pipeline}/steps", repository.pipelines());
        self.paged("steps", &path, "").await
    }

    /// Adds the labels that each step asks for, from the pipelines file.
    async fn with_labels(&self, pipeline: Pipeline, repository: Place, steps: Vec<Step>) -> Active {
        let file = match pipeline.commit() {
            Some(commit) => self.file(&repository, commit).await,
            None => None,
        };
        let labels = |step: &Step| match (&step.runs_on, &file) {
            (Some(labels), _) if !labels.is_empty() => labels.clone(),
            (_, Some(file)) => file.labels_of(step.name.as_deref()).to_vec(),
            // An idle runner that goes away again costs less than a pipeline that waits for ever.
            (_, None) => vec![SELF_HOSTED.to_owned()],
        };
        let steps = steps.into_iter().map(|step| (labels(&step), step));
        Active {
            repository: repository.name,
            steps: steps.map(|(labels, step)| (step, labels)).collect(),
            pipeline,
        }
    }

    /// The pipelines file at `commit`, which is empty when there is none; `None` when nobody can read it now.
    async fn file(&self, repository: &Place, commit: &str) -> Option<Arc<PipelinesFile>> {
        let key = format!("{}@{commit}", repository.name);
        if let Some(file) = self.files.get(&key) {
            return Some(file);
        }
        let problem = match self.read_file(repository, commit).await {
            Ok(None) => return Some(self.files.keep(key, PipelinesFile::default())),
            Ok(Some(text)) => match PipelinesFile::parse(&text) {
                Ok(file) => return Some(self.files.keep(key, file)),
                // The reason can quote the file.
                Err(_) => "it is no valid YAML".to_owned(),
            },
            Err(error) => error.to_string(),
        };
        self.warn(&format!("could not read {FILE} of {key}: {problem}"));
        None
    }

    async fn read_file(&self, repository: &Place, commit: &str) -> Result<Option<Vec<u8>>, Error> {
        let path = format!("{}/src/{}/{FILE}", repository.path, segment(FORGE, commit)?);
        let call = Call::new(Method::GET, self.url(&path), FILE_BYTES).accepting("*/*");
        match self.transport.call(call).await {
            Err(Error::NotFound { .. }) => Ok(None),
            answer => answer.map(|answer| Some(answer.body)),
        }
    }

    /// The log of a step so far.
    pub(super) async fn step_log(&self, repository: &str, pipeline: &str, step: &str) -> Result<String, Error> {
        let path = format!(
            "{}{}/steps/{}/log",
            Place::new(repository.to_owned())?.pipelines(),
            segment(FORGE, pipeline)?,
            segment(FORGE, step)?
        );
        let call = Call::new(Method::GET, self.url(&path), MAX_RESPONSE_BYTES).accepting("application/octet-stream");
        let answer = self.transport.call(call).await?;
        Ok(String::from_utf8_lossy(&answer.body).into_owned())
    }

    /// The steps of the last pipelines that passed, newest first, at most `limit` that ended at `since` or later. A
    /// repository that the token may not look into is left out.
    pub(super) async fn finished(&self, since: Timestamp, limit: usize) -> Result<Vec<FinishedJob>, Error> {
        let mut found = Vec::new();
        for repository in self.watched().await? {
            match self.finished_in(&repository, since, limit, &mut found).await {
                Err(error @ (Error::NotFound { .. } | Error::Forbidden { .. })) => {
                    self.warn(&format!("skipping finished history of {}: {error}", repository.name));
                }
                finished => finished?,
            }
            if found.len() >= limit {
                break;
            }
        }
        Ok(newest(found, since, limit))
    }

    async fn finished_in(
        &self,
        repository: &Place,
        since: Timestamp,
        limit: usize,
        found: &mut Vec<FinishedJob>,
    ) -> Result<(), Error> {
        let path = repository.pipelines();
        let query = "status=PASSED&sort=-created_on&";
        let pipelines: Vec<Pipeline> = self.first_page("pipelines", &path, query).await?;
        let recent = pipelines.iter().filter(|pipeline| pipeline.ended_since(since));
        for pipeline in recent.take(FINISHED_PIPELINES) {
            if found.len() >= limit {
                break;
            }
            let steps = self.steps(repository, pipeline).await?.into_iter();
            let finished = steps.filter_map(|step| step.into_finished(pipeline, &repository.name));
            found.extend(finished.filter(|job| is_since(job, since)));
        }
        Ok(())
    }

    /// The repositories whose pipelines are looked at.
    async fn watched(&self) -> Result<Vec<Place>, Error> {
        if self.credentials.scope().repository.is_some() {
            let name = self.credentials.unified.scope.clone();
            let path = format!("/2.0/repositories/{name}");
            return Ok(vec![Place { name, path }]);
        }
        let read = async {
            let found: Vec<Repository> = self
                .first_page("repositories", &self.repositories_path(), "sort=-updated_on&")
                .await?;
            let places = found
                .into_iter()
                .take(REPOSITORIES)
                .map(|found| Place::new(found.full_name));
            places.collect()
        };
        self.repositories.get(&*self.services().clock, read).await
    }

    /// The scope has nothing in it that an address has to encode.
    fn repositories_path(&self) -> String {
        format!("/2.0/repositories/{}", self.credentials.scope().workspace)
    }

    fn runners_path(&self) -> String {
        let is_repository = self.credentials.scope().repository.is_some();
        let owners = if is_repository { "repositories" } else { "workspaces" };
        format!(
            "/2.0/{owners}/{}/pipelines-config/runners",
            self.credentials.unified.scope
        )
    }

    pub(super) fn warn(&self, text: &str) {
        self.services().log.warn(FORGE.as_str(), text);
    }

    /// All pages of the list at `path`. `query` is empty or ends with `&`.
    async fn paged<T: DeserializeOwned>(&self, what: &'static str, path: &str, query: &str) -> Result<Vec<T>, Error> {
        let mut url = self.list_url(path, query);
        let mut found = Vec::new();
        for _ in PAGES {
            let page: Page<T> = self.read(what, url).await?;
            let next = page.next.filter(|_| !page.values.is_empty());
            found.extend(page.values);
            let Some(next) = next else { break };
            url = trusted(FORGE, &self.credentials.api, &next, &*self.services().redactor)?;
        }
        Ok(found)
    }

    /// The first page alone.
    async fn first_page<T: DeserializeOwned>(
        &self,
        what: &'static str,
        path: &str,
        query: &str,
    ) -> Result<Vec<T>, Error> {
        let page: Page<T> = self.read(what, self.list_url(path, query)).await?;
        Ok(page.values)
    }

    fn list_url(&self, path: &str, query: &str) -> Url {
        let mut url = self.url(path);
        url.set_query(Some(&format!("{query}pagelen=100")));
        url
    }

    /// Reads the JSON at `path`. `what` names it in an error.
    async fn get<T: DeserializeOwned>(&self, what: &'static str, path: &str) -> Result<T, Error> {
        self.read(what, self.url(path)).await
    }

    async fn read<T: DeserializeOwned>(&self, what: &'static str, url: Url) -> Result<T, Error> {
        let body = self.transport.send(Method::GET, url, MAX_RESPONSE_BYTES).await?;
        decode(FORGE, what, &body)
    }

    /// `path` is encoded.
    fn url(&self, path: &str) -> Url {
        let mut url = self.credentials.api.clone();
        url.set_path(path);
        url
    }
}

/// `found`, or that there is no `what`.
fn known<T>(found: Result<T, Error>, what: impl FnOnce() -> String) -> Result<T, Error> {
    found.map_err(|error| match error {
        Error::NotFound { .. } => Error::UnknownBitbucketScope(what()),
        error => error,
    })
}
