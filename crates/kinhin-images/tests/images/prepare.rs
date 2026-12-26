//! `DockerImagePreparerTests`, `LinuxImageBakerTests` and `RunnerVersionsTests` in Swift.

use std::collections::BTreeSet;
use std::fs;
use std::io::{Read as _, Write as _};
use std::net::TcpListener;
use std::thread;
use std::time::Duration;

use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use kinhin_core::command::TIMED_OUT;
use kinhin_core::host::ARCH;
use kinhin_core::os::SystemOs;
use kinhin_domain::{CategorizedError, DockerPlatform, ErrorCategory, ForgeId, LinuxPlatform, ToolchainsConfig};
use kinhin_images::{BaseImage, DockerBake, ImageError, find_script};
use kinhin_testkit::command::Reply;
use tokio_util::sync::CancellationToken;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::{Bench, bake, docker, gitea};

const RUN_SCRIPT: &str = r#"eval "$(cat)""#;
const APT: &str = "command -v apt-get";
const ID: &str = "{{.Id}}";
const REPLACED: &str = "{{len .RepoTags}} {{json .Config.Cmd}}";
const WINDOWS_IDLE: &str =
    r#"["powershell","-NoLogo","-NoProfile","-Command","while ($true) { Start-Sleep -Seconds 3600 }"]"#;
const IDLE: &str = r#"["/bin/sh","-c","while true; do sleep 3600; done"]"#;

async fn prepare(bench: &Bench, bake: &DockerBake) -> Result<(), ImageError> {
    bench.images.prepare(bake, &gitea(), &CancellationToken::new()).await
}

/// The error of a bake that failed. Its container is gone, and the image from before still has its name.
async fn failure(bench: &Bench, bake: &DockerBake) -> String {
    let error = prepare(bench, bake).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert_eq!(bench.docker.count("rm --force --volumes kinhin-prepare-tmp-"), 1);
    assert!(bench.baked.all().await.is_empty());
    error.to_string()
}

