//! Every container and volume of a tool. `ContainerManagerTests` in Swift.
#![cfg(test)]

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RuntimeError, RuntimeId};
use kinhin_runtimes::{Container, ContainerTool, ContainersError, CpuMeter, Services, Tool};
use kinhin_testkit::command::{FakeRunner, Reply};
use tokio_util::sync::CancellationToken;

const WEB: &str = "1111111111111111111111111111111111111111111111111111111111abcdef";
const DB: &str = "2222222222222222222222222222222222222222222222222222222222abcdef";

struct Bench {
    runner: Arc<FakeRunner>,
    docker: ContainerTool,
    apple: ContainerTool,
    cancel: CancellationToken,
}

impl Bench {
    fn new() -> Self {
        let runner = Arc::new(FakeRunner::new());
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(
            LogOptions::default(),
            redactor.clone(),
            clock,
            Box::new(std::io::sink()),
        );
        let services = Services {
            runner: runner.clone(),
            redactor,
            log,
        };
        let tool = |name: &str| Tool::new(PathBuf::from(name), services.clone());
        Self {
            docker: ContainerTool::docker(tool("docker")),
            apple: ContainerTool::apple(tool("container")),
            cancel: CancellationToken::new(),
            runner,
        }
    }

    /// Docker with the containers `web` and `db`, which are in this state.
    fn with_docker(state: &str) -> Self {
        let bench = Self::new();
        let row = |id: &str, name: &str| {
            format!(r#"{{"ID":"{id}","Names":"{name}","Image":"nginx","State":"{state}","Status":"since 3 hours"}}"#)
        };
        bench
            .runner
            .on("ps", [Reply::says(format!("{}\n{}\n", row(WEB, "web"), row(DB, "db")))]);
        bench
    }

    /// Apple's tool with the container `web`, which is in this state.
    fn with_apple(state: &str) -> Self {
        let bench = Self::new();
        let list = format!(r#"[{{"id":"web","status":"{state}"}}]"#);
        bench.runner.on("--all", [Reply::says(list)]);
        bench
    }

    async fn web(&self, tool: &ContainerTool) -> Container {
        let id = if tool.runtime() == RuntimeId::Docker {
            WEB
        } else {
            "web"
        };
        tool.find(id, &self.cancel).await.unwrap()
    }

    /// The commands so far, without the listings.
    fn changes(&self) -> Vec<String> {
        let calls = self.runner.calls().into_iter().map(|call| call.join(" "));
        calls.filter(|call| !call.contains("json")).collect()
    }
}

fn shown(container: &Container) -> (&str, &str, &str, &str, Option<&str>) {
    let Container {
        id,
        name,
        image,
        state,
        status,
        ..
    } = container;
    (id, name, image, state, status.as_deref())
}

// testParseDockerContainers, testDockerListIgnoresWarningLines
#[tokio::test]
async fn docker_lists_every_container() {
    let bench = Bench::new();
    let lines = [
        "WARNING: something".to_owned(),
        format!(r#"{{"ID":"{WEB}","Names":"app/web,web","Image":"nginx:1","State":"Running","Status":"Up 3 hours"}}"#),
        format!(r#"{{"ID":"{DB}","Status":""}}"#),
        r#"{"Names":"no-id"}"#.to_owned(),
    ];
    bench.runner.on("ps", [Reply::says(lines.join("\r\n"))]);
    let found = bench.docker.containers(&bench.cancel).await.unwrap();
    let found: Vec<_> = found.iter().map(shown).collect();
    assert_eq!(
        found,
        [
            (WEB, "web", "nginx:1", "running", Some("Up 3 hours")),
            (DB, DB, "", "", None)
        ]
    );
    let expected = ["docker", "ps", "--all", "--no-trunc", "--format", "{{json .}}"];
    assert_eq!(bench.runner.calls(), [expected]);
}

// testParseAppleContainersAcceptsBothShapes
#[tokio::test]
async fn apple_lists_every_container() {
    let bench = Bench::new();
    let list = r#"[
        {"configuration":{"id":"new","image":{"reference":"alpine:3"}},"status":{"state":"Running"}},
        {"configuration":{"image":"alpine:2"},"id":"old","status":"stopped"},
        {"id":"oldest","state":"stopped"},
        {"id":"bare"},
        {"status":"running"}
    ]"#;
    bench
        .runner
        .on("list", [Reply::says(list), Reply::says(" \n"), Reply::says("{")]);
    let found = bench.apple.containers(&bench.cancel).await.unwrap();
    let found: Vec<_> = found.iter().map(shown).collect();
    assert_eq!(
        found,
        [
            ("new", "new", "alpine:3", "running", None),
            ("old", "old", "alpine:2", "stopped", None),
            ("oldest", "oldest", "", "stopped", None),
            ("bare", "bare", "", "", None),
        ]
    );
    assert!(bench.apple.containers(&bench.cancel).await.unwrap().is_empty());
    let error = bench.apple.containers(&bench.cancel).await.unwrap_err();
    let expected = "container: listing containers failed: unexpected output shape";
    assert_eq!(error.to_string(), expected);
    assert_eq!(bench.runner.calls()[0].join(" "), "container list --all --format json");
}

#[tokio::test]
async fn both_list_every_volume() {
    let bench = Bench::new();
    let lines = "{\"Name\":\"data\",\"Driver\":\"local\"}\nWARNING\n{\"Name\":\"cache\"}\n";
    bench.runner.on("ls", [Reply::says(lines)]);
    let list = r#"[{"configuration":{"name":"data"},"id":"x"},{"name":"cache"},{"id":"logs"},{}]"#;
    bench.runner.on("list", [Reply::says(list), Reply::says("no json")]);
    assert_eq!(bench.docker.volumes(&bench.cancel).await.unwrap(), ["data", "cache"]);
    assert_eq!(
        bench.apple.volumes(&bench.cancel).await.unwrap(),
        ["data", "cache", "logs"]
    );
    assert!(bench.apple.volumes(&bench.cancel).await.is_err());
}

#[tokio::test]
async fn a_tool_that_does_not_answer_is_an_error() {
    let bench = Bench::new();
    bench
        .runner
        .on("json", [Reply::fails(1, "the service does not run"), Reply::Missing]);
    bench
        .runner
        .on("{{json .}}", [Reply::fails(1, "Cannot connect to the Docker daemon")]);
    let cancel = &bench.cancel;
    let docker = "docker: listing containers failed: Cannot connect to the Docker daemon";
    assert_eq!(bench.docker.containers(cancel).await.unwrap_err().to_string(), docker);
    assert_eq!(bench.docker.find(WEB, cancel).await.unwrap_err().to_string(), docker);
    assert!(bench.docker.volumes(cancel).await.is_err());
    assert!(bench.docker.delete_volume("data", cancel).await.is_err());
    let apple = "container: listing containers failed: the service does not run";
    assert_eq!(bench.apple.containers(cancel).await.unwrap_err().to_string(), apple);
    assert!(bench.apple.volumes(cancel).await.is_err());
}

#[tokio::test]
async fn running_ones_are_measured_by_their_names() {
    let bench = Bench::new();
    bench.runner.on(
        "{{json .}}",
        [Reply::says(
            r#"{"Name":"web","CPUPerc":"1.50%","MemUsage":"5MiB / 1GiB"}"#,
        )],
    );
    bench
        .runner
        .on("stats", [Reply::says(r#"[{"id":"web","memoryUsageBytes":5242880}]"#)]);
    let meter = CpuMeter::default();
    let docker = bench.docker.usage(&meter, &bench.cancel).await.unwrap();
    assert_eq!(docker["web"].cpu_percent, Some(1.5));
    let apple = bench.apple.usage(&meter, &bench.cancel).await.unwrap();
    assert_eq!(apple["web"].memory_used_mb, Some(5));
}

// testInvalidNamesAreRejectedBeforeTheShell
#[tokio::test]
async fn what_is_no_id_or_name_never_reaches_the_tool() {
    let bench = Bench::new();
    let long = "a".repeat(256);
    for bad in [
        "",
        "--all",
        "-f",
        "web",
        "../x",
        "a b",
        "a\n",
        "1111",
        &WEB.replace('1', "A"),
        &long,
    ] {
        let error = bench.docker.find(bad, &bench.cancel).await.unwrap_err();
        assert_eq!(error.to_string(), format!("{bad:?} is not the full id of a container"));
    }
    for bad in ["", "--force", "../x", "a b", "a\n", "a/b", "é", &long] {
        assert!(bench.apple.find(bad, &bench.cancel).await.is_err(), "{bad:?}");
        let error = bench.docker.delete_volume(bad, &bench.cancel).await.unwrap_err();
        assert_eq!(error.to_string(), format!("{bad:?} is not the name of a volume"));
    }
    assert!(bench.runner.calls().is_empty());
}

#[tokio::test]
async fn one_that_is_gone_is_said_so() {
    let bench = Bench::with_docker("running");
    bench.runner.on("ls", [Reply::says(r#"{"Name":"data"}"#)]);
    let other = WEB.replace('1', "3");
    let error = bench.docker.find(&other, &bench.cancel).await.unwrap_err();
    assert_eq!(error.to_string(), format!("there is no container {other} any more"));
    let error = bench.docker.delete_volume("dat", &bench.cancel).await.unwrap_err();
    assert!(matches!(error, ContainersError::NoVolume(name) if name == "dat"));
    assert!(bench.changes().is_empty());
}

#[tokio::test]
async fn docker_gets_the_full_id_behind_the_options() {
    let bench = Bench::with_docker("running");
    let (docker, cancel) = (&bench.docker, &bench.cancel);
    let web = bench.web(docker).await;
    docker.start(&web, cancel).await.unwrap();
    docker.stop(&web, cancel).await.unwrap();
    docker.restart(&web, cancel).await.unwrap();
    docker.delete(&web, cancel).await.unwrap();
    let expected = ["start", "stop", "restart", "stop", "rm"].map(|verb| format!("docker {verb} -- {WEB}"));
    assert_eq!(bench.changes(), expected);
}

#[tokio::test]
async fn apple_restarts_by_stopping_and_starting() {
    let bench = Bench::with_apple("running");
    let web = bench.web(&bench.apple).await;
    bench.apple.restart(&web, &bench.cancel).await.unwrap();
    bench.apple.delete(&web, &bench.cancel).await.unwrap();
    let expected = ["stop", "start", "stop", "delete"].map(|verb| format!("container {verb} -- web"));
    assert_eq!(bench.changes(), expected);
}

#[tokio::test]
async fn a_stopped_one_is_not_stopped_again() {
    let bench = Bench::with_docker("exited");
    let web = bench.web(&bench.docker).await;
    bench.docker.delete(&web, &bench.cancel).await.unwrap();
    assert_eq!(bench.changes(), [format!("docker rm -- {WEB}")]);

    let bench = Bench::with_apple("stopped");
    let web = bench.web(&bench.apple).await;
    bench.apple.restart(&web, &bench.cancel).await.unwrap();
    assert_eq!(bench.changes(), ["container start -- web"]);
}

#[tokio::test]
async fn one_that_goes_by_itself_after_the_stop_is_deleted() {
    let docker = Bench::with_docker("running");
    let web = docker.web(&docker.docker).await;
    let progress = format!("Error response from daemon: removal of container {WEB} is already in progress");
    let missing = format!("Error response from daemon: No such container: {WEB}");
    docker
        .runner
        .on("rm", [progress, missing].map(|text| Reply::fails(1, text)));
    docker.docker.delete(&web, &docker.cancel).await.unwrap();
    docker.docker.delete(&web, &docker.cancel).await.unwrap();

    let apple = Bench::with_apple("running");
    let web = apple.web(&apple.apple).await;
    let missing = "Error: notFound: \"container with ID web not found\"";
    apple.runner.on("delete", [Reply::fails(1, missing)]);
    apple.apple.delete(&web, &apple.cancel).await.unwrap();
}

#[tokio::test]
async fn a_tool_that_refuses_is_quoted() {
    let bench = Bench::with_docker("paused");
    let web = bench.web(&bench.docker).await;
    bench.runner.on("rm", [Reply::fails(1, "device busy")]);
    let error = bench.docker.delete(&web, &bench.cancel).await.unwrap_err();
    assert_eq!(error.to_string(), "docker: deleting container web failed: device busy");
    bench.runner.on("stop", [Reply::fails(1, "no permission")]);
    let error = bench.docker.delete(&web, &bench.cancel).await;
    assert_eq!(
        error.unwrap_err().to_string(),
        "docker: stopping container web failed: no permission"
    );
    bench.runner.on("start", [Reply::Hangs]);
    bench.cancel.cancel();
    let error = bench.docker.start(&web, &bench.cancel).await;
    assert!(matches!(error, Err(RuntimeError::Cancelled)));

    let bench = Bench::with_apple("running");
    let web = bench.web(&bench.apple).await;
    bench.runner.on("stop", [Reply::fails(1, "stuck"), Reply::Missing]);
    assert!(bench.apple.restart(&web, &bench.cancel).await.is_err());
    assert!(bench.apple.delete(&web, &bench.cancel).await.is_err());
    let bench = Bench::with_apple("stopped");
    let web = bench.web(&bench.apple).await;
    bench.runner.on("delete", [Reply::Missing]);
    assert!(bench.apple.delete(&web, &bench.cancel).await.is_err());
}

#[tokio::test]
async fn a_volume_is_removed_unless_it_is_in_use() {
    let bench = Bench::new();
    bench.runner.on("ls", [Reply::says(r#"{"Name":"data"}"#)]);
    bench.runner.on("list", [Reply::says(r#"[{"id":"data"}]"#)]);
    bench
        .runner
        .on("rm", [Reply::says("data"), Reply::fails(1, "volume is in use")]);
    let cancel = &bench.cancel;
    bench.docker.delete_volume("data", cancel).await.unwrap();
    bench.apple.delete_volume("data", cancel).await.unwrap();
    let error = bench.docker.delete_volume("data", cancel).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "docker: deleting volume data failed: volume is in use"
    );
    let expected = [
        "docker volume rm -- data",
        "container volume delete -- data",
        "docker volume rm -- data",
    ];
    assert_eq!(bench.changes(), expected);
}
