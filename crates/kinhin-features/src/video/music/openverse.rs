//! Searches Openverse, an index of openly licensed audio of Freesound, Wikimedia Commons and others. `OpenverseClient.swift`.
//!
//! Nobody needs an account: 200 searches a day are free. A registered application may ask for more, and signs in for that.

use std::fmt;
use std::time::Duration;

use kinhin_domain::Secret;
use percent_encoding::{NON_ALPHANUMERIC, utf8_percent_encode};
use reqwest::header::{ACCEPT, CONTENT_TYPE, RETRY_AFTER};
use reqwest::redirect::Policy;
use reqwest::{Client, RequestBuilder, Response, Url};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::Value;
use tokio::sync::OnceCell;

use super::download::{body, client, describe};
use super::{MusicError, MusicTrack, Origin};
use crate::address::is_this_machine;

/// Where it is.
const LIBRARY: &str = "https://api.openverse.org/v1/audio/";
/// How long an answer may take.
const ANSWER_TIME: Duration = Duration::from_mins(1);
/// The largest answer that is read, in bytes. A page has about a hundred kilobytes.
const LARGEST_ANSWER: usize = 8 * 1024 * 1024;
const MOST_REDIRECTS: usize = 5;
/// How many results a page has: the most that a stranger may ask for, and more for an application.
const PAGE: &str = "20";
const LARGE_PAGE: &str = "50";

/// An application that is registered at Openverse.
pub struct Application {
    id: String,
    secret: Secret<String>,
}

impl Application {
    /// The one with this id and secret, if there are both.
    #[must_use]
    pub fn new(id: Option<&str>, secret: Option<&str>) -> Option<Self> {
        let [id, secret] = [id, secret].map(|text| text.filter(|text| !text.is_empty()));
        id.zip(secret).map(|(id, secret)| Self {
            id: id.to_owned(),
            secret: Secret::new(secret.to_owned()),
        })
    }
}

/// The music library. It signs in once, so it should not live for long: a command, or one request to the daemon.
pub struct Openverse {
    address: Url,
    /// Where an application gets its token.
    sign_in: Url,
    application: Option<Application>,
    pub(super) user_agent: String,
    client: Client,
    token: OnceCell<Secret<String>>,
}

#[derive(Deserialize)]
struct Page {
    results: Vec<Value>,
}

#[derive(Deserialize)]
struct Entry {
    id: String,
    title: Option<String>,
    creator: Option<String>,
    license: Option<String>,
    license_version: Option<String>,
    license_url: Option<String>,
    source: Option<String>,
    provider: Option<String>,
    foreign_landing_url: Option<String>,
    url: Option<String>,
    filetype: Option<String>,
    /// In milliseconds.
    duration: Option<f64>,
    filesize: Option<u64>,
    attribution: Option<String>,
    mature: Option<bool>,
}

#[derive(Deserialize)]
struct SignedIn {
    access_token: String,
}

#[derive(Deserialize)]
struct Problem {
    detail: String,
}

impl Openverse {
    /// The library for kinhin `version`. `stand_in` is the address of another one on this machine, for a test.
    ///
    /// # Errors
    ///
    /// When there is no library at `stand_in`, or the system's certificates or proxy settings cannot be read.
    pub fn new(stand_in: Option<&str>, application: Option<Application>, version: &str) -> Result<Self, MusicError> {
        let text = stand_in.unwrap_or(LIBRARY);
        let address = Url::parse(text)
            .ok()
            .filter(|url| url.scheme() == "https" || is_this_machine(url));
        let addresses = address.and_then(|mut address| {
            if !address.path().ends_with('/') {
                address.set_path(&format!("{}/", address.path()));
            }
            let sign_in = address.join("../auth_tokens/token/").ok();
            sign_in.map(|sign_in| (address, sign_in))
        });
        let (address, sign_in) = addresses.ok_or_else(|| MusicError::Network(format!("bad search address: {text}")))?;
        let user_agent = format!("kinhin/{version} (+https://github.com/RabinApps/kinhin)");
        let client = client(&user_agent, is_this_machine(&address))
            .timeout(ANSWER_TIME)
            .redirect(redirects())
            .build();
        Ok(Self {
            address,
            sign_in,
            application,
            user_agent,
            client: client.map_err(network)?,
            token: OnceCell::new(),
        })
    }

