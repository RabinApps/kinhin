//! `image` for Apple containers, on a Mac whose `container` is scripted: no real one ran these.
//! `ImageCommandContainerPoolsTests` and `ImageProvisionFlagTests`.

use std::env::consts::EXE_SUFFIX;

use kinhin_domain::{HostArch, HostOs, LinuxPlatform};
use kinhin_testkit::command::Reply;
use serde_json::json;
use tokio::sync::mpsc::unbounded_channel;

use crate::image::{Registry, failed, has_call, printed};
use crate::world::{Outcome, World};

const CONFIG: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
                      isolation: shared\nruntimes: {default: appleContainer, tart: {enabled: false}}\n";
const POOLS: &str = "container: {pools: {a: {image: one, labels: [a]}, b: {image: two, labels: [b], base_image: \
                     'debian:13', platform: linux/amd64}}}\n";
const HINT: &str = "the container builder keeps a build cache that can be large after a big base image; `kinhin image \
                    prepare --container --clean-builder` (or `container builder stop && container builder delete`) frees \
                    it\n";

/// Without that section.
const DOCKER: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
                      docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}\n";

/// A Mac with Apple's `container`, and `container` in its config.
fn mac(container: &str) -> World {
    with(&format!("{CONFIG}{container}"))
}

/// The same with this config.
fn with(config: &str) -> World {
    let mut world = crate::image::world(config);
    world.tools.facts.os = HostOs::MacOs;
    world.tools.facts.arch = HostArch::Arm64;
    let folder = world.folder.path().join("programs");
    std::fs::create_dir(&folder).unwrap();
    let program = folder.join(format!("container{EXE_SUFFIX}"));
    std::fs::write(&program, "").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&program, std::fs::Permissions::from_mode(0o755)).unwrap();
    }
    world.set("PATH", folder.to_str().unwrap());
    // The containers. Nothing runs.
    world.runner.on("--all", [Reply::says("[]")]);
    world
}

async fn prepare(world: &World, more: &[&str]) -> Outcome {
    world.run(&[&["image", "prepare", "--container"], more].concat()).await
}

#[tokio::test]
async fn an_image_is_made_for_each_pool() {
    let world = mac(POOLS);
    let made = prepare(&world, &["--all"]).await;
    let text = format!("container image ready: one\ncontainer image ready: two\n{HINT}");
    assert_eq!((made.code, made.stdout), (0, text));
    let warned = format!("warning: {}\n", LinuxPlatform::CONTAINER_EMULATION_NOTICE);
    assert_eq!(made.stderr, warned);
    assert!(has_call(&world, "build --tag one ") && has_call(&world, "build --tag two --platform linux/amd64 "));

    let made = prepare(&world, &["--pool", "a", "--clean-builder"]).await;
    let text = "container image ready: one\ncontainer builder deleted; its build cache is freed\n";
    assert_eq!(made, printed(text));
    assert!(has_call(&world, "builder delete"));
}

