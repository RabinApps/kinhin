//! `add_toolchains`. `ToolchainAddTests` without the parts about images, which `kinhin-images` has.

use std::env::consts::EXE_SUFFIX;
use std::sync::Arc;

use kinhin_daemon::{AddError, AddedTools, ImageOutcome};
use kinhin_domain::{CategorizedError as _, ErrorCategory, HostOs};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::Call;
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use crate::images::{with_containers, with_docker, with_tart};
use crate::world::{CONFIG, World, mac};

const INSPECT: &str = r#"{"id":{{json .Id}},"config":{{json .Config}}}"#;
const NOBODY: &str = "instances that started meanwhile";

/// An instance on Docker.
fn record(id: &str, more: &Value) -> Value {
    let mut record = json!({"id": id, "phase": "ready", "createdAt": 0, "updatedAt": 0, "runtime": "docker"});
    let more = more.as_object().unwrap().clone();
    record.as_object_mut().unwrap().extend(more);
    record
}

/// An old one, which is a VM, with the image.
fn vm(id: &str, image: &str) -> Value {
    record(id, &json!({"runtime": null, "image": image}))
}

fn runs(world: &World, records: &[Value]) {
    write_state(world, &json!(records).to_string());
}

fn write_state(world: &World, text: &str) {
    std::fs::create_dir_all(world.file("state")).unwrap();
    std::fs::write(world.file("state/fleet.json"), text).unwrap();
}