    /// Its address, when it is one on this machine.
    pub(super) fn stand_in(&self) -> Option<&Url> {
        Some(&self.address).filter(|address| is_this_machine(address))
    }

    /// The `page`th page, from 1, of what matches `query` and has one of these licences. Results that no video can use are
    /// left out. `None` when there are no more pages.
    pub(super) async fn search(
        &self,
        query: &str,
        licenses: &[&str],
        page: usize,
    ) -> Result<Option<Vec<MusicTrack>>, MusicError> {
        let mut url = self.address.clone();
        let size = if self.application.is_some() { LARGE_PAGE } else { PAGE };
        url.query_pairs_mut()
            .append_pair("q", query)
            .append_pair("license", &licenses.join(","))
            .append_pair("page_size", size)
            .append_pair("page", &page.to_string())
            .append_pair("mature", "false");
        let answer = match self.get(url).await {
            Err(MusicError::NotFound(_)) => return Ok(None),
            answer => answer?,
        };
        let page: Page = read(&answer).ok_or_else(|| MusicError::Network("unexpected answer".to_owned()))?;
        if page.results.is_empty() {
            return Ok(None);
        }
        let entries = page
            .results
            .into_iter()
            .filter_map(|entry| Entry::deserialize(entry).ok());
        Ok(Some(entries.filter_map(Entry::track).collect()))
    }

    /// The track with this id.
    pub(super) async fn track(&self, id: &str) -> Result<MusicTrack, MusicError> {
        let missing = || MusicError::NotFound(id.to_owned());
        let place = is_uuid(id).then(|| format!("{id}/"));
        let url = place
            .and_then(|place| self.address.join(&place).ok())
            .ok_or_else(missing)?;
        let answer = self.get(url).await.map_err(|error| match error {
            MusicError::NotFound(_) => missing(),
            error => error,
        })?;
        let entry: Option<Entry> = read(&answer);
        entry.and_then(Entry::track).ok_or_else(missing)
    }

    async fn get(&self, url: Url) -> Result<Vec<u8>, MusicError> {
        let mut request = self.client.get(url).header(ACCEPT, "application/json");
        if let Some(application) = &self.application {
            let token = self.token.get_or_try_init(|| self.sign_in(application)).await?;
            request = request.bearer_auth(token.expose());
        }
        let response = send(request).await?;
        let after = response
            .headers()
            .get(RETRY_AFTER)
            .and_then(|after| after.to_str().ok());
        let after = after.and_then(|after| after.parse().ok());
        match response.status().as_u16() {
            200 => body(response, LARGEST_ANSWER).await.map_err(MusicError::Network),
            404 => Err(MusicError::NotFound(String::new())),
            429 => Err(MusicError::RateLimited(after)),
            status => {
                // What it says about that is worth showing, but it need not say anything.
                let said = body(response, LARGEST_ANSWER).await.unwrap_or_default();
                let problem: Option<Problem> = read(&said);
                let why = problem.map_or_else(|| format!("HTTP {status}"), |problem| problem.detail);
                Err(MusicError::Network(why))
            }
        }
    }

    /// Gets a token, which is good for about twelve hours.
    async fn sign_in(&self, application: &Application) -> Result<Secret<String>, MusicError> {
        let network = |why: &str| MusicError::Network(why.to_owned());
        let encoded = |text: &str| utf8_percent_encode(text, NON_ALPHANUMERIC).to_string();
        let (id, secret) = (encoded(&application.id), encoded(application.secret.expose()));
        let form = format!("grant_type=client_credentials&client_id={id}&client_secret={secret}");
        let request = self.client.post(self.sign_in.clone()).body(form);
        let response = send(request.header(CONTENT_TYPE, "application/x-www-form-urlencoded")).await?;
        let status = response.status().as_u16();
        if matches!(status, 400 | 401 | 403) {
            let names = "KINHIN_OPENVERSE_CLIENT_ID and KINHIN_OPENVERSE_CLIENT_SECRET";
            return Err(network(&format!("Openverse did not accept {names} (HTTP {status})")));
        }
        if status != 200 {
            return Err(network(&format!("HTTP {status} from the Openverse sign-in")));
        }
        let said = body(response, LARGEST_ANSWER).await.map_err(MusicError::Network)?;
        // The answer is not shown: it can have a token in it.
        let signed_in: Option<SignedIn> = read(&said);
        let token = signed_in.map(|signed_in| signed_in.access_token);
        let token = token.filter(|token| !token.is_empty());
        token
            .map(Secret::new)
            .ok_or_else(|| network("unexpected answer from the Openverse sign-in"))
    }
}