/// Without a pool the flags alone say what is made.
#[tokio::test]
async fn an_image_is_made_without_a_config_for_it() {
    let world = with(DOCKER);
    let ready = |name: &str| {
        printed(&format!(
            "container image ready: {name}\nset `container.image: \"{name}\"` in your config to use it\n{HINT}"
        ))
    };
    assert_eq!(prepare(&world, &[]).await, ready("kinhin-ci-linux"));
    let script = world.folder.path().join("setup.sh");
    std::fs::write(&script, "true\n").unwrap();
    let flags = ["--target", "mine", "--container-image", "debian:13", "--timeout", "2h"];
    let script = [
        "--provision-script",
        script.to_str().unwrap(),
        "--platform",
        "linux/arm64",
    ];
    assert_eq!(prepare(&world, &[&flags[..], &script].concat()).await, ready("mine"));
    assert!(has_call(&world, "build --tag mine "));
    let records = std::fs::read_to_string(world.support().join("state/baked-images.json")).unwrap();
    assert!(
        records.contains(r#""image":"container:mine","source":"debian:13""#),
        "{records}"
    );

    // The image is there all the same.
    world.runner.on(
        "builder",
        [Reply::fails(1, "busy"), Reply::fails(1, "busy"), Reply::Hangs],
    );
    let made = prepare(&world, &["--clean-builder"]).await;
    let warned = "warning: the images are ready, but the builder was not deleted: container: deleting the builder failed: \
                  busy\n";
    assert_eq!((made.code, made.stderr.as_str()), (0, warned));
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    interrupt.send(()).unwrap();
    // Everything before says something, whether the request comes early or late.
    assert_eq!(prepare(&world, &["--clean-builder"]).await.code, 130);
}

#[tokio::test]
async fn what_makes_no_sense_makes_no_image() {
    let world = mac(POOLS);
    for (more, problem) in [
        (&["--pool", "c"][..], "no container pool 'c' — the config has: a, b"),
        (
            &["--container-image", "a b"],
            "--container-image \"a b\" is not usable: must not contain spaces",
        ),
        (
            &["--platform", "windows"],
            "--platform must be linux/arm64 or linux/amd64, got \"windows\"",
        ),
        (
            &["--target=-x"],
            "--target \"-x\" is not usable: must not start with '-'",
        ),
        (&["--timeout", "5s"], "--timeout must be a duration from 1m to 1d"),
        (
            &["--all", "--target", "a"],
            "'--all' cannot be used with '--target <NAME>'",
        ),
        (&["--all", "--pool", "a"], "cannot be used with"),
        (&["--docker"], "cannot be used with"),
        (&["--linux", "--target", "a", "--from", "b"], "cannot be used with"),
    ] {
        let outcome = prepare(&world, more).await;
        assert_eq!((outcome.code, outcome.stdout.as_str()), (2, ""), "{more:?}");
        assert!(outcome.stderr.contains(problem), "{more:?}: {}", outcome.stderr);
    }
    let alone = world.run(&["image", "prepare", "--pool", "a"]).await;
    assert!(alone.stderr.contains("--container"), "{alone:?}");
    let plain = mac("container: {image: one}\n");
    let text = "--pool needs named container pools, and the config has no container.pools:";
    assert_eq!(prepare(&plain, &["--pool", "a"]).await, failed(2, text));
    let mut other = with(DOCKER);
    let text = "--all needs a container: section";
    assert_eq!(prepare(&other, &["--all"]).await, failed(2, text));
    other.tools.facts.os = HostOs::Linux;
    assert_eq!(
        prepare(&other, &[]).await,
        failed(4, "Apple containers only run on a Mac")
    );
    for world in [&world, &plain, &other] {
        assert!(!has_call(world, "build "));
    }
}

#[tokio::test]
async fn a_failed_image_ends_the_command() {
    let world = mac(POOLS);
    world.runner.on("build", [Reply::fails(1, "no space left")]);
    let text = "container image provisioning failed: container build failed: no space left";
    assert_eq!(prepare(&world, &["--pool", "a"]).await, failed(4, text));
}

const NAMES: &str = "one:latest\nold:latest\nkinhin-ci-linux:latest\n";

#[tokio::test]
async fn the_images_are_listed_and_removed() {
    let world = mac(POOLS);
    let record = |name: &str| {
        json!({"image": format!("container:{name}"), "source": "ubuntu:24.04", "digests": [], "bakedAt":
               "2026-12-01T00:00:00Z"})
    };
    let records = json!([record("one"), record("old")]);
    world.write("state/baked-images.json", &records.to_string());
    world.runner.on("--quiet", [Reply::says(NAMES)]);
    let shown = world.run(&["image", "list", "--runtime", "container"]).await;
    let text = "container images:\n  3 image(s)\n  kinhin-ci-linux:latest  local    —\n  old:latest              local    \
                —\n  one:latest              base     —\n  two                     base     not built  run: kinhin image \
                prepare --container --pool b\n\ndelete one with: kinhin image delete <name>\n";
    assert_eq!(shown, printed(text));
    let listed = world
        .run(&["image", "list", "--json", "--runtime", "container"])
        .await
        .json();
    let row = json!({"name": "old:latest", "present": true, "required": false, "role": "local", "runtime": "container",
                     "stale": false, "usedBy": []});
    assert_eq!(listed["images"][1], row);

    let shown = world.run(&["image", "delete", "one"]).await;
    let warned = "warning: 'one:latest' is a configured image — rebuild it with `kinhin image prepare --container --pool \
                  a` before the fleet runs again\n";
    assert!(shown.stderr.ends_with(warned), "{shown:?}");
    let pruned = world.run(&["image", "prune", "--yes"]).await;
    let text = "pruning 1 unused image(s):\n  old:latest  (container, local)\ndeleted 1 image(s): old:latest\n";
    assert_eq!((pruned.code, pruned.stdout.as_str()), (0, text), "{pruned:?}");
    assert!(has_call(&world, "image delete old:latest"));
}

/// The command that makes a missing image depends on what the config says about it.
#[tokio::test]
async fn a_missing_image_says_how_to_make_it() {
    for (image, remedy) in [
        ("kinhin-ci-linux", "kinhin image prepare --container\n"),
        ("mine", "kinhin image prepare --container --target mine\n"),
    ] {
        let world = mac(&format!("container: {{image: {image}}}\n"));
        let shown = world.run(&["image", "list", "--runtime", "container"]).await;
        assert!(shown.stdout.ends_with(&format!("run: {remedy}")), "{shown:?}");
    }
}

#[tokio::test]
async fn an_image_gets_the_newer_base() {
    let registry = Registry::new().await;
    registry.publish("a").await;
    registry.publish("b").await;
    registry.publish("b").await;
    let world = mac(&format!(
        "container: {{image: one, base_image: '{}'}}\n",
        registry.reference
    ));
    let first = world.run(&["image", "update"]).await;
    assert!(
        first.stdout.starts_with("container:one: no earlier bake was recorded"),
        "{first:?}"
    );
    let second = world.run(&["image", "update", "--apply", "--image", "one"]).await;
    assert!(
        second
            .stdout
            .ends_with("rebuilding container:one…\nimage ready: container:one\n"),
        "{second:?}"
    );
    assert!(has_call(&world, "build --tag one "));

    let (old, new) = ("a".repeat(64), "b".repeat(64));
    let base = &registry.reference;
    let back = world.run(&["image", "rollback"]).await;
    let text = format!(
        "rebuilding container:one from {base} at sha256:{old}…\nimage ready: container:one\nto stay on this version, pin \
         it: base_image: \"{base}@sha256:{old}\"\n"
    );
    assert_eq!(back, printed(&text));
    let records = std::fs::read_to_string(world.support().join("state/baked-images.json")).unwrap();
    assert!(
        records.contains(&format!(r#"["sha256:{old}","sha256:{new}"]"#)),
        "{records}"
    );
    world.runner.on("build", [Reply::fails(1, "no space left")]);
    let broken = world.run(&["image", "rollback"]).await;
    assert_eq!(broken.code, 4, "{broken:?}");
    assert!(broken.stderr.contains("no space left"), "{broken:?}");
    let unknown = world.run(&["image", "rollback", "--image", "two"]).await;
    assert_eq!(unknown, failed(2, "'two' is not an image that the config names"));
}
