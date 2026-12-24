//! The script that registers the runners. Its text is tested in `kinhin-bootstrap`.

use std::collections::BTreeMap;

use kinhin_domain::{Forge, HostOs, IsolationMode, RegistrationRequest, RepoRoute, Runtime, RuntimeError, Secret};
use kinhin_runtimes::Error;
use kinhin_testkit::forge::FakeForge;

use crate::{Bench, id, provider, route};

async fn script(forge: &dyn Forge, route: &RepoRoute) -> Result<Secret<String>, RuntimeError> {
    let bench = Bench::new(HostOs::Linux);
    let request = RegistrationRequest {
        forge,
        token: &Secret::new("GT".to_owned()),
        runner_tokens: &BTreeMap::new(),
        instance: &id("kinhin-1"),
        runner_count: 1,
        route,
        labels: None,
    };
    bench.runtime().registration_script(request).await
}

// DockerRuntimeTests.testRegistrationScriptUsesLinuxFlavors
#[tokio::test]
async fn it_is_the_one_for_a_linux_container() {
    let script = script(&FakeForge::gitea(), &route(IsolationMode::Shared))
        .await
        .unwrap();
    let text = script.expose();
    assert!(
        text.contains("/opt/gitea-runner/gitea-runner\" register --no-interactive"),
        "{text}"
    );
    assert!(text.contains("--instance 'https://gitea.example.com'"), "{text}");
}

#[tokio::test]
async fn what_cannot_be_registered_is_refused() {
    let plain = route(IsolationMode::Shared);
    let gitea = FakeForge::gitea();
    let outside = RepoRoute {
        outside_runner: true,
        ..plain.clone()
    };
    let error = script(&gitea, &outside).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "kinhin-1 keeps its runner outside the VM: it needs the credential of one runner"
    );
    let cached = RepoRoute {
        cache_mount: true,
        ..plain.clone()
    };
    let error = script(&gitea, &cached).await.unwrap_err();
    assert!(matches!(provider(&error), Error::CacheUnsupported(_)));
    // No token was made for its runner.
    let error = script(&FakeForge::gitlab(), &plain).await.unwrap_err();
    assert!(
        error.to_string().contains("no GitLab runner token for kinhin-1"),
        "{error}"
    );
}