impl fmt::Debug for Openverse {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter
            .debug_struct("Openverse")
            .field("address", &self.address.as_str())
            .finish_non_exhaustive()
    }
}

impl Entry {
    /// The track, unless nobody should or can get it.
    fn track(self) -> Option<MusicTrack> {
        let is_named = |text: &String| !text.is_empty();
        let file_url = self.url.filter(is_named)?;
        let license = self.license.filter(is_named)?.to_lowercase();
        (self.mature != Some(true)).then(|| MusicTrack {
            origin: Origin::Openverse,
            id: self.id,
            title: self.title.filter(is_named).unwrap_or_else(|| "Untitled".to_owned()),
            creator: self.creator,
            license,
            license_version: self.license_version,
            license_url: self.license_url,
            source: self.source.or(self.provider).unwrap_or_else(|| "openverse".to_owned()),
            landing_url: self.foreign_landing_url,
            file_url: Some(file_url),
            file_type: self.filetype.map(|kind| kind.to_lowercase()),
            seconds: self.duration.map(|milliseconds| milliseconds / 1000.0),
            file_size: self.filesize,
            attribution: self.attribution,
            summary: None,
        })
    }
}

async fn send(request: RequestBuilder) -> Result<Response, MusicError> {
    request.send().await.map_err(network)
}

fn network(error: reqwest::Error) -> MusicError {
    MusicError::Network(describe(error))
}

fn read<T: DeserializeOwned>(answer: &[u8]) -> Option<T> {
    serde_json::from_slice(answer).ok()
}

/// The library may only send one on within itself: a request can have a secret in it.
fn redirects() -> Policy {
    Policy::custom(|attempt| {
        let is_same = attempt
            .previous()
            .iter()
            .all(|url| url.origin() == attempt.url().origin());
        if is_same && attempt.previous().len() <= MOST_REDIRECTS {
            attempt.follow()
        } else {
            attempt.error("the music library sent it on to another server or too often")
        }
    })
}

/// Whether `text` looks like an id of Openverse.
fn is_uuid(text: &str) -> bool {
    let parts: Vec<_> = text.split('-').collect();
    let is_part = |part: &&str| part.bytes().all(|byte| byte.is_ascii_hexdigit());
    parts.iter().map(|part| part.len()).eq([8, 4, 4, 4, 12]) && parts.iter().all(is_part)
}

#[cfg(test)]
pub(super) mod tests {
    use serde_json::json;
    use wiremock::matchers::{method, path, path_regex, query_param};
    use wiremock::{Mock, MockServer, ResponseTemplate};

    use super::*;

    pub(in crate::video::music) const ID: &str = "2f5d351d-a1de-41d9-ba70-c73ba285c875";

    /// What Openverse says about a track whose file is at `file`.
    pub(in crate::video::music) fn entry(id: &str, title: &str, file: &str) -> Value {
        json!({
            "id": id, "title": title, "creator": "holizna", "license": "CC0", "license_version": "1.0",
            "license_url": "https://creativecommons.org/publicdomain/zero/1.0/", "source": "freesound",
            "foreign_landing_url": "https://freesound.org/s/1", "url": file, "filetype": "MP3", "duration": 40_000,
            "filesize": 2048, "attribution": "\"T\" by holizna.", "mature": false,
        })
    }

    pub(in crate::video::music) fn library(server: &MockServer) -> Openverse {
        Openverse::new(Some(&format!("{}/v1/audio", server.uri())), None, "1.2.3").unwrap()
    }

    fn application() -> Option<Application> {
        Application::new(Some("my id"), Some("s&cret"))
    }

    fn registered(server: &MockServer) -> Openverse {
        let place = format!("{}/v1/audio/", server.uri());
        Openverse::new(Some(&place), application(), "1.2.3").unwrap()
    }

    fn results(entries: &[Value]) -> ResponseTemplate {
        ResponseTemplate::new(200).set_body_json(json!({"results": entries}))
    }

