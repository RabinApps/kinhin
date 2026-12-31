//! The routes of the service. `RecipeClient.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::Secret;
use reqwest::Method;
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};

use super::document::{is_hash, sha256};
use super::image::{CHUNK, Content};
use super::names::{check_name, check_workspace};
use super::transport::{Ask, LONG, Reply, SHORT, Transport, checked};
use super::{
    FinishedImage, ProServer, Recipe, RecipeAccount, RecipeDocument, RecipeDownload, RecipeError, RecipeEvent,
    RecipeImageError, RecipeSummary, RecipeVersion, ServiceCode, ServiceFailure, StorageUsage,
};

/// The most that an answer may hold. The largest honest one is a document at its limit, written as a JSON string.
const MAX_ANSWER: usize = 2 << 20;
/// How the path of every route starts.
const ROUTES: &str = "api/images/v1/";
const JSON: &str = "application/json";
const BYTES: &str = "application/octet-stream";
/// How often a part of an image is sent or fetched again.
const CHUNK_RETRIES: u32 = 3;

/// Asks the service with one token.
#[derive(Clone)]
pub struct RecipeClient {
    transport: Transport,
    /// For parts of images.
    patient: Transport,
    token: Secret<String>,
}

/// What saving a recipe did.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Saved {
    /// The version that has it.
    pub version: RecipeVersion,
    /// False when the newest version was the same already.
    pub is_new: bool,
}

#[derive(Serialize)]
struct NewVersion<'a> {
    document: &'a str,
    parent: u64,
    sha256: &'a str,
}

impl RecipeClient {
    /// A client for `server` with `token`, which `redactor` learns.
    ///
    /// # Errors
    /// When that is no token.
    pub fn new(server: ProServer, token: &str, redactor: Arc<LogRedactor>) -> Result<Self, RecipeError> {
        let token = checked(token, &redactor)?;
        let transport = Transport::new(server.clone(), redactor.clone(), SHORT);
        let patient = Transport::new(server, redactor, LONG);
        let transports = transport.and_then(|transport| patient.map(|patient| (transport, patient)));
        transports.map(|(transport, patient)| Self {
            transport,
            patient,
            token,
        })
    }

    /// Asks `server` whether it knows whom `token` belongs to.
    ///
    /// # Errors
    /// When it does not, or cannot be asked.
    pub async fn check_token(server: ProServer, token: &str, redactor: Arc<LogRedactor>) -> Result<(), RecipeError> {
        let client = Self::new(server, token, redactor)?;
        client.account().await.map(drop)
    }

    /// The server that it asks.
    #[must_use]
    pub const fn server(&self) -> &ProServer {
        &self.transport.server
    }

    /// Whom the token belongs to, and their workspaces.
    ///
    /// # Errors
    /// When the service does not answer or refuses, as for all of these.
    pub async fn account(&self) -> Result<RecipeAccount, RecipeError> {
        self.get("me").await
    }

    /// The workspace to use: the one that is `named`, else the only one there is.
    ///
    /// # Errors
    /// When there is none, or more than one.
    pub async fn workspace(&self, named: Option<&str>) -> Result<String, RecipeError> {
        if let Some(id) = named {
            return check_workspace(id).map(|()| id.to_owned());
        }
        let workspaces = self.account().await?.workspaces;
        match workspaces.as_slice() {
            [] => Err(RecipeError::NoWorkspace),
            [only] => Ok(only.id.clone()),
            _ => Err(RecipeError::WorkspaceRequired(workspaces)),
        }
    }

    /// The recipes of a workspace, by name.
    ///
    /// # Errors
    /// When the service does not answer or refuses.
    pub async fn recipes(&self, workspace: &str) -> Result<Vec<RecipeSummary>, RecipeError> {
        #[derive(Deserialize)]
        struct Answer {
            recipes: Vec<RecipeSummary>,
        }
        let path = recipes_path(workspace)?;
        self.get(&path).await.map(|Answer { recipes }| recipes)
    }