/// A world with a Docker that has the image of [`CONFIG`].
fn docker() -> (World, Arc<FakeRunner>) {
    let world = World::empty();
    world.configure(CONFIG);
    let runner = with_docker(&world);
    let id = format!("sha256:{}", "a".repeat(64));
    runner.on(INSPECT, [Reply::says(format!(r#"{{"id":"{id}","config":{{}}}}"#))]);
    runner.on("{{.Id}}", [Reply::says(id)]);
    (world, runner)
}

/// Adds `ids` and collects what it says meanwhile.
async fn added(world: &World, ids: &[&str], pool: Option<&str>) -> (Result<AddedTools, AddError>, Vec<String>) {
    let (workshop, _writer) = world.workshop();
    let mut lines = Vec::new();
    let ids = ids.iter().map(|id| (*id).to_owned()).collect();
    let mut progress = |line| lines.push(line);
    let cancel = CancellationToken::new();
    let result = Box::pin(workshop.add_toolchains(ids, pool.map(str::to_owned), &mut progress, &cancel)).await;
    (result, lines)
}

async fn add(world: &World, ids: &[&str], pool: &str) -> AddedTools {
    added(world, ids, Some(pool)).await.0.unwrap()
}

/// The error of an addition that changed nothing.
async fn refusal(world: &World, ids: &[&str], pool: Option<&str>) -> AddError {
    let before = std::fs::read(world.file("config.yaml")).ok();
    let (result, lines) = added(world, ids, pool).await;
    assert_eq!(lines, [""; 0]);
    assert_eq!(std::fs::read(world.file("config.yaml")).ok(), before);
    result.unwrap_err()
}

fn config(world: &World) -> String {
    std::fs::read_to_string(world.file("config.yaml")).unwrap()
}

fn left_out(added: &AddedTools) -> Vec<(&str, &str)> {
    let left_out = added.not_updated.iter();
    left_out.map(|it| (it.id.as_str(), it.reason.as_str())).collect()
}

#[tokio::test]
async fn tools_reach_the_config_the_instances_and_the_image() {
    let (world, runner) = docker();
    runner.on("kinhin-b", [Reply::fails(1, "disk full")]);
    runner.on("kinhin-bb", [Reply::Missing]);
    let records = [
        record("kinhin-c", &json!({"phase": "booting"})),
        record("kinhin-b", &json!({"phase": "busy"})),
        record("kinhin-bb", &json!({"phase": "warm"})),
        record("kinhin-a", &json!({})),
        record("kinhin-d", &json!({"phase": "deleting"})),
        record("kinhin-e", &json!({"outsideRunner": true})),
        record("-rf", &json!({})),
        record("kinhin-other", &json!({"runtime": "tart"})),
        record("kinhin-new", &json!({"runtime": "of a newer kinhin"})),
    ];
    runs(&world, &records);
    let (result, lines) = added(&world, &["go@1.27", "yamllint"], Some("docker")).await;
    let result = result.unwrap();
    let expected = [
        "installing on kinhin-a",
        "installing on kinhin-b",
        "installing on kinhin-bb",
        "adding to the Docker image (no rebake)",
    ];
    assert_eq!(lines, expected);
    assert_eq!(
        (result.title.as_str(), result.is_config_changed),
        ("the Docker image", true)
    );
    assert_eq!(result.prepare_command, "kinhin image prepare --docker");
    assert_eq!(result.updated, ["kinhin-a"]);
    assert_eq!(result.image, ImageOutcome::Updated);
    assert!(!result.is_complete());
    let [bad_name, b, bb, booting, deleting, outside] = &left_out(&result)[..] else {
        panic!("{result:?}");
    };
    assert_eq!(bad_name.0, "-rf");
    assert_eq!(*b, ("kinhin-b", "disk full"));
    assert_eq!(bb.0, "kinhin-bb");
    let text = "still starting; run the command again once it is ready";
    assert_eq!(*booting, ("kinhin-c", text));
    assert_eq!(*deleting, ("kinhin-d", "deleting; it is being removed"));
    assert_eq!(*outside, ("kinhin-e", "gets a new VM from the image for its next step"));
    let text = config(&world);
    assert!(text.contains("go@1.27") && text.contains("yamllint"), "{text}");
    assert!(world.workshop().0.config().is_ok());
}

/// `ToolchainAddTests.testRunAgain…`
#[tokio::test]
async fn the_same_again_finishes_what_failed() {
    let (world, runner) = docker();
    runner.on("kinhin-a", [Reply::fails(1, "no network"), Reply::says("")]);
    runs(&world, &[record("kinhin-a", &json!({}))]);
    let first = add(&world, &["go"], "docker").await;
    assert_eq!(left_out(&first), [("kinhin-a", "no network")]);
    let written = config(&world);
    let again = add(&world, &["go"], "docker").await;
    assert_eq!(
        (again.is_config_changed, &again.image),
        (false, &ImageOutcome::AlreadyThere)
    );
    assert_eq!(again.updated, ["kinhin-a"]);
    assert!(again.is_complete());
    assert_eq!(config(&world), written);
}

/// A bare id keeps the version that is there, another one replaces it, and the entries stay in place.
#[tokio::test]
async fn versions_are_merged_into_the_list() {
    let (world, _runner) = docker();
    let with = |list: &str| {
        CONFIG.replace(
            "image: runner",
            &format!("image: runner, toolchains: {{specs: {list}}}"),
        )
    };
    let cases = [
        ("['go@1.22', bun]", &["go"][..], None),
        ("['go@1.22', bun]", &["go@"], None),
        ("['go@1.22', bun]", &["go@1.27"], Some(["go@1.27", "bun"])),
        ("[bun]", &["go@", "go@1.26", "go@1.27"], Some(["bun", "go@1.27"])),
    ];
    for (before, ids, expected) in cases {
        world.configure(&with(before));
        let added = add(&world, ids, "docker").await;
        assert_eq!(added.is_config_changed, expected.is_some(), "{ids:?}");
        let specs = world
            .workshop()
            .0
            .config()
            .unwrap()
            .docker
            .unwrap()
            .toolchains
            .unwrap()
            .specs;
        let expected = expected.unwrap_or(["go@1.22", "bun"]);
        assert_eq!(specs.unwrap(), expected, "{ids:?}");
    }
}

#[tokio::test]
async fn an_image_that_cannot_be_changed_is_reported() {
    let world = World::new();
    let runner = with_docker(&world);
    runner.on(INSPECT, [Reply::fails(1, "Error: No such image: runner")]);
    let added = add(&world, &["go"], "docker").await;
    assert_eq!(added.image, ImageOutcome::Failed("runner is not built yet".to_owned()));
    assert!(added.not_updated.is_empty() && !added.is_complete());
    assert!(config(&world).contains("go"), "the next bake has it");
}

/// Everything is checked before the first change.
#[tokio::test]
async fn what_makes_no_sense_changes_nothing() {
    let (world, runner) = docker();
    runs(&world, &[record("kinhin-a", &json!({}))]);
    let cases = [
        (
            &["nope", "go", "ubi:a/b"][..],
            Some("docker"),
            "unknown toolchain id: nope, ubi:a/b (see: kinhin toolchains)",
        ),
        (
            &["react-native"],
            Some("docker"),
            "react-native does not install on Linux",
        ),
        (
            &["go"],
            None,
            "Tart is not enabled: name a pool with --pool (the config has: docker)",
        ),
        (&["go"], Some("runner"), "no pool 'runner': the config has: docker"),
    ];
    for (ids, pool, expected) in cases {
        let error = refusal(&world, ids, pool).await;
        assert_eq!(
            (error.to_string().as_str(), error.category()),
            (expected, ErrorCategory::Runtime)
        );
    }
    // A tool that needs another one, and a version that would be a command.
    for id in ["elixir", "go@1;id"] {
        let error = refusal(&world, &[id], Some("docker")).await;
        assert_eq!(error.category(), ErrorCategory::Config, "{error}");
    }
    write_state(&world, "[{]");
    let error = refusal(&world, &["go"], Some("docker")).await;
    let start = "fleet.json, which lists the running instances, cannot be read: ";
    assert!(error.to_string().starts_with(start), "{error}");
    assert_eq!(error.category(), ErrorCategory::Runtime);
    std::fs::remove_file(world.file("state/fleet.json")).unwrap();
    std::fs::create_dir(world.file("state/fleet.json")).unwrap();
    let error = refusal(&world, &["go"], Some("docker")).await;
    assert!(error.to_string().starts_with(start), "{error}");

    world.configure("docker: 7\n");
    let error = refusal(&world, &["go"], Some("docker")).await;
    assert_eq!(error.category(), ErrorCategory::Config);
    std::fs::remove_file(world.file("config.yaml")).unwrap();
    let error = refusal(&world, &["go"], Some("docker")).await;
    assert_eq!(error.category(), ErrorCategory::Config);
    assert_eq!(runner.calls(), [[""; 0]; 0]);
}

/// Somebody saves the file in an editor between the look at it and the change.
#[tokio::test]
async fn a_config_that_changes_meanwhile_is_not_overwritten() {
    let (world, runner) = docker();
    let file = world.file("config.yaml");
    let (path, theirs) = (file.clone(), format!("{CONFIG}# theirs\n"));
    let text = theirs.clone();
    world
        .os
        .before_for(&file, Call::Open, 3, move || std::fs::write(path, text).unwrap());
    let error = added(&world, &["go"], Some("docker")).await.0.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Config);
    assert!(error.to_string().contains("was changed by someone else"), "{error}");
    assert_eq!(config(&world), theirs);
    assert!(runner.calls().is_empty());
}

/// Pools that run one image need the same toolchains, so each of them gets those of the section too.
#[tokio::test]
async fn pools_with_one_image_all_get_the_tools() {
    let world = World::empty();
    let config_text = "# mine\ncontainer:\n  toolchains: {specs: [bun]}\n  pools:\n    a:\n      image: one # why\n      labels: \
                       [a]\n    b: {image: one, labels: [b]}\n    c: {image: old, labels: [c]}\n";
    let runner = with_containers(&world, true, config_text);
    runner.on("kinhin-c", [Reply::Missing]);
    let of = |id: &str, pool: Option<&str>| record(id, &json!({"runtime": "appleContainer", "pool": pool}));
    let records = [
        of("kinhin-a", Some("a")),
        of("kinhin-b", Some("b")),
        of("kinhin-c", Some("c")),
        of("kinhin-d", None),
    ];
    runs(&world, &records);
    let added = add(&world, &["go"], "b").await;
    assert_eq!(added.title, "container pools a, b");
    assert_eq!(added.prepare_command, "kinhin image prepare --container --pool b");
    // One without a pool, from before there were some, is in the default one.
    assert_eq!(added.updated, ["kinhin-a", "kinhin-b", "kinhin-d"]);
    assert_eq!(added.image, ImageOutcome::Updated);
    assert!(added.is_complete());
    let text = config(&world);
    assert!(text.contains("# mine") && text.contains("# why"), "{text}");
    let container = world.workshop().0.config().unwrap().container.unwrap();
    let specs = |name: &str| {
        let pool = container.pool_or_default(Some(name));
        pool.toolchains.clone().unwrap().specs.unwrap()
    };
    assert_eq!(
        (specs("a"), specs("b")),
        (vec!["bun".to_owned(), "go".to_owned()], specs("a"))
    );
    assert_eq!(specs("c"), ["bun"]);
    let one = add(&world, &["go"], "c").await;
    assert_eq!(one.title, "container pool c");
    assert_eq!((one.updated.len(), left_out(&one)[0].0), (0, "kinhin-c"));
    let error = refusal(&world, &["go"], Some("x")).await;
    assert_eq!(error.to_string(), "no pool 'x': the config has: a, b, c, docker");
}

#[tokio::test]
async fn a_section_without_pools_is_called_container() {
    let world = World::empty();
    *world.machine.lock().unwrap() = mac();
    world.configure(&format!("{CONFIG}container: {{image: ci}}\n"));
    runs(&world, &[record("kinhin-a", &json!({"runtime": "appleContainer"}))]);
    let added = add(&world, &["go"], "container").await;
    assert_eq!(added.title, "the container image");
    assert_eq!(added.prepare_command, "kinhin image prepare --container");
    assert_eq!(added.not_updated.len(), 1);
    assert!(config(&world).contains("go"));
    let error = refusal(&world, &["go"], Some("ci")).await;
    assert_eq!(error.to_string(), "no pool 'ci': the config has: container, docker");
}

/// A Mac whose Tart has the VMs `base` and `xcode`, which are images of the config, as is `linux`.
fn macs() -> (World, Arc<FakeRunner>) {
    let world = World::empty();
    *world.machine.lock().unwrap() = mac();
    let runner = with_tart(&world, &["base", "xcode"], "");
    let given = config(&world);
    let tart = given.lines().find(|line| line.starts_with("tart_path:")).unwrap();
    world.configure(&format!(
        "runtimes: {{default: tart}}\nisolation: shared\nimage: base\nimage_updates: {{mode: off}}\naccounts: [{{name: \
         gitea, forge: gitea, scope: acme, instance: 'https://git.example.com'}}]\nimages: [{{name: xcode, labels: [x]}}, \
         {{name: linux, base_image: 'ghcr.io/cirruslabs/ubuntu:latest', labels: [l]}}]\n{tart}\n"
    ));
    (world, runner)
}

#[tokio::test(start_paused = true)]
async fn the_vms_of_an_image_get_its_tools() {
    let (world, runner) = macs();
    let mut of_project = vm("kinhin-c", "kinhin-project-1");
    of_project["phase"] = json!("busy");
    let records = [
        vm("kinhin-a", "base"),
        record("kinhin-b", &json!({"runtime": null})),
        of_project,
        vm("kinhin-x", "xcode"),
        record("kinhin-s", &json!({"runtime": "tart", "runners": 2})),
        record("kinhin-t", &json!({})),
    ];
    runs(&world, &records);
    let (result, _) = added(&world, &["yamllint"], None).await;
    let result = result.unwrap();
    assert_eq!(
        (result.title.as_str(), result.prepare_command.as_str()),
        ("image base", "kinhin image prepare")
    );
    assert_eq!(result.updated, ["kinhin-a", "kinhin-b"]);
    let project = "runs the per-project image kinhin-project-1; add the tools under that projects: entry";
    let unreachable = "its IP address is not known; it gets the tools when it is replaced from the updated image";
    assert_eq!(left_out(&result), [("kinhin-c", project), ("kinhin-s", unreachable)]);
    assert_eq!(result.image, ImageOutcome::Updated);
    assert!(
        runner
            .calls()
            .iter()
            .any(|call| call[1] == "clone" && call[2] == "base")
    );

    let same = add(&world, &["yamllint"], "base").await;
    assert!(!same.is_config_changed);
    let other = add(&world, &["yamllint"], "xcode").await;
    assert_eq!(other.title, "image xcode");
    assert_eq!(other.prepare_command, "kinhin image prepare --image xcode");
    assert_eq!(other.updated, ["kinhin-x"]);
    let images = world.workshop().0.config().unwrap().images;
    assert_eq!(images[0].toolchains.clone().unwrap().specs.unwrap(), ["yamllint"]);
}

#[tokio::test(start_paused = true)]
async fn an_image_of_linux_gets_what_linux_can_have() {
    let (world, _runner) = macs();
    let error = refusal(&world, &["react-native"], Some("linux")).await;
    assert_eq!(error.to_string(), "react-native does not install on Linux");
    let linux = add(&world, &["go"], "linux").await;
    assert_eq!(linux.title, "image linux");
    let stack = add(&world, &["react-native"], "xcode").await;
    assert!(stack.is_config_changed);
    let error = refusal(&world, &["go"], Some("nope")).await;
    assert_eq!(error.to_string(), "no pool 'nope': the config has: base, xcode, linux");
}

/// Tart that went away after the config was written.
#[tokio::test(start_paused = true)]
async fn without_a_runtime_only_the_config_changes() {
    let (world, _runner) = macs();
    std::fs::remove_file(world.folder.path().join(format!("tart{EXE_SUFFIX}"))).unwrap();
    runs(&world, &[vm("kinhin-a", "base")]);
    let (result, _) = added(&world, &["go"], None).await;
    let result = result.unwrap();
    assert_eq!((result.is_config_changed, result.not_updated.len()), (true, 1));
    assert!(!result.is_complete() && result.updated.is_empty());
}

/// The config is written, and nothing is there to do the rest.
#[tokio::test(start_paused = true)]
async fn an_engine_that_is_no_mac_has_no_vms() {
    let (world, _runner) = macs();
    world.outside.images.lock().unwrap().as_mut().unwrap().facts.os = HostOs::Linux;
    runs(&world, &[vm("kinhin-a", "base")]);
    let (result, _) = added(&world, &["go"], None).await;
    let result = result.unwrap();
    let ImageOutcome::Failed(why) = &result.image else {
        panic!("{result:?}");
    };
    assert_eq!(left_out(&result), [("kinhin-a", why.as_str())]);
}

/// The image of Docker is called `docker`, and nothing stops one of VMs from that name.
#[tokio::test(start_paused = true)]
async fn a_name_of_two_images_is_refused() {
    let (world, _runner) = macs();
    let text = config(&world).replace("name: linux", "name: docker");
    world.configure(&format!("{text}docker: {{image: runner}}\n"));
    let error = refusal(&world, &["go"], Some("docker")).await;
    assert_eq!(
        error.to_string(),
        "'docker' names both image docker and the Docker image"
    );
}

/// Changes the list of instances when the addition begins with the image.
async fn meanwhile(change: impl Fn(&World) + Sync) -> AddedTools {
    let (world, _runner) = docker();
    runs(&world, &[record("kinhin-a", &json!({}))]);
    let (workshop, _writer) = world.workshop();
    let mut progress = |line: String| {
        if line.starts_with("adding") {
            change(&world);
        }
    };
    let cancel = CancellationToken::new();
    let ids = vec!["go".to_owned()];
    let adding = workshop.add_toolchains(ids, Some("docker".to_owned()), &mut progress, &cancel);
    Box::pin(adding).await.unwrap()
}

#[tokio::test]
async fn instances_that_start_meanwhile_count_too() {
    let late = meanwhile(|world| {
        let ending = record("kinhin-a", &json!({"phase": "deleting"}));
        let booting = record("kinhin-c", &json!({"phase": "booting"}));
        runs(world, &[ending, record("kinhin-b", &json!({})), booting]);
    });
    let late = late.await;
    assert_eq!(late.updated, ["kinhin-a", "kinhin-b"]);
    let text = "still starting; run the command again once it is ready";
    assert_eq!(left_out(&late), [("kinhin-c", text)]);

    let unread = meanwhile(|world| write_state(world, "[")).await;
    assert_eq!(unread.updated, ["kinhin-a"]);
    assert_eq!(left_out(&unread)[0].0, NOBODY);
    assert!(unread.image == ImageOutcome::Updated && !unread.is_complete());
}

/// Ctrl-C at each of the steps. The config says what is wanted, and the image is as it was.
#[tokio::test]
async fn an_addition_ends_when_it_is_cancelled() {
    for step in ["kinhin-a", "run", "kinhin-b"] {
        let (world, runner) = docker();
        if step != "kinhin-b" {
            runner.on(step, [Reply::Hangs]);
        }
        runs(&world, &[record("kinhin-a", &json!({}))]);
        let (workshop, _writer) = world.workshop();
        let cancel = CancellationToken::new();
        let mut progress = |line: String| {
            if line.ends_with(step) || (step == "run" && line.starts_with("adding")) {
                cancel.cancel();
            } else if step == "kinhin-b" {
                runs(&world, &[record("kinhin-b", &json!({}))]);
            }
        };
        let ids = vec!["go".to_owned()];
        let adding = workshop.add_toolchains(ids, Some("docker".to_owned()), &mut progress, &cancel);
        let error = Box::pin(adding).await.unwrap_err();
        assert!(
            matches!(
                error,
                AddError::Cancelled {
                    is_config_changed: true
                }
            ),
            "{step}: {error}"
        );
        assert_eq!(error.category(), ErrorCategory::Runtime);
        assert_eq!(error.to_string(), "the operation was cancelled");
        assert!(config(&world).contains("go"));
    }
}