    /// `VideoMusicTests.testSearchAsksForTheRightThingAndDecodesTheAnswer`
    #[tokio::test]
    async fn a_search_finds_what_a_video_can_use() {
        let server = MockServer::start().await;
        let odd = |key: &str, value: Value| {
            let mut entry = entry("x", "T", "https://a.example/a");
            entry[key] = value;
            entry
        };
        let mut plain = entry("2", "", "https://a.example/b");
        for key in ["source", "filetype", "duration"] {
            plain[key] = Value::Null;
        }
        let entries = [
            entry(ID, "Lofi", "https://a.example/a.mp3"),
            odd("url", Value::Null),
            odd("mature", true.into()),
            odd("license", "".into()),
            odd("id", 7.into()),
            plain,
        ];
        Mock::given(path("/v1/audio/"))
            .respond_with(results(&entries))
            .mount(&server)
            .await;
        let found = library(&server).search("lofi & piano", &["cc0", "pdm"], 2).await;
        let found = found.unwrap().unwrap();
        assert_eq!(found.len(), 2);
        assert_eq!((found[0].id.as_str(), found[0].seconds), (ID, Some(40.0)));
        assert_eq!(
            (found[0].license.as_str(), found[0].file_type.as_deref()),
            ("cc0", Some("mp3"))
        );
        assert_eq!(
            (found[1].title.as_str(), found[1].source.as_str()),
            ("Untitled", "openverse")
        );
        let request = &server.received_requests().await.unwrap()[0];
        assert_eq!(
            request.url.query().unwrap(),
            "q=lofi+%26+piano&license=cc0%2Cpdm&page_size=20&page=2&mature=false"
        );
        let agent = "kinhin/1.2.3 (+https://github.com/RabinApps/kinhin)";
        assert_eq!(request.headers["user-agent"], agent);
        assert!(!request.headers.contains_key("authorization"));
    }

    /// `VideoMusicTests.testErrorsAreExplained`
    #[tokio::test]
    async fn an_answer_that_is_none_is_explained() {
        for (answer, expected) in [
            (ResponseTemplate::new(404), Ok(None)),
            (results(&[]), Ok(None)),
            (
                ResponseTemplate::new(429).insert_header("Retry-After", "30"),
                Err(MusicError::RateLimited(Some(30))),
            ),
            (ResponseTemplate::new(429), Err(MusicError::RateLimited(None))),
            (
                ResponseTemplate::new(401).set_body_json(json!({"detail": "page_size may not exceed 20"})),
                Err(MusicError::Network("page_size may not exceed 20".to_owned())),
            ),
            (
                ResponseTemplate::new(500),
                Err(MusicError::Network("HTTP 500".to_owned())),
            ),
            (
                ResponseTemplate::new(200).set_body_string("<html>"),
                Err(MusicError::Network("unexpected answer".to_owned())),
            ),
        ] {
            let server = MockServer::start().await;
            Mock::given(method("GET")).respond_with(answer).mount(&server).await;
            assert_eq!(library(&server).search("x", &["cc0"], 1).await, expected);
        }
        let gone = Openverse::new(Some("http://127.0.0.1:1/v1/audio/"), None, "1").unwrap();
        let unreachable = gone.search("x", &["cc0"], 1).await.unwrap_err().to_string();
        assert!(
            unreachable.starts_with("could not reach the music library: "),
            "{unreachable}"
        );
        assert!(!unreachable.contains("/v1/audio"), "{unreachable}");
    }

    /// `VideoMusicTests.testDetailNeedsAnIdThatLooksLikeOne`
    #[tokio::test]
    async fn a_track_is_found_by_its_id() {
        let server = MockServer::start().await;
        let track = ResponseTemplate::new(200).set_body_json(entry(ID, "Lofi", "https://a.example/a.mp3"));
        Mock::given(path(format!("/v1/audio/{ID}/")))
            .respond_with(track)
            .mount(&server)
            .await;
        let odd = "00000000-0000-0000-0000-00000000000";
        let nothing = ResponseTemplate::new(200).set_body_json(json!({"id": "x"}));
        Mock::given(path(format!("/v1/audio/{odd}1/")))
            .respond_with(nothing)
            .mount(&server)
            .await;
        let down = ResponseTemplate::new(503);
        Mock::given(path(format!("/v1/audio/{odd}2/")))
            .respond_with(down)
            .mount(&server)
            .await;
        let library = library(&server);
        assert_eq!(library.track(ID).await.unwrap().title, "Lofi");
        for id in [
            "../../etc",
            "x",
            odd,
            &format!("{odd}1"),
            &format!("{odd}3"),
            &format!("{odd}g"),
        ] {
            assert_eq!(library.track(id).await, Err(MusicError::NotFound(id.to_owned())));
        }
        let refused = library.track(&format!("{odd}2")).await;
        assert_eq!(refused, Err(MusicError::Network("HTTP 503".to_owned())));
    }