#[tokio::test]
async fn an_image_is_made_in_a_scratch_container() {
    let bench = Bench::new();
    let digest = format!("sha256:{}", "a".repeat(64));
    bench.docker.on(
        "{{json .RepoDigests}}",
        [Reply::says(format!(r#"["ubuntu@{digest}"]"#))],
    );
    prepare(&bench, &bake()).await.unwrap();

    let lines: Vec<String> = bench.docker.calls().into_iter().map(|call| call.line).collect();
    let scratch = lines[0]
        .split(' ')
        .find(|word| word.starts_with("kinhin-prepare-tmp-"))
        .unwrap();
    assert_eq!(
        lines,
        [
            format!(
                "run --detach --rm --platform linux/amd64 --mount type=volume,target=/var/kinhin-cache --user root \
                 --entrypoint  --name {scratch} ubuntu:24.04 /bin/sh -c sleep 12600"
            ),
            format!("exec {scratch} /bin/true"),
            "image inspect --format {{json .RepoDigests}} ubuntu:24.04".to_owned(),
            format!("exec {scratch} /bin/sh -c {APT}"),
            format!("exec -i {scratch} /bin/bash -lc {RUN_SCRIPT}"),
            "image inspect --format {{.Id}} ci".to_owned(),
            format!("commit --change CMD {IDLE} {scratch} ci"),
            format!("rm --force --volumes {scratch}"),
        ]
    );
    let inputs = bench.docker.inputs();
    let [script] = inputs.as_slice() else {
        panic!("one script")
    };
    assert!(script.contains("gitea-runner"));
    assert!(!script.contains("actions-runner"));
    assert!(script.contains("cat > /usr/local/bin/kinhin-toolchain"));

    let records = bench.baked.all().await;
    let [record] = records.as_slice() else {
        panic!("one record")
    };
    assert_eq!(
        (record.image.as_str(), record.source.as_str()),
        ("docker:ci", "ubuntu:24.04")
    );
    assert_eq!((&record.digests, &record.toolchains), (&vec![digest], &None));
    let logged = bench.logged();
    assert!(
        logged
            .iter()
            .any(|line| line == "no GitHub PAT stored — skipping actions-runner install")
    );
    assert!(
        logged
            .iter()
            .any(|line| line == "Gitea token found — baking gitea-runner 3.5.0")
    );
    let is_foreign = LinuxPlatform::native(ARCH) != LinuxPlatform::Amd64;
    assert_eq!(
        logged.iter().any(|line| line == LinuxPlatform::EMULATION_NOTICE),
        is_foreign
    );
}

#[tokio::test]
async fn an_image_for_another_processor_warns() {
    let bench = Bench::new();
    for platform in [LinuxPlatform::Amd64, LinuxPlatform::Arm64] {
        prepare(
            &bench,
            &DockerBake {
                platform: platform.into(),
                ..bake()
            },
        )
        .await
        .unwrap();
    }
    let warnings = bench
        .logged()
        .into_iter()
        .filter(|line| line == LinuxPlatform::EMULATION_NOTICE);
    assert_eq!(warnings.count(), 1);
}

fn windows() -> DockerBake {
    DockerBake {
        base: BaseImage::choose_for(DockerPlatform::WindowsAmd64, &[]),
        platform: DockerPlatform::WindowsAmd64,
        ..bake()
    }
}

/// The scripts that went to PowerShell.
fn windows_scripts(bench: &Bench) -> Vec<String> {
    let inputs = bench.docker.inputs();
    let decoded = inputs.iter().map(|input| BASE64_STANDARD.decode(input).unwrap());
    decoded.map(|script| String::from_utf8(script).unwrap()).collect()
}

#[tokio::test]
async fn an_image_for_windows_stops_before_it_is_kept() {
    let bench = Bench::new();
    let old = format!("sha256:{}", "b".repeat(64));
    bench.docker.on(ID, [Reply::says(old.clone())]);
    bench.docker.on(REPLACED, [Reply::says(format!("0 {WINDOWS_IDLE}"))]);
    fs::write(bench.disk.path().join("setup.ps1"), "\u{feff}'mine'\n").unwrap();
    let order = DockerBake {
        provision_script: Some("~/setup.ps1".to_owned()),
        ..windows()
    };
    let forges = BTreeSet::from([ForgeId::GitHub, ForgeId::Bitbucket]);
    let cancel = CancellationToken::new();
    bench.images.prepare(&order, &forges, &cancel).await.unwrap();

    let lines: Vec<String> = bench.docker.calls().into_iter().map(|call| call.line).collect();
    let scratch = lines[0]
        .split(' ')
        .find(|word| word.starts_with("kinhin-prepare-tmp-"))
        .unwrap();
    let base = "mcr.microsoft.com/windows/servercore:ltsc2022";
    let is_script = |line: &String| line.starts_with(&format!("exec -i {scratch} powershell -NoLogo "));
    let others: Vec<_> = lines.iter().filter(|line| !is_script(line)).collect();
    assert_eq!(
        others,
        [
            &format!(
                "run --detach --isolation hyperv --memory 4096M --platform windows/amd64 --user ContainerAdministrator \
                 --entrypoint  --name {scratch} {base} powershell -NoLogo -NoProfile -Command Start-Sleep -Seconds 12600"
            ),
            &format!("exec {scratch} cmd /c exit"),
            &format!("image inspect --format {{{{json .RepoDigests}}}} {base}"),
            &format!("stop {scratch}"),
            "image inspect --format {{.Id}} ci",
            &format!("commit --change CMD {WINDOWS_IDLE} {scratch} ci"),
            &format!("image inspect --format {REPLACED} {old}"),
            &format!("image rm {old}"),
            &format!("rm --force --volumes {scratch}"),
        ]
    );
    let scripts = windows_scripts(&bench);
    let [install, provision] = scripts.as_slice() else {
        panic!("two scripts")
    };
    assert!(install.contains("PortableGit") && install.contains("repos/actions/runner/releases/latest"));
    assert_eq!(provision, "'mine'\n");
    let logged = bench.logged();
    let skipped = "nobody publishes a checksum of the Bitbucket runner for Windows — skipping its install";
    assert!(logged.iter().any(|line| line == skipped), "{logged:?}");
}

#[tokio::test]
async fn an_image_for_windows_that_fails_is_not_kept() {
    for (step, what, why) in [
        ("run", "lost it", "could not start a container from"),
        ("-i", "no network", "no network"),
        ("stop", "it hangs", "docker stop failed: it hangs"),
        ("commit", "disk full", "docker commit failed: disk full"),
    ] {
        let bench = Bench::new();
        bench.docker.on(step, [Reply::fails(1, what)]);
        let error = failure(&bench, &windows()).await;
        assert!(error.contains(why), "{step}: {error}");
        assert_eq!(bench.docker.count("commit"), usize::from(step == "commit"));
    }
}

#[tokio::test]
async fn a_docker_that_disappears_fails_every_step_for_windows() {
    for step in ["run", "cmd", "{{json .RepoDigests}}", "-i", "stop", "commit"] {
        let bench = Bench::new();
        bench.docker.on(step, [Reply::Missing]);
        let error = failure(&bench, &windows()).await;
        assert!(error.contains("Failed to launch process"), "{step}: {error}");
    }
}

#[tokio::test]
async fn the_users_script_for_windows_says_why_it_failed() {
    let bench = Bench::new();
    fs::write(bench.disk.path().join("setup.ps1"), "exit 1\n").unwrap();
    let order = DockerBake {
        provision_script: Some("~/setup.ps1".to_owned()),
        ..windows()
    };
    bench
        .docker
        .on("-i", [Reply::says(""), Reply::fails(1, "no such package")]);
    let error = failure(&bench, &order).await;
    assert!(
        error.contains("user provision script failed: no such package"),
        "{error}"
    );
}

#[tokio::test]
async fn an_image_for_windows_has_no_managed_toolchains() {
    let bench = Bench::new();
    let go = ToolchainsConfig {
        specs: Some(vec!["go".to_owned()]),
        ..ToolchainsConfig::default()
    };
    let cancel = CancellationToken::new();
    let with_go = DockerBake {
        toolchains: Some(go.clone()),
        ..windows()
    };
    for error in [
        prepare(&bench, &with_go).await.unwrap_err(),
        bench.images.add(&windows(), &go, &cancel).await.unwrap_err(),
    ] {
        assert!(matches!(&error, ImageError::Windows(image) if image == "ci"), "{error}");
        assert!(
            error
                .to_string()
                .contains("docker.provision_script, a PowerShell script"),
            "{error}"
        );
    }
    assert_eq!(bench.docker.calls().len(), 0);
}

#[tokio::test]
async fn toolchains_and_the_users_script_come_last() {
    let bench = Bench::new();
    bench
        .docker
        .on(RUN_SCRIPT, [Reply::says(""), Reply::says(" node v22 \n")]);
    fs::write(bench.disk.path().join("provision.sh"), "echo mine\n").unwrap();
    let toolchains = ToolchainsConfig {
        specs: Some(vec!["node@22".to_owned()]),
        brew: Some(vec!["wget".to_owned()]),
        stacks: Some(vec!["expo".to_owned()]),
        releases: None,
    };
    let order = DockerBake {
        toolchains: Some(toolchains),
        provision_script: Some(" ~/provision.sh ".to_owned()),
        ..bake()
    };
    prepare(&bench, &order).await.unwrap();

    let inputs = bench.docker.inputs();
    assert_eq!(inputs.len(), 3);
    assert!(inputs[1].contains("mise use --global 'node@22'"));
    assert_eq!(inputs[2], "echo mine\n");
    let record = bench.baked.of("docker:ci").await.unwrap();
    assert_eq!(record.toolchains.unwrap(), ["node@22", "brew:wget", "expo"]);
    assert!(record.digests.is_empty());
    let logged = bench.logged();
    assert!(
        logged
            .iter()
            .any(|line| line == "managed toolchain output (tail): node v22")
    );
    assert!(
        logged
            .iter()
            .any(|line| line == "installing managed toolchains (1 macOS-only entries skipped)")
    );
    assert!(!logged.iter().any(|line| line.starts_with("provision script output")));
}

// AgentSelectionTests
#[tokio::test]
async fn nothing_starts_without_a_token() {
    let bench = Bench::new();
    let none = BTreeSet::new();
    let error = bench
        .images
        .prepare(&bake(), &none, &CancellationToken::new())
        .await
        .unwrap_err();
    assert_eq!(
        error.to_string(),
        "no platform credentials: store at least one platform token first (kinhin auth set --account NAME)"
    );
    assert!(bench.docker.calls().is_empty());
}

// ProvisionScriptTests
#[tokio::test]
async fn a_script_that_cannot_run_is_found_before_anything_starts() {
    let bench = Bench::new();
    fs::write(bench.disk.path().join("blank.sh"), " \n").unwrap();
    let blank = bench.disk.path().join("blank.sh").display().to_string();
    for (given, expected) in [
        (" ", "user provision script '': path is empty".to_owned()),
        (
            "~/blank.sh",
            format!("user provision script '{blank}': script is empty"),
        ),
        (&blank, format!("user provision script '{blank}': script is empty")),
        ("~/missing.sh", "missing.sh': ".to_owned()),
        (
            "~",
            format!("user provision script '{}': ", bench.disk.path().display()),
        ),
        ("~other", "user provision script '~other': ".to_owned()),
    ] {
        let order = DockerBake {
            provision_script: Some(given.to_owned()),
            ..bake()
        };
        let error = prepare(&bench, &order).await.unwrap_err().to_string();
        assert!(error.contains(&expected), "{error}");
    }
    assert!(bench.docker.calls().is_empty());
}

#[test]
fn a_script_can_be_looked_for_before() {
    let home = tempfile::tempdir().unwrap();
    let script = home.path().join("setup.sh");
    fs::write(&script, "true\n").unwrap();
    assert_eq!(find_script(&SystemOs, "~/setup.sh", home.path()).unwrap(), script);
    fs::write(&script, "").unwrap();
    let error = find_script(&SystemOs, "~/setup.sh", home.path()).unwrap_err();
    let shown = script.display().to_string();
    assert!(
        matches!(&error, ImageError::EmptyProvisionScript { path } if *path == shown),
        "{error}"
    );
}

#[tokio::test]
async fn a_container_that_does_not_start_gives_the_reason() {
    for (reply, expected) in [
        (
            Reply::fails(125, "Unable to find image\ndocker: pull access denied\n\n"),
            "could not start a container from 'ubuntu:24.04': docker: pull access denied",
        ),
        (
            Reply::fails(125, ""),
            "could not start a container from 'ubuntu:24.04': no error output",
        ),
        (
            Reply::fails(TIMED_OUT, ""),
            "could not start a container from 'ubuntu:24.04': timed out after 30m; allow more with \
             `image_bake_timeout:` in the config or `kinhin image prepare --timeout`",
        ),
    ] {
        let bench = Bench::new();
        bench.docker.on("run", [reply]);
        let expected = format!("container image provisioning failed: {expected}");
        assert_eq!(failure(&bench, &bake()).await, expected);
    }
}

#[tokio::test]
async fn a_failed_step_leaves_the_image_from_before() {
    let toolchains = Some(ToolchainsConfig::default());
    let steps = [
        (
            APT,
            0,
            "'ubuntu:24.04' isn't Debian/Ubuntu-based — kinhin's install scripts need apt-get. Pick a Debian or \
                  Ubuntu base image.",
        ),
        (
            RUN_SCRIPT,
            0,
            "timed out after 30m; allow more with `image_bake_timeout:` in the config or `kinhin image \
                         prepare --timeout` (no space)",
        ),
        (RUN_SCRIPT, 1, "managed toolchain install failed: timed out after 30m"),
        ("commit", 0, "docker commit failed: timed out after 30m"),
    ];
    for (argument, before, expected) in steps {
        let bench = Bench::new();
        let good = std::iter::repeat_n(Reply::says(""), before);
        bench
            .docker
            .on(argument, good.chain([Reply::fails(TIMED_OUT, "no space")]));
        let order = DockerBake {
            toolchains: toolchains.clone(),
            ..bake()
        };
        let error = failure(&bench, &order).await;
        assert!(
            error.starts_with(&format!("container image provisioning failed: {expected}")),
            "{error}"
        );
    }
    let bench = Bench::new();
    fs::write(bench.disk.path().join("mine.sh"), "exit 3").unwrap();
    bench.docker.on(RUN_SCRIPT, [Reply::says("")]);
    bench.docker.on("-i", [Reply::fails(3, "bad idea")]);
    let order = DockerBake {
        provision_script: Some("~/mine.sh".to_owned()),
        ..bake()
    };
    let expected = "container image provisioning failed: user provision script failed: bad idea";
    assert_eq!(failure(&bench, &order).await, expected);
}

/// Time passes by itself here, so nothing waits for real.
#[tokio::test(start_paused = true)]
async fn a_container_that_never_answers_is_given_up() {
    let bench = Bench::new();
    bench.docker.on("/bin/true", [Reply::fails(1, "")]);
    let expected = "container image provisioning failed: scratch container never became ready for exec within 120s";
    assert_eq!(failure(&bench, &bake()).await, expected);
    assert_eq!(
        bench
            .docker
            .calls()
            .iter()
            .filter(|call| call.line.ends_with("/bin/true"))
            .count(),
        60
    );
}

#[tokio::test]
async fn a_cancelled_bake_removes_its_container() {
    let bench = Bench::new();
    bench.docker.on("/bin/true", [Reply::Hangs]);
    let cancel = CancellationToken::new();
    cancel.cancel();
    let error = bench.images.prepare(&bake(), &gitea(), &cancel).await.unwrap_err();
    assert!(error.is_cancelled());
    assert_eq!(error.category(), ErrorCategory::Other);
    assert_eq!(bench.docker.count("rm --force --volumes kinhin-prepare-tmp-"), 1);
    assert_eq!(bench.docker.count("commit"), 0);
    let last = bench.logged().pop().unwrap();
    assert_eq!(
        last,
        "bake cancelled — scratch container removed; the previous image was not modified"
    );
}

#[tokio::test]
async fn a_cancelled_bake_does_not_wait_for_its_container() {
    let bench = Bench::new();
    bench.docker.on("/bin/true", [Reply::fails(1, "")]);
    let cancel = CancellationToken::new();
    cancel.cancel();
    let error = bench.images.prepare(&bake(), &gitea(), &cancel).await.unwrap_err();
    assert!(error.is_cancelled());
}

#[tokio::test]
async fn what_becomes_of_the_container_never_fails_a_bake() {
    for (reply, expected) in [
        (Reply::fails(1, "Error: No such container: x"), None),
        (Reply::fails(1, "busy"), Some("failed: busy")),
        (Reply::Missing, Some("failed: Failed to launch process")),
    ] {
        let bench = Bench::new();
        bench.docker.on("rm", [reply]);
        prepare(&bench, &bake()).await.unwrap();
        let logged = bench.logged();
        let warning = logged
            .iter()
            .find(|line| line.starts_with("removing scratch container"));
        assert_eq!(warning.is_some(), expected.is_some());
        assert!(warning.is_none_or(|line| line.contains(expected.unwrap())));
    }
}

#[tokio::test]
async fn the_image_from_before_is_removed_when_nobody_can_name_it() {
    let id = format!("sha256:{}", "b".repeat(64));
    let in_use = "the image from before is still in use; `docker image prune` removes it later";
    for (found, removed, removals, expected) in [
        (format!("0 {IDLE}\n"), Reply::says(""), 1, None),
        (format!("0 {IDLE}\n"), Reply::fails(1, "conflict"), 1, Some(in_use)),
        // It has another name, or somebody else made it.
        (format!("1 {IDLE}\n"), Reply::says(""), 0, None),
        ("0 [\"bash\"]\n".to_owned(), Reply::says(""), 0, None),
    ] {
        let bench = Bench::new();
        bench.docker.on(ID, [Reply::says(format!("{id}\n"))]);
        bench.docker.on(REPLACED, [Reply::says(found)]);
        bench.docker.on("rm", [removed]);
        prepare(&bench, &bake()).await.unwrap();
        assert_eq!(bench.docker.count(&format!("image rm {id}")), removals);
        assert_eq!(bench.logged().iter().any(|line| line == in_use), expected.is_some());
    }
}

// RunnerVersionsTests
#[tokio::test]
async fn the_newest_agents_are_installed() {
    let server = MockServer::start().await;
    for (feed, tag) in [
        ("/repos/actions/runner/releases/latest", "v2.999.1"),
        ("/repos/gitea/runner/releases/latest", "v9.9.9-rc1"),
        ("/repos/buildkite/agent/releases/latest", "4.8.8"),
        ("/repos/microsoft/azure-pipelines-agent/releases/latest", "v5.300.0"),
    ] {
        let answer = ResponseTemplate::new(200).set_body_string(format!(r#"{{"tag_name":"{tag}"}}"#));
        Mock::given(path(feed)).respond_with(answer).mount(&server).await;
    }
    // A fix for an older version was published last.
    let releases = r#"[{"tag_name":"v98.9.9"},{"tag_name":"v99.1.0"},{"tag_name":"v99.2.0-rc1"}]"#;
    Mock::given(path("/projects/gitlab-org%2Fgitlab-runner/releases"))
        .respond_with(ResponseTemplate::new(200).set_body_string(releases))
        .mount(&server)
        .await;
    let bench = Bench::with_feeds(&server.uri());
    let mut forges = BTreeSet::from([ForgeId::GitHub, ForgeId::Forgejo, ForgeId::GitLab]);
    forges.extend([ForgeId::Buildkite, ForgeId::AzureDevOps, ForgeId::Bitbucket]);
    bench
        .images
        .prepare(&bake(), &forges, &CancellationToken::new())
        .await
        .unwrap();
    let logged = bench.logged();
    for expected in [
        "GitHub PAT found — baking actions-runner 2.999.1",
        "Gitea token found — baking gitea-runner 9.9.9-rc1",
        "Azure DevOps token found — baking the Azure Pipelines agent 5.300.0",
        "Bitbucket token found — baking the Bitbucket runner 6.0.8",
        "GitLab token found — baking gitlab-runner 99.1.0",
        "Buildkite runner version lookup failed, using pinned 4.0.9: tag '4.8.8' is not a stable v-prefixed version",
    ] {
        assert!(logged.iter().any(|line| line == expected), "{expected}: {logged:?}");
    }
}

#[tokio::test]
async fn a_feed_that_is_of_no_use_gives_the_pinned_version() {
    let elsewhere = MockServer::start().await;
    for (answer, expected) in [
        (ResponseTemplate::new(403), "pinned 3.5.0: HTTP 403"),
        (
            ResponseTemplate::new(200).set_body_string("no"),
            "pinned 3.5.0: expected ident",
        ),
        (
            ResponseTemplate::new(200).set_body_bytes(vec![b' '; 5 << 20]),
            "pinned 3.5.0: EOF while parsing",
        ),
        (
            ResponseTemplate::new(302).insert_header("Location", elsewhere.uri()),
            "redirected to another server",
        ),
    ] {
        let server = MockServer::start().await;
        Mock::given(path("/repos/gitea/runner/releases/latest"))
            .respond_with(answer)
            .mount(&server)
            .await;
        let bench = Bench::with_feeds(&server.uri());
        prepare(&bench, &bake()).await.unwrap();
        assert!(
            bench.logged().iter().any(|line| line.contains(expected)),
            "{expected}: {:?}",
            bench.logged()
        );
    }
    assert!(elsewhere.received_requests().await.unwrap().is_empty());
}

#[tokio::test]
async fn a_feed_may_move_on_its_own_server() {
    let server = MockServer::start().await;
    let moved = ResponseTemplate::new(301).insert_header("Location", "/new");
    Mock::given(path("/repos/gitea/runner/releases/latest"))
        .respond_with(moved)
        .mount(&server)
        .await;
    let answer = ResponseTemplate::new(200).set_body_string(r#"{"tag_name":"v3.9.0"}"#);
    Mock::given(path("/new")).respond_with(answer).mount(&server).await;
    let bench = Bench::with_feeds(&server.uri());
    prepare(&bench, &bake()).await.unwrap();
    assert!(bench.logged().iter().any(|line| line.ends_with("gitea-runner 3.9.0")));
}

#[test]
fn the_config_says_what_to_make() {
    let order = DockerBake::new(&docker(Some("debian:13")), Some(2700));
    assert_eq!(order.base.reference, "debian:13");
    assert_eq!(
        (order.target.as_str(), order.platform),
        ("ci", LinuxPlatform::Arm64.into())
    );
    assert_eq!(order.provision_script.unwrap(), "~/provision.sh");
    assert_eq!(order.step_timeout, Duration::from_mins(45));
    assert_eq!(
        DockerBake::new(&docker(None), None).step_timeout,
        Duration::from_mins(30)
    );
}

#[tokio::test]
async fn a_docker_that_disappears_fails_every_step() {
    for (argument, before) in [
        ("run", 0),
        ("/bin/true", 0),
        ("{{json .RepoDigests}}", 0),
        (APT, 0),
        (RUN_SCRIPT, 0),
        (RUN_SCRIPT, 1),
        (ID, 0),
        ("commit", 0),
    ] {
        let bench = Bench::new();
        let good = std::iter::repeat_n(Reply::says(""), before);
        bench.docker.on(argument, good.chain([Reply::Missing]));
        let order = DockerBake {
            toolchains: Some(ToolchainsConfig::default()),
            ..bake()
        };
        assert!(failure(&bench, &order).await.starts_with("Failed to launch process"));
    }
    let bench = Bench::new();
    fs::write(bench.disk.path().join("mine.sh"), "exit 3").unwrap();
    bench.docker.on(RUN_SCRIPT, [Reply::says("")]);
    bench.docker.on("-i", [Reply::Missing]);
    let order = DockerBake {
        provision_script: Some("~/mine.sh".to_owned()),
        ..bake()
    };
    assert!(failure(&bench, &order).await.starts_with("Failed to launch process"));
}

#[tokio::test]
async fn an_answer_that_breaks_off_is_a_failure() {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let address = listener.local_addr().unwrap();
    let server = thread::spawn(move || {
        let (mut connection, _) = listener.accept().unwrap();
        let _ = connection.read(&mut [0; 1024]).unwrap();
        connection
            .write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 99\r\n\r\n{")
            .unwrap();
    });
    let bench = Bench::with_feeds(&format!("http://{address}"));
    prepare(&bench, &bake()).await.unwrap();
    server.join().unwrap();
    assert!(bench.logged().iter().any(|line| line.contains("using pinned 3.5.0: ")));
}
