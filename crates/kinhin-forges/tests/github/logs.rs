//! The log of a job, which is on another server.

use kinhin_domain::{Forge as _, PipelineJob, PipelineLogScope, PipelineStep, PipelineStepState, Timestamp};
use reqwest::header::HeaderValue;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::support::{Rig, requests};
use crate::{Connected, TOKEN, settings, web};

const LOG_PATH: &str = "/api/v3/repos/acme/web/actions/jobs/7/logs";
const LOG: &str = "2026-12-24T12:00:01.5000000Z set up\n2026-12-24T12:00:03.0000000Z \u{1b}[32mbuilt\u{1b}[0m\n";

/// Why there is no log, or its text.
async fn read(answer: ResponseTemplate, job: &PipelineJob) -> Result<Option<String>, String> {
    let server = MockServer::start().await;
    Mock::given(path(LOG_PATH)).respond_with(answer).mount(&server).await;
    let forge = kinhin_forges::github::GitHubForge::new(Rig::new().client("acme/web", &server.uri()), settings());
    let log = forge.pipeline_log(job, None).await;
    log.map(|log| log.map(|log| log.text))
        .map_err(|error| error.to_string())
}

fn step(name: &str, time: &str) -> PipelineStep {
    PipelineStep {
        started_at: Timestamp::parse_iso8601(time).map(Into::into),
        ..PipelineStep::new(name, PipelineStepState::Running)
    }
}

fn job(place: Option<&str>) -> PipelineJob {
    PipelineJob {
        log_ref: place.map(str::to_owned),
        steps: vec![step("one", "2026-12-24T12:00:01Z"), step("two", "2026-12-24T12:00:03Z")],
        ..PipelineJob::new("7", "build", PipelineStepState::Running)
    }
}

// GitHubClientTests, jobLog: the signed address is asked without the token
#[tokio::test]
async fn a_log_is_read_from_its_signed_address_without_the_token() {
    let blobs = MockServer::start().await;
    Mock::given(path("/blob"))
        .respond_with(ResponseTemplate::new(200).set_body_string(LOG))
        .mount(&blobs)
        .await;
    let github = MockServer::start().await;
    let location = format!("{}/blob?sig=secret", blobs.uri());
    Mock::given(path(LOG_PATH))
        .respond_with(ResponseTemplate::new(302).insert_header("location", location))
        .mount(&github)
        .await;
    let rig = Rig::new();
    let forge = kinhin_forges::github::GitHubForge::new(rig.client("acme/web", &github.uri()), settings());
    let job = job(Some("acme/web|7"));
    let whole = forge.pipeline_log(&job, None).await.unwrap().unwrap();
    assert_eq!(whole.scope, PipelineLogScope::Job);
    assert_eq!(
        whole.text,
        "2026-12-24T12:00:01.5000000Z set up\n2026-12-24T12:00:03.0000000Z built\n"
    );
    let second = forge.pipeline_log(&job, job.steps.get(1)).await.unwrap().unwrap();
    assert_eq!(second.scope, PipelineLogScope::Step);
    assert_eq!(second.text, "2026-12-24T12:00:03.0000000Z built\n");
    let unknown = step("three", "2026-12-24T12:00:03Z");
    assert_eq!(forge.pipeline_log(&job, Some(&unknown)).await.unwrap(), None);

    assert_eq!(requests(&blobs).await[0], "GET /blob?sig=secret");
    let blob = &blobs.received_requests().await.unwrap()[0];
    assert!(!blob.headers.contains_key("authorization"));
    assert!(!format!("{:?}", blob.headers).contains(TOKEN));
    assert_eq!(rig.log(), [""; 0], "the redirect is expected");
}

// GitHubClientTests, jobLog: the answers
#[tokio::test]
async fn each_answer_for_a_log_is_told_apart() {
    let blobs = MockServer::start().await;
    for (status, name) in [(404, "/new"), (410, "/old"), (403, "/refused")] {
        Mock::given(path(name))
            .respond_with(ResponseTemplate::new(status).set_body_string("<Error/>"))
            .mount(&blobs)
            .await;
    }
    let to = |location: &str| ResponseTemplate::new(302).insert_header("location", location);
    let at = |name: &str| to(&format!("{}{name}", blobs.uri()));
    let no_address = Err("GitHub HTTP 302: log redirect without an https location".to_owned());
    for (answer, expected) in [
        (
            ResponseTemplate::new(200).set_body_string("log"),
            Ok(Some("log".to_owned())),
        ),
        (ResponseTemplate::new(404), Ok(None)),
        (ResponseTemplate::new(410), Ok(None)),
        (
            ResponseTemplate::new(500).set_body_string("oops"),
            Err("GitHub HTTP 500: oops".to_owned()),
        ),
        (at("/new"), Ok(None)),
        (at("/old"), Ok(None)),
        (at("/refused"), Err("GitHub HTTP 403: log download failed".to_owned())),
        (ResponseTemplate::new(302), no_address.clone()),
        (to("/relative"), no_address.clone()),
        (to("ftp://host/log"), no_address.clone()),
        (
            ResponseTemplate::new(302).insert_header("location", HeaderValue::from_bytes(b"https://\xfc").unwrap()),
            no_address,
        ),
    ] {
        assert_eq!(read(answer, &job(Some("acme/web|7"))).await, expected);
    }
    let error = read(ResponseTemplate::new(200), &job(Some("acme/../x|7"))).await;
    assert_eq!(error, Err("GitHub HTTP 0: invalid repository acme/../x".to_owned()));
}

#[tokio::test]
async fn a_job_that_names_no_log_has_none() {
    let connected = Connected::repository(&[]).await;
    for place in [None, Some("acme/web"), Some("acme/web|x")] {
        assert_eq!(connected.forge.pipeline_log(&job(place), None).await.unwrap(), None);
    }
    assert_eq!(connected.requests().await, [""; 0]);
    assert_eq!(
        connected
            .forge
            .pipeline_log(&job(Some("acme/web|7")), None)
            .await
            .unwrap(),
        None
    );
    assert_eq!(connected.requests().await, [web("/actions/jobs/7/logs")]);
}

#[tokio::test]
async fn a_server_that_is_not_there_is_a_network_error() {
    // Nothing listens on port 1. First the server with the log is missing, then GitHub itself.
    let answer = ResponseTemplate::new(302).insert_header("location", "http://127.0.0.1:1/blob?sig=secret");
    let error = read(answer, &job(Some("acme/web|7"))).await.unwrap_err();
    assert!(
        error.starts_with("GitHub did not answer: ") && !error.contains("secret"),
        "{error}"
    );
    let forge =
        kinhin_forges::github::GitHubForge::new(Rig::new().client("acme/web", "http://127.0.0.1:1"), settings());
    let error = forge.pipeline_log(&job(Some("acme/web|7")), None).await.unwrap_err();
    assert!(error.to_string().starts_with("GitHub did not answer: "), "{error}");
}