    /// Saves `recipe` as the version after `parent`, which is 0 for a new one.
    ///
    /// # Errors
    /// When someone saved another version after `parent`, and when the service does not answer or refuses.
    pub async fn save(&self, recipe: &Recipe, name: &str, parent: u64, workspace: &str) -> Result<Saved, RecipeError> {
        #[derive(Deserialize)]
        struct Answer {
            version: RecipeVersion,
        }
        let path = versions_path(workspace, name)?;
        let RecipeDocument { text, sha256 } = RecipeDocument::of(recipe)?;
        let request = NewVersion {
            document: &text,
            parent,
            sha256: &sha256,
        };
        // At most twice as long as the document, which the service takes.
        let reply = self.send(Method::POST, &path, Some((JSON, json(&request)))).await?;
        let Answer { version } = read(&reply)?;
        check_version(&version, name)?;
        if version.sha256 != sha256 {
            let why = "it confirms another recipe than the one that was sent";
            return Err(RecipeError::UnexpectedAnswer(why.to_owned()));
        }
        Ok(Saved {
            version,
            is_new: reply.status == 201,
        })
    }

    /// The versions that the service keeps, the newest first.
    ///
    /// # Errors
    /// When the service does not answer or refuses.
    pub async fn versions(&self, name: &str, workspace: &str) -> Result<Vec<RecipeVersion>, RecipeError> {
        #[derive(Deserialize)]
        struct Answer {
            versions: Vec<RecipeVersion>,
        }
        let path = versions_path(workspace, name)?;
        self.get(&path).await.map(|Answer { versions }| versions)
    }

    /// The number of the newest version, or 0 when there is no such recipe. It comes from the list of versions: downloading
    /// the recipe would show up in the workspace's activity as somebody reading it.
    ///
    /// # Errors
    /// When the service does not answer or refuses.
    pub async fn newest_version(&self, name: &str, workspace: &str) -> Result<u64, RecipeError> {
        match self.versions(name, workspace).await {
            Ok(versions) => Ok(versions.iter().map(|version| version.version).max().unwrap_or(0)),
            Err(RecipeError::Service(failure)) if failure.code == ServiceCode::NotFound => Ok(0),
            Err(error) => Err(error),
        }
    }

    /// Downloads one version, or the newest, checks it against its hash and reads it.
    ///
    /// # Errors
    /// When it is not what the service says it is, and when the service does not answer or refuses.
    pub async fn download(
        &self,
        name: &str,
        version: Option<u64>,
        workspace: &str,
    ) -> Result<RecipeDownload, RecipeError> {
        #[derive(Deserialize)]
        struct Answer {
            version: RecipeVersion,
            document: String,
        }
        let which = version.map_or_else(|| "latest".to_owned(), |version| version.to_string());
        let path = format!("{}/{which}", versions_path(workspace, name)?);
        let answer: Answer = self.get(&path).await?;
        check_version(&answer.version, name)?;
        check_number(&answer.version, version.unwrap_or(answer.version.version))?;
        let recipe = RecipeDocument::read(&answer.document, &answer.version.sha256)?;
        Ok(RecipeDownload {
            version: answer.version,
            recipe,
        })
    }

    /// Deletes a recipe with every version of it.
    ///
    /// # Errors
    /// When the service does not answer or refuses.
    pub async fn delete(&self, name: &str, workspace: &str) -> Result<(), RecipeError> {
        let path = recipe_path(workspace, name)?;
        self.send(Method::DELETE, &path, None).await.map(drop)
    }

    /// What happened last to the recipes of the workspace, the newest first.
    ///
    /// # Errors
    /// When the service does not answer or refuses.
    pub async fn activity(&self, workspace: &str) -> Result<Vec<RecipeEvent>, RecipeError> {
        #[derive(Deserialize)]
        struct Answer {
            events: Vec<RecipeEvent>,
        }
        let path = workspace_path(workspace, "activity")?;
        self.get(&path).await.map(|Answer { events }| events)
    }

    /// How much of its storage the workspace uses.
    ///
    /// # Errors
    /// When the service does not answer or refuses.
    pub async fn usage(&self, workspace: &str) -> Result<StorageUsage, RecipeError> {
        let path = workspace_path(workspace, "usage")?;
        self.get(&path).await
    }

    /// Removes the finished image of a version. The recipe stays.
    ///
    /// # Errors
    /// When the service does not answer or refuses.
    pub async fn delete_image(&self, name: &str, version: u64, workspace: &str) -> Result<(), RecipeError> {
        let path = image_path(workspace, name, version)?;
        self.send(Method::DELETE, &path, None).await.map(drop)
    }

