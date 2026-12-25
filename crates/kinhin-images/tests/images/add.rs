//! Toolchains on top of an image of Docker that is there, and the records of it: the parts of `ToolchainAddTests` about
//! images.

use std::fs;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, ToolchainsConfig};
use kinhin_images::ImageError;
use kinhin_testkit::command::Reply;
use tokio_util::sync::CancellationToken;

use crate::{Bench, bake, gitea};

const INSPECT: &str = r#"{"id":{{json .Id}},"config":{{json .Config}}}"#;
const ID: &str = "{{.Id}}";
const RUN_SCRIPT: &str = r#"eval "$(cat)""#;

fn toolchains(specs: &[&str], stacks: &[&str]) -> ToolchainsConfig {
    let list = |values: &[&str]| Some(values.iter().map(|value| (*value).to_owned()).collect());
    ToolchainsConfig {
        specs: list(specs),
        stacks: list(stacks),
        ..ToolchainsConfig::default()
    }
}

fn number(digit: &str) -> String {
    format!("sha256:{}", digit.repeat(64))
}

/// A Docker with the image `ci`, which has these settings.
fn with_image(settings: &str) -> Bench {
    let bench = Bench::new();
    let original = format!(r#"{{"id":"{}","config":{settings}}}"#, number("a"));
    bench.docker.on(INSPECT, [Reply::says(original)]);
    bench.docker.on(ID, [Reply::says(number("a"))]);
    bench
}

async fn add(bench: &Bench, specs: &[&str]) -> Result<(), ImageError> {
    let cancel = CancellationToken::new();
    bench.images.add(&bake(), &toolchains(specs, &[]), &cancel).await
}

/// The error of an addition. Nothing is left of it.
async fn failure(bench: &Bench, containers: usize) -> String {
    let error = add(bench, &["go"]).await.unwrap_err();
    assert_eq!(bench.docker.count("commit"), 0);
    assert_eq!(
        bench.docker.count("rm --force --volumes kinhin-prepare-tmp-"),
        containers
    );
    assert!(bench.baked.all().await.is_empty());
    error.to_string()
}

#[tokio::test]
async fn a_docker_image_gets_one_layer_and_stays_the_same_otherwise() {
    let settings = r#"{"User":"ci","Entrypoint":["/tini","--"],"Cmd":["a b"],"Env":["A=b"]}"#;
    let bench = with_image(settings);
    bench.docker.on("run", [Reply::says("")]);
    add(&bench, &["go@1.27"]).await.unwrap();

    let calls = bench.docker.calls();
    let lines: Vec<&str> = calls.iter().map(|call| call.line.as_str()).collect();
    let id = number("a");
    assert_eq!(lines[0], format!("image inspect --format {INSPECT} ci"));
    // From the image itself, by its number: nothing is pulled.
    assert!(lines[1].starts_with("run "), "{lines:?}");
    assert!(lines[1].contains(&format!(" {id} /bin/sh -c sleep ")), "{lines:?}");
    let commit =
        r#"commit --change ENTRYPOINT ["/tini","--"] --change CMD ["a b"] --change USER ci kinhin-prepare-tmp-"#;
    assert_eq!(bench.docker.count(commit), 1, "{lines:?}");
    assert_eq!(bench.docker.count("pull"), 0);
    assert_eq!(bench.docker.count("rm --force --volumes kinhin-prepare-tmp-"), 1);
    let inputs = bench.docker.inputs();
    assert_eq!(inputs.len(), 1, "only the tools");
    assert!(inputs[0].contains("mise use --global 'go@1.27'"), "{}", inputs[0]);
    let record = bench.baked.of("docker:ci").await.unwrap();
    assert_eq!(record.toolchains.unwrap(), ["go@1.27"]);
    assert_eq!((record.source.as_str(), record.digests.len()), ("ci", 0));
}

#[tokio::test]
async fn an_image_without_settings_gets_none() {
    for settings in [r#"{"User":"","Entrypoint":null,"Cmd":null}"#, r#"{"Entrypoint":[]}"#] {
        let bench = with_image(settings);
        add(&bench, &["go"]).await.unwrap();
        assert_eq!(bench.docker.count("commit --change CMD [] kinhin-prepare-tmp-"), 1);
    }
}

#[tokio::test]
async fn a_docker_image_that_is_not_there_is_not_looked_for_elsewhere() {
    let bench = Bench::new();
    let answers = [
        "Error response from daemon: No such image: ci",
        "Cannot connect to the Docker daemon",
    ];
    bench.docker.on(INSPECT, answers.map(|why| Reply::fails(1, why)));
    assert_eq!(failure(&bench, 0).await, "ci is not built yet");
    let expected = "container image provisioning failed: Cannot connect to the Docker daemon";
    assert_eq!(failure(&bench, 0).await, expected);

    let bench = Bench::new();
    bench.docker.on(INSPECT, [Reply::Missing]);
    assert!(!failure(&bench, 0).await.is_empty());
    let without = Bench::new();
    fs::remove_file(without.disk.path().join("docker-cli")).unwrap();
    assert!(!failure(&without, 0).await.is_empty());

    let expected = "container image provisioning failed: docker says nothing of use about the image ci";
    for answer in ["", r#"{"id":"ci","config":{}}"#] {
        let bench = Bench::new();
        bench.docker.on(INSPECT, [Reply::says(answer)]);
        assert_eq!(failure(&bench, 0).await, expected);
    }
    let mut order = bake();
    order.target = "-ci".to_owned();
    let cancel = CancellationToken::new();
    let error = bench
        .images
        .add(&order, &toolchains(&["go"], &[]), &cancel)
        .await
        .unwrap_err();
    let expected = "container image provisioning failed: invalid target image '-ci': must not start with '-'";
    assert_eq!(error.to_string(), expected);
}

#[tokio::test]
async fn a_docker_image_stays_when_the_addition_fails_or_comes_too_late() {
    let bench = with_image("{}");
    bench.docker.on(RUN_SCRIPT, [Reply::fails(1, "no such version")]);
    let expected = "container image provisioning failed: managed toolchain install failed: no such version";
    assert_eq!(failure(&bench, 1).await, expected);

    for step in ["run", "exec", ID] {
        let bench = Bench::new();
        bench.docker.on(step, [Reply::Missing]);
        let original = format!(r#"{{"id":"{}","config":{{}}}}"#, number("a"));
        bench.docker.on(INSPECT, [Reply::says(original)]);
        assert!(!failure(&bench, 1).await.is_empty(), "{step}");
    }

    // The daemon made it again from a newer base in the meantime.
    for now in [Reply::says(number("b")), Reply::fails(1, "gone")] {
        let bench = Bench::new();
        let original = format!(r#"{{"id":"{}","config":{{}}}}"#, number("a"));
        bench.docker.on(INSPECT, [Reply::says(original)]);
        bench.docker.on(ID, [now]);
        let expected = "ci was made again in the meantime; run the same command again";
        assert_eq!(failure(&bench, 1).await, expected);
    }
}

#[tokio::test]
async fn a_script_runs_in_a_container_of_docker() {
    let bench = Bench::new();
    let (id, cancel) = (
        InstanceNaming::default().existing_instance_id("kinhin-a").unwrap(),
        CancellationToken::new(),
    );
    let ran = bench.images.exec_as_owner(&id, "echo", Duration::from_mins(1), &cancel);
    assert!(ran.await.unwrap().succeeded());
    let calls = bench.docker.calls();
    assert_eq!(
        (calls[0].line.as_str(), calls[0].input.as_str()),
        ("exec -i kinhin-a /bin/bash -ls", "echo")
    );
}

#[tokio::test]
async fn a_record_says_which_version_of_a_tool_runs() {
    let bench = Bench::new();
    let folder = bench.disk.path().join("state");
    fs::create_dir(&folder).unwrap();
    let record = r#"[{"image":"docker:ci","source":"ubuntu:24.04","digests":["sha256:aa"],"bakedAt":"2026-12-11T14:40:00Z","toolchains":["node@20","go","node@22"]}]"#;
    fs::write(folder.join("baked-images.json"), record).unwrap();
    let missing = async |specs: &[&str], stacks: &[&str]| {
        let wanted = toolchains(specs, stacks);
        bench.baked.missing("docker:ci", &wanted).await
    };
    // The last one of a tool is the one that the image runs.
    assert!(missing(&["node@22", "go"], &[]).await.is_empty());
    assert_eq!(missing(&["node@20", "go"], &["expo"]).await, ["node@20", "expo"]);

    let image = format!(r#"{{"id":"{}","config":{{}}}}"#, number("a"));
    bench.docker.on(INSPECT, [Reply::says(image)]);
    bench.docker.on(ID, [Reply::says(number("a"))]);
    add(&bench, &["node@24"]).await.unwrap();
    let written = fs::read_to_string(folder.join("baked-images.json")).unwrap();
    // The base is as old as before, so its age and version stay.
    assert_eq!(
        written,
        record.replace(r#""node@20","go","node@22""#, r#""go","node@24""#)
    );

    // And a bake replaces all of it.
    bench
        .images
        .prepare(&bake(), &gitea(), &CancellationToken::new())
        .await
        .unwrap();
    assert_eq!(missing(&["node@24"], &[]).await, ["node@24"]);
}
