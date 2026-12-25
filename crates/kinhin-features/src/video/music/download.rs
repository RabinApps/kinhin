//! Requests with bounds: how long an answer may take, how large it may be, and where it may come from.

use std::error::Error as StdError;
use std::iter::successors;
use std::time::Duration;

use reqwest::header::LOCATION;
use reqwest::redirect::Policy;
use reqwest::{Client, ClientBuilder, Response, Url};

use super::MusicError;
use super::address::{Lookup, Server, server_of};

/// How long a server may stay silent.
const IDLE_TIME: Duration = Duration::from_secs(20);
/// How long a track may take in all.
const TRACK_TIME: Duration = Duration::from_mins(5);
/// How often a server may send one on to another.
const MOST_REDIRECTS: usize = 5;
/// A few minutes of music fit in, and a wrong link cannot fill a disk.
pub(super) const LARGEST_TRACK: usize = 50 * 1024 * 1024;

/// What every request here has in common.
pub(super) fn client(user_agent: &str, is_here: bool) -> ClientBuilder {
    let builder = Client::builder()
        .user_agent(user_agent)
        // Another crate turns HTTP/2 on, for telemetry.
        .http1_only()
        .referer(false)
        .read_timeout(IDLE_TIME);
    // A proxy does not reach this machine.
    if is_here { builder.no_proxy() } else { builder }
}

/// Gets the file at `url`. Each server on the way is looked at before it is asked, and asked at the addresses that were
/// looked at.
pub(super) async fn track_file(
    url: &str,
    stand_in: Option<&Url>,
    user_agent: &str,
    lookup: &dyn Lookup,
) -> Result<Vec<u8>, MusicError> {
    let mut url = Url::parse(url).map_err(|_| refused("its link is not https"))?;
    for _ in 0..=MOST_REDIRECTS {
        let server = server_of(&url, stand_in, lookup).await;
        let server = server.map_err(MusicError::DownloadRefused)?;
        let response = ask(&url, &server, user_agent).await?;
        if response.status().is_redirection() {
            let next = response.headers().get(LOCATION).and_then(|next| next.to_str().ok());
            let next = next.and_then(|next| url.join(next).ok());
            url = next.ok_or_else(|| refused("the server sent it on to nowhere"))?;
            continue;
        }
        if response.status().as_u16() != 200 {
            let status = response.status().as_u16();
            return Err(MusicError::DownloadRefused(format!("the server answered {status}")));
        }
        let file = body(response, LARGEST_TRACK)
            .await
            .map_err(MusicError::DownloadRefused)?;
        return if file.is_empty() {
            Err(refused("the file is empty"))
        } else {
            Ok(file)
        };
    }
    Err(refused("the servers sent it on too often"))
}

async fn ask(url: &Url, server: &Server, user_agent: &str) -> Result<Response, MusicError> {
    let client = client(user_agent, *server == Server::StandIn)
        .timeout(TRACK_TIME)
        .redirect(Policy::none());
    let client = match server {
        Server::StandIn => client,
        // Another look at the name could find another address.
        Server::Public(host, addresses) => client.resolve_to_addrs(host, addresses),
    };
    let answer = match client.build() {
        Ok(client) => client.get(url.clone()).send().await,
        Err(error) => Err(error),
    };
    answer.map_err(|error| MusicError::DownloadRefused(describe(error)))
}

/// The body of an answer with at most `limit` bytes, whatever the server announced.
pub(super) async fn body(mut response: Response, limit: usize) -> Result<Vec<u8>, String> {
    let announced = response.content_length().and_then(|size| usize::try_from(size).ok());
    let mut body = Vec::new();
    let mut is_too_large = announced.is_some_and(|size| size > limit);
    while !is_too_large && let Some(chunk) = response.chunk().await.map_err(describe)? {
        body.extend_from_slice(&chunk);
        is_too_large = body.len() > limit;
    }
    if is_too_large {
        return Err(format!("it is larger than {} MB", limit / (1024 * 1024)));
    }
    Ok(body)
}