    /// Which of these chunks the workspace does not have yet.
    pub(super) async fn missing_chunks(
        &self,
        chunks: &BTreeSet<String>,
        workspace: &str,
    ) -> Result<BTreeSet<String>, RecipeError> {
        #[derive(Serialize)]
        struct Question<'a> {
            chunks: &'a BTreeSet<String>,
        }
        #[derive(Deserialize)]
        struct Answer {
            missing: BTreeSet<String>,
        }
        let path = workspace_path(workspace, "chunks/check")?;
        let body = json(&Question { chunks });
        let reply = self.send(Method::POST, &path, Some((JSON, body))).await?;
        let Answer { missing } = read(&reply)?;
        if missing.is_subset(chunks) {
            Ok(missing)
        } else {
            let why = "it asks for parts this image doesn't have";
            Err(RecipeError::UnexpectedAnswer(why.to_owned()))
        }
    }

    /// Stores a chunk. One that is there already changes nothing.
    pub(super) async fn put_chunk(&self, hash: &str, bytes: Vec<u8>, workspace: &str) -> Result<(), RecipeError> {
        let path = chunk_path(workspace, hash)?;
        let sent = self.send_chunk(Method::PUT, &path, Some((BYTES, bytes))).await;
        sent.map(drop)
    }

    /// Downloads a chunk and checks it. One that arrives damaged is fetched once more.
    pub(super) async fn chunk(&self, hash: &str, workspace: &str) -> Result<Vec<u8>, RecipeError> {
        let path = chunk_path(workspace, hash)?;
        for _ in 0..2 {
            let bytes = self.send_chunk(Method::GET, &path, None).await?.body;
            if sha256(&bytes) == hash {
                return Ok(bytes);
            }
        }
        Err(RecipeImageError::Damaged("a part of the image").into())
    }

    /// Makes `document`, the list of the parts of an image and its hash, the finished image of a version. Its chunks have to
    /// be there already. The flag is false when it was the same before.
    pub(super) async fn put_image(
        &self,
        (content, sha256): &(String, String),
        name: &str,
        version: u64,
        workspace: &str,
    ) -> Result<(FinishedImage, bool), RecipeError> {
        #[derive(Serialize)]
        struct NewImage<'a> {
            content: &'a str,
            sha256: &'a str,
        }
        #[derive(Deserialize)]
        struct Answer {
            image: FinishedImage,
        }
        let path = image_path(workspace, name, version)?;
        let body = json(&NewImage { content, sha256 });
        let reply = self.send(Method::PUT, &path, Some((JSON, body))).await?;
        let Answer { image } = read(&reply)?;
        if image.sha256 == *sha256 {
            Ok((image, reply.status == 201))
        } else {
            let why = "it confirms another image than the one that was sent";
            Err(RecipeError::UnexpectedAnswer(why.to_owned()))
        }
    }

    /// The finished image of a version, and what it is made of.
    pub(super) async fn image(
        &self,
        name: &str,
        version: u64,
        workspace: &str,
    ) -> Result<(FinishedImage, Content), RecipeError> {
        #[derive(Deserialize)]
        struct Answer {
            version: RecipeVersion,
            image: FinishedImage,
            content: String,
        }
        let path = image_path(workspace, name, version)?;
        let answer: Answer = self.get(&path).await?;
        check_version(&answer.version, name)?;
        check_number(&answer.version, version)?;
        let content = Content::read(&answer.content, &answer.image.sha256)?;
        if content.is_for(&answer.image.platform) {
            Ok((answer.image, content))
        } else {
            let why = "it names two platforms for one image";
            Err(RecipeError::UnexpectedAnswer(why.to_owned()))
        }
    }

    async fn get<T: DeserializeOwned>(&self, path: &str) -> Result<T, RecipeError> {
        let reply = self.send(Method::GET, path, None).await?;
        read(&reply)
    }

    async fn send(
        &self,
        method: Method,
        path: &str,
        body: Option<(&'static str, Vec<u8>)>,
    ) -> Result<Reply, RecipeError> {
        // Every request can be repeated, also one that saves: the same document again is the same version. But a delete
        // would take a recipe that someone saved in between.
        let retries = if method == Method::DELETE { 0 } else { 2 };
        let ask = Ask {
            method,
            path: format!("{ROUTES}{path}"),
            body,
            limit: MAX_ANSWER,
            retries,
            waits_out: false,
        };
        self.accepted(self.transport.send(&ask, Some(&self.token)).await?)
    }

    /// The name of a chunk is that of its bytes, so that this can always be repeated.
    async fn send_chunk(
        &self,
        method: Method,
        path: &str,
        body: Option<(&'static str, Vec<u8>)>,
    ) -> Result<Reply, RecipeError> {
        let ask = Ask {
            method,
            path: format!("{ROUTES}{path}"),
            body,
            limit: CHUNK,
            retries: CHUNK_RETRIES,
            waits_out: true,
        };
        self.accepted(self.patient.send(&ask, Some(&self.token)).await?)
    }

    fn accepted(&self, reply: Reply) -> Result<Reply, RecipeError> {
        if (200..300).contains(&reply.status) {
            Ok(reply)
        } else {
            let failure = ServiceFailure::read(reply.status, &reply.body, &self.transport.redactor);
            Err(RecipeError::Service(failure))
        }
    }
}

/// `value` as JSON. Everything that is sent has such a form.
fn json(value: &impl Serialize) -> Vec<u8> {
    serde_json::to_vec(value).unwrap_or_default()
}

fn read<T: DeserializeOwned>(reply: &Reply) -> Result<T, RecipeError> {
    serde_json::from_slice(&reply.body).map_err(|_| {
        let why = "it isn't what this version of kinhin expects. Update kinhin";
        RecipeError::UnexpectedAnswer(why.to_owned())
    })
}

/// Every part of a path is checked, so that none can change which route is asked.
fn workspace_path(workspace: &str, rest: &str) -> Result<String, RecipeError> {
    check_workspace(workspace).map(|()| format!("workspaces/{workspace}/{rest}"))
}

fn recipes_path(workspace: &str) -> Result<String, RecipeError> {
    workspace_path(workspace, "recipes")
}

fn recipe_path(workspace: &str, name: &str) -> Result<String, RecipeError> {
    check_name(name).and_then(|()| workspace_path(workspace, &format!("recipes/{name}")))
}

fn versions_path(workspace: &str, name: &str) -> Result<String, RecipeError> {
    recipe_path(workspace, name).map(|path| format!("{path}/versions"))
}

fn image_path(workspace: &str, name: &str, version: u64) -> Result<String, RecipeError> {
    versions_path(workspace, name).map(|path| format!("{path}/{version}/image"))
}

fn chunk_path(workspace: &str, hash: &str) -> Result<String, RecipeError> {
    if is_hash(hash) {
        workspace_path(workspace, &format!("chunks/{hash}"))
    } else {
        let why = "a chunk has a malformed name";
        Err(RecipeImageError::InvalidContent(why.to_owned()).into())
    }
}

/// Refuses a version of another recipe than the one that was asked for: its hash would fit, and the wrong code would run.
fn check_version(version: &RecipeVersion, name: &str) -> Result<(), RecipeError> {
    if version.name.eq_ignore_ascii_case(name) && version.version > 0 {
        Ok(())
    } else {
        let why = format!("it is about another recipe than '{name}'");
        Err(RecipeError::UnexpectedAnswer(why))
    }
}

fn check_number(version: &RecipeVersion, asked: u64) -> Result<(), RecipeError> {
    if version.version == asked {
        Ok(())
    } else {
        let why = format!("it holds version {}, not {asked}", version.version);
        Err(RecipeError::UnexpectedAnswer(why))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn no_name_changes_which_route_is_asked() {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let server = ProServer::new(ProServer::PUBLIC).unwrap();
        let client = RecipeClient::new(server, "a-token", redactor).unwrap();
        let bad = "../me";
        assert!(client.missing_chunks(&BTreeSet::new(), bad).await.is_err());
        assert!(client.put_chunk(bad, Vec::new(), bad).await.is_err());
        assert!(client.chunk(bad, bad).await.is_err());
        assert!(client.put_image(&Default::default(), bad, 1, bad).await.is_err());
        assert!(client.image(bad, 1, bad).await.is_err());
    }
}
