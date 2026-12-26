//! `ImageUpdateCheckerTests`, `RegistryDigestResolverTests` and `ImageBuildServiceUpdateTests` in Swift.

use kinhin_config::Image;
use kinhin_domain::{DockerPlatform, ToolchainsConfig};
use kinhin_images::{BaseImage, Candidate, DockerBake, ImageError, ImageUpdates, Registry, UpdateStatus};
use tokio_util::sync::CancellationToken;
use wiremock::matchers::{header, method, path, query_param};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::{Bench, bake, docker, gitea};

const DIGEST: &str = "Docker-Content-Digest";

/// A registry that lets everyone read.
pub async fn registry() -> MockServer {
    let server = MockServer::start().await;
    let token = ResponseTemplate::new(200).set_body_string(r#"{"token":"t0k"}"#);
    Mock::given(path("/token"))
        .and(query_param("scope", "repository:me/base:pull"))
        .respond_with(token)
        .mount(&server)
        .await;
    server
}

pub fn reference(server: &MockServer) -> String {
    format!("{}/me/base:24", server.address())
}

/// The next answer for the image.
pub async fn serve(server: &MockServer, answer: ResponseTemplate) {
    Mock::given(method("HEAD"))
        .and(path("/v2/me/base/manifests/24"))
        .and(header("Authorization", "Bearer t0k"))
        .respond_with(answer)
        .up_to_n_times(1)
        .mount(server)
        .await;
}

pub fn version(digest: &str) -> ResponseTemplate {
    ResponseTemplate::new(200).insert_header(DIGEST, digest)
}

#[tokio::test]
async fn a_check_compares_with_the_version_from_before() {
    let server = registry().await;
    let bench = Bench::new();
    let updates = ImageUpdates::new(bench.baked.clone(), Registry);
    let candidate = Candidate {
        image: "docker:ci".to_owned(),
        reference: reference(&server),
    };
    for (served, expected) in [
        (
            "sha256:aa",
            UpdateStatus::BaselineRecorded {
                digest: "sha256:aa".to_owned(),
            },
        ),
        (
            "sha256:aa",
            UpdateStatus::UpToDate {
                digest: "sha256:aa".to_owned(),
            },
        ),
        (
            "sha256:bb",
            UpdateStatus::UpdateAvailable {
                baked: "sha256:aa".to_owned(),
                latest: "sha256:bb".to_owned(),
            },
        ),
    ] {
        serve(&server, version(served)).await;
        assert_eq!(updates.check(&candidate).await, expected);
    }
    // What is in the image is not up to a check.
    let toolchains = Some(ToolchainsConfig {
        specs: Some(vec!["go".to_owned()]),
        ..ToolchainsConfig::default()
    });
    let base = BaseImage::choose(&[Some(&candidate.reference)]);
    let order = DockerBake {
        base,
        toolchains,
        ..bake()
    };
    bench
        .images
        .prepare(&order, &gitea(), &CancellationToken::new())
        .await
        .unwrap();
    serve(&server, version("sha256:cc")).await;
    updates.check(&candidate).await;
    let record = bench.baked.of("docker:ci").await.unwrap();
    assert_eq!(
        (record.digests, record.toolchains),
        (vec!["sha256:cc".to_owned()], Some(vec!["go".to_owned()]))
    );

    // Another base than the one in the record.
    let other = Candidate {
        reference: format!("{}?", candidate.reference),
        ..candidate.clone()
    };
    assert!(matches!(updates.check(&other).await, UpdateStatus::CheckFailed(_)));

    serve(&server, ResponseTemplate::new(401)).await;
    let host = server.address();
    let text = format!(
        "'{host}/me/base:24' is not a public image on {host}, so kinhin cannot follow it (a locally built image has \
         no registry)"
    );
    assert_eq!(updates.check(&candidate).await, UpdateStatus::NotTracked(text));
}

#[tokio::test]
async fn an_answer_without_a_digest_is_a_failure() {
    let server = registry().await;
    let name = reference(&server);
    let missing = "registry did not report a Docker-Content-Digest header";
    for (answer, expected) in [
        (ResponseTemplate::new(200), missing),
        (version("md5:aa"), missing),
        (version("sha256:"), missing),
        (version("sha256:aa --privileged"), missing),
        (ResponseTemplate::new(404), "registry answered HTTP 404"),
        (
            ResponseTemplate::new(302).insert_header("Location", "http://127.0.0.1:1/"),
            "registry unreachable: ",
        ),
    ] {
        serve(&server, answer).await;
        let error = Registry.digest(&name).await.unwrap_err().to_string();
        let start = format!("runner release feed '{name}' returned an unusable payload: {expected}");
        assert!(error.starts_with(&start), "{error}");
    }
}

#[tokio::test]
async fn a_registry_that_lets_nobody_in_is_a_failure() {
    for (answer, expected) in [
        (ResponseTemplate::new(500), "token endpoint answered HTTP 500"),
        (ResponseTemplate::new(200), "token endpoint returned no token"),
        (
            ResponseTemplate::new(200).set_body_string(r#"{"token":""}"#),
            "token endpoint returned no token",
        ),
        (
            ResponseTemplate::new(200).set_body_string(r#"{"token":"a\nb"}"#),
            "token endpoint returned no token",
        ),
    ] {
        let server = MockServer::start().await;
        Mock::given(path("/token")).respond_with(answer).mount(&server).await;
        let error = Registry.digest(&reference(&server)).await.unwrap_err().to_string();
        assert!(error.ends_with(expected), "{error}");
    }
    let error = Registry.digest("ubuntu@sha256:aa").await.unwrap_err().to_string();
    assert!(error.ends_with("already digest-pinned — there is nothing to resolve"));
    let error = Registry.digest("localhost:no/me/base").await.unwrap_err().to_string();
    assert!(error.contains("token endpoint unreachable: "), "{error}");
    let error = Registry.digest("localhost:1/me/base").await.unwrap_err().to_string();
    assert!(error.contains("token endpoint unreachable: "), "{error}");
}

#[tokio::test]
async fn an_update_starts_from_the_version_of_the_registry() {
    let server = registry().await;
    let bench = Bench::new();
    let order = DockerBake {
        base: BaseImage {
            reference: reference(&server),
            digest: None,
        },
        ..bake()
    };
    serve(&server, version("sha256:cc")).await;
    let cancel = CancellationToken::new();
    bench
        .images
        .update(order.clone(), Registry, &gitea(), &cancel)
        .await
        .unwrap();
    let started = &bench.docker.calls()[0].line;
    assert!(
        started.contains(&format!(" {}@sha256:cc /bin/sh -c ", order.base.reference)),
        "{started}"
    );
    assert_eq!(bench.baked.of("docker:ci").await.unwrap().digests, ["sha256:cc"]);

    // The registry has no answer any more.
    let error = bench
        .images
        .update(order.clone(), Registry, &gitea(), &cancel)
        .await
        .unwrap_err();
    assert!(matches!(error, ImageError::MalformedFeed { .. }));
    cancel.cancel();
    let error = bench
        .images
        .update(order, Registry, &gitea(), &cancel)
        .await
        .unwrap_err();
    assert!(error.is_cancelled());
    assert_eq!(bench.docker.count("run"), 1);
}

#[test]
fn an_image_that_is_fixed_or_made_from_a_vm_is_no_candidate() {
    let candidate = Candidate::docker(&docker(None)).unwrap();
    assert_eq!(
        (candidate.image.as_str(), candidate.reference.as_str()),
        ("docker:ci", "ubuntu:24.04")
    );
    assert_eq!(Candidate::docker(&docker(Some("ubuntu@sha256:aa"))), None);
    // One of Microsoft's is used as it is.
    let microsoft = "mcr.microsoft.com/windows/servercore:ltsc2022";
    for (image, reference) in [("ci", Some(microsoft)), (microsoft, None)] {
        let windows = kinhin_config::Docker {
            image: image.to_owned(),
            platform: DockerPlatform::WindowsAmd64,
            ..docker(None)
        };
        let followed = Candidate::docker(&windows).map(|candidate| candidate.reference);
        assert_eq!(followed.as_deref(), reference);
    }
    let image = |base: Option<&str>| {
        Candidate::tart(&Image {
            name: "ci".to_owned(),
            base_image: base.map(str::to_owned),
            ..Image::default()
        })
    };
    let candidate = image(Some("debian")).unwrap();
    assert_eq!(
        (candidate.image.as_str(), candidate.reference.as_str()),
        ("ci", "ghcr.io/cirruslabs/debian:latest")
    );
    assert_eq!(image(Some("ghcr.io/x/base@sha256:aa")), None);
    assert_eq!(image(Some("a-vm-of-mine")), None);
}
