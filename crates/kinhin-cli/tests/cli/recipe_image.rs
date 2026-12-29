//! `recipe` with finished images, against the service's stand-in and a stand-in for Docker. `RecipeImageCommandTests`

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_core::command::Command;
use kinhin_domain::HostOs;
use kinhin_testkit::command::{FakeRunner, Reply};
use serde_json::json;
use tokio::sync::mpsc::unbounded_channel;

use crate::recipe::docker::{Docker, Image, Parts, layer};
use crate::recipe::service::{Service, TOKEN, hash};
use crate::recipe::{printed, read, run};
use crate::world::World;

const START: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
                     isolation: shared\n";
const CONFIG: &str = "docker: {image: kinhin-ci, base_image: 'ubuntu:24.04', platform: linux/amd64}\n";
const NAME: &str = "kinhin-ci:latest";

/// A Linux machine that is signed in and has a Docker with these images of the name in the config.
fn machine(config: &str, image: Option<Image>) -> (World, Docker) {
    let mut world = crate::image::world(&format!("{START}{config}"));
    world.set("KINHIN_PRO_TOKEN", TOKEN);
    let docker = Docker::default();
    if let Some(image) = image {
        docker.put(NAME, &image);
    }
    world.runner.on("image", [docker.reply()]);
    (world, docker)
}

fn image(files: &[(&str, &str)]) -> Image {
    Parts::of(vec![layer(files)]).image()
}

fn tool() -> Image {
    image(&[("opt/tool", "hello")])
}

/// What it said when it failed with this code.
async fn failed(world: &World, service: &Service, code: u8, arguments: &[&str]) -> String {
    let outcome = run(world, service, arguments).await;
    assert_eq!(outcome.code, code, "{outcome:?}");
    outcome.stderr
}

const SAVE: [&str; 4] = ["save", "ci", "--docker", "--with-image"];

#[tokio::test]
async fn an_image_saved_on_one_machine_is_used_on_another() {
    let service = Service::start().await;
    let (first, _) = machine(CONFIG, Some(tool()));
    let saved = printed(&first, &service, &SAVE).await;
    for part in [
        "saved 'ci' as version 1",
        "reading the image kinhin-ci",
        "checking what is in its 1 layer(s)",
        "uploaded: 0% of ",
        "uploaded: 100% of ",
        "kinhin recipe use ci --download",
    ] {
        assert!(saved.contains(part), "{part}: {saved}");
    }
    let list = printed(&first, &service, &["list"]).await;
    assert!(list.contains("IMAGE") && list.contains(" B "), "{list}");
    let shown = printed(&first, &service, &["show", "ci"]).await;
    assert!(shown.contains("for linux/amd64, uploaded by Sam"), "{shown}");

    let (mut second, docker) = machine("image: main\n", None);
    second.tools.facts.os = HostOs::MacOs;
    second.is_interactive = true;
    second.answers = "n\n".to_owned();
    let before = read(&second, "config.yaml");
    let outcome = run(&second, &service, &["use", "ci", "--download"]).await;
    assert_eq!(outcome.code, 0, "{outcome:?}");
    assert!(
        outcome.stdout.contains("adds      the image kinhin-ci:latest: "),
        "{outcome:?}"
    );
    let all = format!("{}{}", outcome.stdout, outcome.stderr);
    assert!(all.contains("built on another machine"), "{all}");
    assert_eq!(docker.image(NAME), None);
    assert_eq!(read(&second, "config.yaml"), before);

    second.answers = "y\n".to_owned();
    let used = printed(&second, &service, &["use", "ci", "--download"]).await;
    assert!(
        used.contains("downloaded: 100% of ") && used.contains("loading the image kinhin-ci:latest"),
        "{used}"
    );
    assert!(docker.image(NAME).is_some());
    assert!(read(&second, "config.yaml").contains("kinhin-ci"));
    let again = printed(&second, &service, &["use", "ci", "--download"]).await;
    assert!(again.contains("keeps     the image kinhin-ci:latest"), "{again}");
    let state = std::fs::read_dir(second.support().join("state")).unwrap();
    let left = state.map(|entry| entry.unwrap().file_name().into_string().unwrap());
    assert!(left.into_iter().all(|name| !name.starts_with("image-transfer")));
}