/// With all its causes: `reqwest` itself says only that sending failed. Without the address, which can hold a key.
pub(super) fn describe(error: reqwest::Error) -> String {
    let error = error.without_url();
    let first: &(dyn StdError + 'static) = &error;
    let chain = successors(Some(first), |error| (*error).source());
    chain.map(ToString::to_string).collect::<Vec<_>>().join(": ")
}

fn refused(why: &str) -> MusicError {
    MusicError::DownloadRefused(why.to_owned())
}

#[cfg(test)]
mod tests {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;
    use wiremock::matchers::path;
    use wiremock::{Mock, MockServer, ResponseTemplate};

    use super::super::address::tests::Names;
    use super::*;

    async fn get(server: &MockServer, link: &str) -> Result<Vec<u8>, String> {
        let stand_in = Url::parse(&server.uri()).unwrap();
        let link = if link.starts_with('/') {
            format!("{}{link}", server.uri())
        } else {
            link.to_owned()
        };
        let file = track_file(&link, Some(&stand_in), "kinhin/1", &Names(&[])).await;
        file.map_err(|error| error.to_string())
    }

    async fn serve(server: &MockServer, at: &str, answer: ResponseTemplate) {
        Mock::given(path(at)).respond_with(answer).mount(server).await;
    }

    fn sent_on(to: &str) -> ResponseTemplate {
        ResponseTemplate::new(302).insert_header("Location", to)
    }

    #[tokio::test]
    async fn a_file_comes_from_where_its_server_sends_one() {
        let server = MockServer::start().await;
        serve(&server, "/a", sent_on("/b")).await;
        serve(&server, "/b", ResponseTemplate::new(200).set_body_bytes([7; 9])).await;
        assert_eq!(get(&server, "/a").await, Ok(vec![7; 9]));
        let requests = server.received_requests().await.unwrap();
        assert!(
            requests
                .iter()
                .all(|request| request.headers["user-agent"] == "kinhin/1")
        );
    }

    /// `VideoMusicTests.testRedirectsMustStayOnHTTPS`
    #[tokio::test]
    async fn a_file_from_anywhere_else_is_refused() {
        let server = MockServer::start().await;
        serve(&server, "/empty", ResponseTemplate::new(200)).await;
        serve(&server, "/again", sent_on("/again")).await;
        serve(&server, "/nowhere", ResponseTemplate::new(302)).await;
        serve(&server, "/plain", sent_on("http://a.example/x")).await;
        serve(&server, "/router", sent_on("https://192.168.1.1/x")).await;
        let start = "did not download the track: ";
        for (link, why) in [
            ("/missing", "the server answered 404"),
            ("/empty", "the file is empty"),
            ("/again", "the servers sent it on too often"),
            ("/nowhere", "the server sent it on to nowhere"),
            ("/plain", "its link is not https"),
            ("/router", "its link leads to this machine or its network"),
            ("no link", "its link is not https"),
        ] {
            assert_eq!(get(&server, link).await, Err(format!("{start}{why}")));
        }
        assert!(get(&server, "https://kinhin.invalid/x").await.is_err());
        // A name for the browser that no header can have.
        let link = Url::parse(&server.uri()).unwrap();
        assert!(
            track_file(link.as_str(), Some(&link), "a\n", &Names(&[]))
                .await
                .is_err()
        );
    }

    #[tokio::test]
    async fn an_answer_that_is_too_large_is_not_kept() {
        let server = MockServer::start().await;
        serve(&server, "/a", ResponseTemplate::new(200).set_body_bytes([7; 9])).await;
        let ask = || async {
            let client = client("kinhin/1", true).build().unwrap();
            client.get(format!("{}/a", server.uri())).send().await.unwrap()
        };
        assert_eq!(body(ask().await, 9).await.unwrap().len(), 9);
        assert_eq!(body(ask().await, 8).await, Err("it is larger than 0 MB".to_owned()));
    }

    #[tokio::test]
    async fn a_track_that_is_too_large_is_refused_at_once() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let link = Url::parse(&format!("http://{}/", listener.local_addr().unwrap())).unwrap();
        let names = Names(&[]);
        let asking = track_file(link.as_str(), Some(&link), "kinhin/1", &names);
        let head = "Content-Length: 99999999";
        let (refused, ()) = tokio::join!(asking, answer(&listener, head));
        let refused = refused.unwrap_err().to_string();
        assert_eq!(refused, "did not download the track: it is larger than 50 MB");
    }

    /// Answers one request with this line in the head, and too short a body.
    async fn answer(listener: &TcpListener, head: &str) {
        let (mut stream, _) = listener.accept().await.unwrap();
        let mut asked = [0; 4096];
        assert!(stream.read(&mut asked).await.unwrap() > 0);
        let answer = format!("HTTP/1.1 200 OK\r\n{head}\r\n\r\nmore than four");
        stream.write_all(answer.as_bytes()).await.unwrap();
        stream.shutdown().await.unwrap();
    }

    #[tokio::test]
    async fn an_answer_that_breaks_off_or_never_said_its_size_has_a_limit_too() {
        for (head, expected) in [
            ("Content-Length: 99", None),
            ("Connection: close", Some("it is larger than 0 MB")),
        ] {
            let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
            let link = format!("http://{}/", listener.local_addr().unwrap());
            let asking = async {
                let client = client("kinhin/1", true).build().unwrap();
                let response = client.get(link).send().await.unwrap();
                body(response, if expected.is_some() { 4 } else { 1000 })
                    .await
                    .unwrap_err()
            };
            let (why, ()) = tokio::join!(asking, answer(&listener, head));
            assert!(expected.is_none_or(|expected| expected == why), "{why}");
        }
    }
}