    /// `VideoMusicTests.testAMalformedEndpointIsAnErrorNotACrash`
    #[test]
    fn only_a_server_on_this_machine_stands_in_for_the_library() {
        for address in ["http://[::1", "http://a.example/v1/audio/", "file:///x"] {
            let refused = Openverse::new(Some(address), None, "1").unwrap_err();
            assert_eq!(refused, MusicError::Network(format!("bad search address: {address}")));
        }
        // A name for the browser that no header can have.
        assert!(Openverse::new(None, None, "1\n").is_err());
        let real = Openverse::new(None, application(), "1").unwrap();
        assert_eq!(real.stand_in(), None);
        assert_eq!(
            format!("{real:?}"),
            format!("Openverse {{ address: \"{LIBRARY}\", .. }}")
        );
        for (id, secret) in [(None, None), (Some("a"), None), (Some(""), Some("b"))] {
            assert!(Application::new(id, secret).is_none());
        }
    }

    /// `VideoMusicTests.testARegisteredClientSignsInOnceAndSendsTheTokenWithBiggerPages`
    #[tokio::test]
    async fn an_application_signs_in_once_and_gets_larger_pages() {
        let server = MockServer::start().await;
        let token = ResponseTemplate::new(200).set_body_json(json!({"access_token": "tok", "expires_in": 9}));
        Mock::given(method("POST"))
            .and(path("/v1/auth_tokens/token/"))
            .respond_with(token)
            .expect(1)
            .mount(&server)
            .await;
        Mock::given(query_param("page_size", "50"))
            .respond_with(results(&[]))
            .expect(2)
            .mount(&server)
            .await;
        let library = registered(&server);
        for page in [1, 2] {
            assert_eq!(library.search("x", &["cc0"], page).await, Ok(None));
        }
        let requests = server.received_requests().await.unwrap();
        let form = String::from_utf8_lossy(&requests[0].body);
        assert_eq!(
            form,
            "grant_type=client_credentials&client_id=my%20id&client_secret=s%26cret"
        );
        assert!(
            requests[1..]
                .iter()
                .all(|request| request.headers["authorization"] == "Bearer tok")
        );
    }

    /// `VideoMusicTests.testRefusedCredentialsAreNamed`
    #[tokio::test]
    async fn an_application_that_cannot_sign_in_says_why() {
        for (answer, expected) in [
            (
                ResponseTemplate::new(401),
                "Openverse did not accept KINHIN_OPENVERSE_CLIENT_ID and ",
            ),
            (ResponseTemplate::new(500), "HTTP 500 from the Openverse sign-in"),
            (
                ResponseTemplate::new(200).set_body_json(json!({"access_token": ""})),
                "unexpected answer from the Openverse sign-in",
            ),
            (
                ResponseTemplate::new(200).set_body_bytes(vec![b' '; LARGEST_ANSWER + 1]),
                "it is larger than 8 MB",
            ),
            // The secret must not go to another server.
            (
                ResponseTemplate::new(307).insert_header("Location", "http://127.0.0.1:1/"),
                "error following redirect: the music library sent it on to another server",
            ),
        ] {
            let server = MockServer::start().await;
            Mock::given(method("POST")).respond_with(answer).mount(&server).await;
            let refused = registered(&server).search("x", &["cc0"], 1).await.unwrap_err();
            let why = refused.to_string();
            assert!(why.contains(expected), "{why}");
        }
    }

    #[tokio::test]
    async fn the_library_may_send_one_on_within_itself() {
        let server = MockServer::start().await;
        let on = ResponseTemplate::new(301).insert_header("Location", "/v2/");
        Mock::given(path_regex("^/v1/")).respond_with(on).mount(&server).await;
        Mock::given(path("/v2/"))
            .respond_with(results(&[]))
            .mount(&server)
            .await;
        assert_eq!(library(&server).search("x", &["cc0"], 1).await, Ok(None));
    }
}