#[tokio::test]
async fn another_image_of_that_name_is_replaced_only_after_a_yes() {
    let service = Service::start().await;
    printed(&machine(CONFIG, Some(tool())).0, &service, &SAVE).await;
    let mine = Some(image(&[("mine", "x")]));
    let (mut second, docker) = machine(CONFIG, mine.clone());
    second.is_interactive = true;
    second.answers = "n\n".to_owned();
    let asked = printed(&second, &service, &["use", "ci", "--download"]).await;
    assert!(asked.contains("REPLACES  the image kinhin-ci:latest"), "{asked}");
    assert!(asked.contains("Replace what is there"), "{asked}");
    assert_eq!(docker.image(NAME), mine);
    printed(&second, &service, &["use", "ci", "--download", "--yes"]).await;
    assert_ne!(docker.image(NAME), mine);
}

#[tokio::test]
async fn an_image_that_must_stay_here_saves_nothing() {
    let service = Service::start().await;
    let allowed = [&SAVE[..], &["--allow-secrets"]].concat();
    let (apple, _) = machine(CONFIG, Some(image(&[("root/MacOSX15.sdk/SDKSettings.json", "{}")])));
    let refused = failed(&apple, &service, 1, &allowed).await;
    assert!(refused.contains("/root/MacOSX15.sdk"), "{refused}");
    let (secret, _) = machine(CONFIG, Some(image(&[("root/dist.p12", "x")])));
    let refused = failed(&secret, &service, 1, &SAVE).await;
    assert!(refused.contains("add --allow-secrets"), "{refused}");
    let missing = failed(&machine(CONFIG, None).0, &service, 1, &SAVE).await;
    assert!(missing.contains("kinhin image prepare --docker"), "{missing}");
    assert!(!service.take_asked().iter().any(|asked| asked.starts_with('P')));

    let outcome = run(&secret, &service, &allowed).await;
    assert_eq!(outcome.code, 0, "{outcome:?}");
    assert!(outcome.stderr.contains("as you asked: /root/dist.p12"), "{outcome:?}");
}

#[tokio::test]
async fn only_container_images_are_uploaded() {
    let service = Service::start().await;
    let (mut mac, _) = machine(
        "image: main\nbase_image: ghcr.io/cirruslabs/macos-tahoe-xcode:latest\n",
        None,
    );
    mac.tools.facts.os = HostOs::MacOs;
    let error = failed(&mac, &service, 1, &["save", "x", "--with-image"]).await;
    assert!(error.contains("only the recipe is saved"), "{error}");
    printed(&mac, &service, &["save", "x"]).await;
    let error = failed(&mac, &service, 2, &["use", "x", "--download", "--yes"]).await;
    assert!(error.contains("Use --build"), "{error}");
}

/// A config that kinhin cannot change by itself has to have the image first.
#[tokio::test]
async fn nothing_is_downloaded_for_a_config_that_is_changed_by_hand() {
    let service = Service::start().await;
    printed(&machine(CONFIG, Some(tool())).0, &service, &SAVE).await;
    let (world, docker) = machine("docker: {image: another}\n", None);
    let outcome = run(&world, &service, &["use", "ci", "--download", "--yes"]).await;
    assert_eq!(outcome.code, 0, "{outcome:?}");
    assert!(outcome.stderr.contains("nothing was downloaded"), "{outcome:?}");
    assert!(
        outcome.stdout.ends_with("then run the same command again\n"),
        "{outcome:?}"
    );
    assert_eq!(docker.image(NAME), None);
}

#[tokio::test]
async fn a_full_storage_says_what_was_saved_and_what_to_do() {
    let service = Service::start().await;
    let (world, _) = machine(CONFIG, Some(tool()));
    service.limit(100);
    let error = failed(&world, &service, 4, &SAVE).await;
    for part in [
        "saved as version 1",
        "It uses 0 B of 100 B",
        "kinhin recipe delete NAME --image",
        "Run the same command again",
    ] {
        assert!(error.contains(part), "{part}: {error}");
    }
    assert_eq!(service.content("ci"), None);
    service.limit(1 << 30);
    let saved = printed(&world, &service, &SAVE).await;
    assert!(saved.contains("'ci' is unchanged; version 1"), "{saved}");
    assert!(service.content("ci").is_some());
}

