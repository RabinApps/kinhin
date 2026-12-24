//! The requests kinhin sends to Gitea and Forgejo. Ported from `GiteaClient.swift`.

mod jobs;
mod repositories;
mod runners;
mod tasks;

use kinhin_domain::{ForgeId, Secret};
use percent_encoding::{AsciiSet, NON_ALPHANUMERIC, utf8_percent_encode};
use reqwest::{Method, Url};
use serde::Deserialize;

use super::GiteaCredentials;
use crate::http::{Authorization, MAX_RESPONSE_BYTES, Services, Transport};
use crate::json::decode;
use crate::{Error, ForgeHttp};

/// The forge the messages name. Forgejo is served by the same client, so they say Gitea for it too, as in Swift.
const FORGE: ForgeId = ForgeId::Gitea;
/// How many entries a page is asked for.
const PAGE_SIZE: usize = 50;

/// What a query value may hold as it is. The rest is encoded, so that a value cannot add a parameter or end the query.
const QUERY_VALUE: &AsciiSet = &NON_ALPHANUMERIC.remove(b'-').remove(b'.').remove(b'_').remove(b'~');
/// What `URLComponents` leaves as it is in a path.
const PATH: &AsciiSet = &QUERY_VALUE
    .remove(b'!')
    .remove(b'$')
    .remove(b'&')
    .remove(b'\'')
    .remove(b'(')
    .remove(b')')
    .remove(b'*')
    .remove(b'+')
    .remove(b',')
    .remove(b'/')
    .remove(b':')
    .remove(b'=')
    .remove(b'@');

/// A client for one account on Gitea or Forgejo.
pub struct GiteaClient {
    credentials: GiteaCredentials,
    actions: String,
    transport: Transport,
}

impl GiteaClient {
    /// A client that sends its requests over `http`.
    ///
    /// # Errors
    /// [`Error::Unauthorized`] when the token cannot be sent, such as when it holds a line break.
    pub fn new(http: ForgeHttp, credentials: GiteaCredentials) -> Result<Self, Error> {
        let token = &credentials.unified.token;
        http.services().redactor.register_secret(token.expose());
        let Some(authorization) = Authorization::gitea_token(token) else {
            return Err(Error::Unauthorized { forge: FORGE });
        };
        Ok(Self {
            actions: credentials.actions_path(),
            credentials,
            transport: Transport::new(http, FORGE, authorization),
        })
    }

    pub(super) const fn credentials(&self) -> &GiteaCredentials {
        &self.credentials
    }

    pub(super) const fn services(&self) -> &Services {
        self.transport.http().services()
    }

    /// Logs a failure that has a fallback.
    pub(super) fn note(&self, text: &str) {
        self.services()
            .log
            .debug(self.credentials.server.forge().as_str(), text);
    }

    /// Makes a token that runners of the scope register with. It also shows whether the account's token has the
    /// permissions kinhin needs: it registers nothing.
    ///
    /// # Errors
    /// [`Error`] when the server gives none.
    pub async fn fetch_registration_token(&self) -> Result<Secret<String>, Error> {
        #[derive(Deserialize)]
        struct Answer {
            token: String,
        }
        let path = format!("{}/runners/registration-token", self.actions);
        // GET is what Gitea up to 1.25 and every Forgejo release answer. Gitea 1.26 answers it with a 404 and accepts only
        // POST. A real 404, such as a wrong scope, fails again on POST with the same error.
        let body = match self.get(&path, None).await {
            Err(Error::NotFound { .. } | Error::Http { status: 405, .. }) => {
                self.send(Method::POST, &path, None, MAX_RESPONSE_BYTES).await
            }
            answer => answer,
        }?;
        let answer: Answer = decode(FORGE, "registration-token", &body)?;
        self.services().redactor.register_registration_secret(&answer.token);
        Ok(Secret::new(answer.token))
    }

    /// The server's release: `1.24.0`, or `15.0.0+gitea-1.22.0` on Forgejo.
    ///
    /// # Errors
    /// [`Error`] when the server does not say.
    pub async fn server_version(&self) -> Result<String, Error> {
        #[derive(Deserialize)]
        struct Answer {
            version: String,
        }
        let body = self.get("/api/v1/version", None).await?;
        let answer: Answer = decode(FORGE, "version", &body)?;
        Ok(answer.version)
    }

    async fn get(&self, path: &str, query: Option<&str>) -> Result<Vec<u8>, Error> {
        self.send(Method::GET, path, query, MAX_RESPONSE_BYTES).await
    }

    /// `path` as it reads, `query` with its values encoded.
    async fn send(&self, method: Method, path: &str, query: Option<&str>, limit: usize) -> Result<Vec<u8>, Error> {
        self.transport.send(method, self.url(path, query), limit).await
    }

    fn url(&self, path: &str, query: Option<&str>) -> Url {
        let mut url = self.credentials.root.clone();
        url.set_path(&utf8_percent_encode(path, PATH).to_string());
        url.set_query(query);
        url
    }
}