#[tokio::test]
async fn deleting_an_image_keeps_the_recipe() {
    let service = Service::start().await;
    let (mut world, _) = machine(CONFIG, Some(tool()));
    printed(&world, &service, &SAVE).await;
    failed(&world, &service, 2, &["delete", "ci", "--version", "1", "--yes"]).await;
    let unknown = ["delete", "ci", "--image", "--version", "7", "--yes"];
    let error = failed(&world, &service, 1, &unknown).await;
    assert!(error.contains("no version 7"), "{error}");
    world.is_interactive = true;
    world.answers = "n\n".to_owned();
    let kept = printed(&world, &service, &["delete", "ci", "--image"]).await;
    assert!(
        kept.contains("Delete the finished image of 'ci', version 1 (") && kept.ends_with("nothing was deleted\n"),
        "{kept}"
    );
    assert!(service.content("ci").is_some());
    let deleted = printed(&world, &service, &["delete", "ci", "--image", "--yes"]).await;
    assert_eq!(
        deleted,
        "deleted the finished image of 'ci', version 1. The recipe stays\n"
    );
    assert_eq!(service.content("ci"), None);
    let error = failed(&world, &service, 1, &["delete", "ci", "--image", "--yes"]).await;
    assert!(error.contains("version 1 of 'ci' has no finished image"), "{error}");
    let error = failed(&world, &service, 4, &["use", "ci", "--download", "--yes"]).await;
    assert!(error.contains("kinhin recipe save ci --with-image"), "{error}");
    failed(&world, &service, 2, &["use", "ci", "--download", "--build"]).await;
}

#[tokio::test]
async fn json_stays_one_document() {
    let service = Service::start().await;
    let (world, _) = machine(CONFIG, Some(tool()));
    let saved = run(&world, &service, &[&SAVE[..], &["--json"]].concat()).await.json();
    assert_eq!(saved["image"]["platform"], "linux/amd64");
}

/// Every request that a command makes, one after the other, is refused.
#[tokio::test]
async fn a_request_that_is_refused_ends_the_command() {
    let service = Service::start().await;
    let (mut world, docker) = machine(CONFIG, Some(tool()));
    world.answers = format!("{TOKEN}\n");
    let no = json!({ "error": { "code": "FORBIDDEN", "message": "Not you." } });
    for arguments in [
        &["save", "ci", "--docker", "--with-image", "--force"][..],
        &["list"],
        &["show", "ci"],
        &["show", "ci", "--versions"],
        &["use", "ci", "--download", "--yes"],
        &["login", "--token-stdin"],
        &["delete", "ci", "--image", "--yes"],
        &["delete", "ci", "--yes"],
    ] {
        for good in 0.. {
            docker.put(NAME, &tool());
            printed(&world, &service, &SAVE).await;
            // So that there is something to download.
            docker.put(NAME, &image(&[("mine", "x")]));
            if arguments[0] == "save" {
                service.chunks(BTreeMap::clear);
            }
            service.twist(good, 403, &no);
            let outcome = run(&world, &service, arguments).await;
            if service.untwist() {
                assert!(good > 0 && outcome.code == 0, "{arguments:?}: {outcome:?}");
                break;
            }
            assert!(
                outcome.code != 0 && outcome.stderr.contains("Not you."),
                "{arguments:?} {good}: {outcome:?}"
            );
        }
    }
}

#[tokio::test]
async fn an_image_needs_its_runtime() {
    let service = Service::start().await;
    printed(&machine(CONFIG, Some(tool())).0, &service, &SAVE).await;
    let (mut world, _) = machine(CONFIG, None);
    world.set("KINHIN_DOCKER_PATH", "/no/docker");
    for arguments in [&SAVE[..], &["use", "ci", "--download", "--yes"]] {
        let error = failed(&world, &service, 4, arguments).await;
        assert!(error.to_lowercase().contains("docker"), "{error}");
    }
}

#[tokio::test]
async fn an_interrupt_ends_a_download() {
    let service = Service::start().await;
    printed(&machine(CONFIG, Some(tool())).0, &service, &SAVE).await;
    let (mut world, docker) = machine(CONFIG, None);
    world.runner = Arc::new(FakeRunner::new());
    let (interrupt, interrupts) = unbounded_channel();
    let reply = docker.reply();
    let slow = move |command: &Command| {
        if command.arguments.contains(&"load".to_owned()) {
            interrupt.send(()).unwrap();
            return Reply::Hangs;
        }
        reply.clone()
    };
    world.runner.on("image", [Reply::does(slow)]);
    *world.interrupts.lock().unwrap() = Some(interrupts);
    let before = read(&world, "config.yaml");
    let ended = run(&world, &service, &["use", "ci", "--download", "--yes"]).await;
    assert_eq!(ended.code, 130, "{ended:?}");
    assert_eq!(read(&world, "config.yaml"), before);
}

#[tokio::test]
async fn an_image_of_apple_container_moves_too() {
    let service = Service::start().await;
    let config = format!("{START}container: {{image: kinhin-ci, base_image: 'ubuntu:24.04', platform: linux/amd64}}\n");
    let mut mac = crate::container_image::with(&config);
    mac.set("KINHIN_PRO_TOKEN", TOKEN);
    let runtime = Docker::default();
    runtime.put(NAME, &tool());
    mac.runner.on("image", [runtime.reply()]);
    // It was made before the config listed a toolchain.
    let record = json!([{
        "image": "container:kinhin-ci", "source": "ubuntu:24.04", "digests": [], "bakedAt": "2026-12-01T00:00:00Z",
        "toolchains": ["go"],
    }]);
    mac.write("state/baked-images.json", &record.to_string());
    let saved = run(&mac, &service, &["save", "ci", "--container", "--with-image"]).await;
    assert_eq!(saved.code, 0, "{saved:?}");
    assert!(saved.stderr.contains("was built with other toolchains"), "{saved:?}");
    let used = printed(&mac, &service, &["use", "ci", "--download", "--yes"]).await;
    assert!(used.contains("the image kinhin-ci:latest"), "{used}");
}

#[tokio::test]
async fn a_config_that_changes_during_a_download_is_left_alone() {
    let service = Service::start().await;
    // Large enough that some steps are less than a tenth, and with a second layer.
    let long: String = (0..60).map(|number| hash(&[number])).collect();
    let parts = Parts::of(vec![
        layer(&[("long", &long.repeat(40))]),
        layer(&[("opt/tool", "hello")]),
    ]);
    let (first, _) = machine(CONFIG, Some(parts.image()));
    let saved = printed(&first, &service, &SAVE).await;
    assert!(saved.contains("checking what is in its 2 layer(s)"), "{saved}");
    let (mut world, docker) = machine(CONFIG, None);
    world.runner = Arc::new(FakeRunner::new());
    let (config, reply) = (world.support().join("config.yaml"), docker.reply());
    let change = move |command: &Command| {
        if command.arguments.contains(&"load".to_owned()) {
            std::fs::write(&config, START).unwrap();
        }
        reply.clone()
    };
    world.runner.on("image", [Reply::does(change)]);
    let ended = run(&world, &service, &["use", "ci", "--download", "--yes"]).await;
    assert!(ended.code != 0 && ended.stderr.contains("changed"), "{ended:?}");
    assert_eq!(read(&world, "config.yaml"), START);
}

#[tokio::test]
async fn an_image_is_deleted_only_after_a_yes() {
    let service = Service::start().await;
    let (world, _) = machine(CONFIG, Some(tool()));
    printed(&world, &service, &SAVE).await;
    let ended = run(&world, &service, &["delete", "ci", "--image"]).await;
    assert_ne!(ended.code, 0, "{ended:?}");
    assert!(service.content("ci").is_some());
}
