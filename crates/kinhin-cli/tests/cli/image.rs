//! `image` for Docker, over a scripted `docker` command and a registry of its own. `ImageCommandTests`, `ImageListCommandTests`,
//! `ImageDeleteCommandTests`, `ImagePruneCommandTests` and `ImageUpdateCommandTests`.

use std::env::consts::EXE_SUFFIX;

use kinhin_domain::{HostArch, HostOs};
use kinhin_testkit::command::Reply;
use serde_json::json;
use tokio::sync::mpsc::unbounded_channel;
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::{Outcome, World};

/// `docker.image` is `mine`. `more` is more of that section, and `rest` is more of the file.
fn config(more: &str, rest: &str) -> String {
    format!(
        "accounts: [{{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}}]\ndocker: \
         {{image: mine{more}}}\nruntimes: {{default: docker, tart: {{enabled: false}}}}\nisolation: shared\n{rest}"
    )
}

/// A machine with a Docker, a token and `config`.
pub fn world(config: &str) -> World {
    let mut world = World::new();
    let docker = world.folder.path().join(format!("docker{EXE_SUFFIX}"));
    std::fs::write(&docker, "").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&docker, std::fs::Permissions::from_mode(0o755)).unwrap();
    }
    if world.tools.facts.os == HostOs::MacOs {
        // `vm_image` is about a Mac, which also has the images of Tart.
        world.tools.facts.os = HostOs::Linux;
    }
    world.set("KINHIN_DOCKER_PATH", docker.to_str().unwrap());
    world.set("KINHIN_TOKEN_GITEA", "a-token");
    world.write("config.yaml", config);
    world
}

/// The commands of Docker, each as one line.
fn calls(world: &World) -> Vec<String> {
    world.runner.calls().iter().map(|call| call[1..].join(" ")).collect()
}

pub fn has_call(world: &World, part: &str) -> bool {
    calls(world).iter().any(|call| call.contains(part))
}

pub fn printed(stdout: &str) -> Outcome {
    Outcome {
        code: 0,
        stdout: stdout.to_owned(),
        stderr: String::new(),
    }
}

pub fn failed(code: u8, stderr: &str) -> Outcome {
    Outcome {
        code,
        stdout: String::new(),
        stderr: format!("kinhin: {stderr}\n"),
    }
}

/// A registry with an image.
pub struct Registry {
    server: MockServer,
    pub reference: String,
}

impl Registry {
    pub async fn new() -> Self {
        let server = MockServer::start().await;
        let token = ResponseTemplate::new(200).set_body_string(r#"{"token":"t0k"}"#);
        Mock::given(path("/token")).respond_with(token).mount(&server).await;
        let reference = format!("{}/me/base:24", server.address());
        Self { server, reference }
    }

    /// The next answer for the image.
    async fn serve(&self, answer: ResponseTemplate) {
        let image = Mock::given(path("/v2/me/base/manifests/24")).respond_with(answer);
        image.up_to_n_times(1).mount(&self.server).await;
    }

    pub async fn publish(&self, version: &str) {
        let digest = format!("sha256:{}", version.repeat(64));
        self.serve(ResponseTemplate::new(200).insert_header("Docker-Content-Digest", digest))
            .await;
    }

    fn config(&self, rest: &str) -> String {
        config(&format!(", base_image: '{}'", self.reference), rest)
    }
}

fn native() -> HostArch {
    kinhin_core::host::facts().arch
}

const fn own_platform(arch: HostArch) -> (&'static str, &'static str) {
    match arch {
        HostArch::Arm64 => ("linux/arm64", "linux/amd64"),
        HostArch::X86_64 => ("linux/amd64", "linux/arm64"),
    }
}

#[tokio::test]
async fn an_image_is_made_as_the_config_says() {
    let world = world(&config(", base_image: 'debian:13'", ""));
    let expected = "docker image ready: kinhin-ci-linux\nset `docker.image: \"kinhin-ci-linux\"` in your config to use \
                    it\n";
    assert_eq!(world.run(&["image", "prepare", "--docker"]).await, printed(expected));
    let (own, _) = own_platform(native());
    assert!(has_call(&world, &format!("--platform {own}")) && has_call(&world, "debian:13"));
}

/// `ImageCommandTests` about the flags.
#[tokio::test]
async fn a_flag_wins_over_the_config() {
    let world = world(&config("", ""));
    let script = world.folder.path().join("setup.sh");
    std::fs::write(&script, "true\n").unwrap();
    let mut command = vec![
        "image",
        "prepare",
        "--docker",
        "--docker-image",
        " debian:12 ",
        "--target",
        "other",
    ];
    command.extend([
        "--platform",
        "arm64",
        "--timeout",
        "2h",
        "--provision-script",
        script.to_str().unwrap(),
    ]);
    let made = world.run(&command).await;
    assert!(made.stdout.starts_with("docker image ready: other\n"), "{made:?}");
    assert!(has_call(&world, "--platform linux/arm64") && has_call(&world, "debian:12"));
}

#[tokio::test]
async fn a_foreign_platform_comes_with_a_warning() {
    let world = world(&config("", ""));
    let (own, other) = own_platform(native());
    for (platform, warns) in [(own, false), (other, true)] {
        let made = world
            .run(&["image", "prepare", "--docker", "--platform", platform])
            .await;
        assert_eq!(made.code, 0);
        assert_eq!(made.stderr.contains(" runs under emulation on "), warns);
    }
}

/// What the config says about an image that is not there is how to get it.
#[tokio::test]
async fn a_missing_image_for_windows_is_made_or_pulled() {
    let microsoft = "mcr.microsoft.com/windows/servercore:ltsc2022";
    for (image, remedy) in [
        ("kinhin-ci-windows", "kinhin image prepare --docker"),
        (microsoft, "docker pull mcr.microsoft.com/windows/servercore:ltsc2022"),
    ] {
        let config = config(", platform: windows/amd64", "").replace("image: mine", &format!("image: '{image}'"));
        assert!(config.contains(image), "{config}");
        let listed = world(&config).run(&["image", "list"]).await;
        assert!(listed.stdout.contains(&format!("run: {remedy}\n")), "{listed:?}");
    }
}

#[tokio::test]
async fn an_image_for_windows_has_a_name_and_a_base_of_its_own() {
    let world = world(&config(", base_image: 'debian:12'", ""));
    let command = ["image", "prepare", "--docker", "--platform", "windows/amd64"];
    let made = world.run(&command).await;
    assert!(
        made.stdout.starts_with("docker image ready: kinhin-ci-windows\n"),
        "{made:?}"
    );
    assert_eq!(made.stderr, "");
    assert!(has_call(
        &world,
        "mcr.microsoft.com/windows/servercore:ltsc2022 powershell"
    ));
}

#[tokio::test]
async fn a_flag_that_makes_no_sense_runs_nothing() {
    let world = world(&config("", ""));
    for (flag, value, problem) in [
        (
            "--docker-image",
            "a b",
            "--docker-image \"a b\" is not usable: must not contain spaces",
        ),
        ("--target", "", "--target \"\" is not usable: must not be empty"),
        (
            "--platform",
            "vax",
            "--platform must be linux/arm64, linux/amd64 or windows/amd64, got \"vax\"",
        ),
        (
            "--timeout",
            "5s",
            "--timeout must be a duration from 1m to 1d, such as 45m or 2h, got \"5s\"",
        ),
    ] {
        let outcome = world.run(&["image", "prepare", "--docker", flag, value]).await;
        assert_eq!(outcome, failed(2, problem));
    }
    assert!(calls(&world).is_empty());
}

#[tokio::test]
async fn what_docker_refuses_is_a_failure_of_the_runtime() {
    let world = world(&config("", ""));
    world.runner.on("run", [Reply::fails(125, "no space left")]);
    world.runner.on("images", [Reply::fails(1, "it sleeps")]);
    let made = world.run(&["image", "prepare", "--docker"]).await;
    assert_eq!(made.code, 4);
    assert!(made.stderr.contains("no space left"), "{made:?}");
    for command in [&["image", "delete", "ci"][..], &["image", "prune"]] {
        let outcome = world.run(command).await;
        assert_eq!((outcome.code, outcome.stdout.as_str()), (4, ""), "{command:?}");
        assert!(outcome.stderr.contains("it sleeps"));
    }
    let listed = world.run(&["image", "list"]).await;
    assert_eq!(listed.code, 0);
    assert!(
        listed.stdout.starts_with("docker images:\n  not listed — "),
        "{listed:?}"
    );
    let listed = world.run(&["image", "list", "--json"]).await.json();
    assert_eq!(listed["images"], json!([]));
    assert!(listed["unavailable"]["docker"].as_str().unwrap().contains("it sleeps"));
}

#[tokio::test]
async fn a_config_that_is_wrong_ends_every_command() {
    let mut world = world("docker: {image: ''}");
    for command in [
        &["image", "prepare", "--docker"][..],
        &["image", "update"],
        &["image", "list"],
        &["image", "delete", "ci"],
        &["image", "prune"],
        &["image", "rollback"],
    ] {
        assert_eq!(world.run(command).await.code, 3, "{command:?}");
    }
    world.is_deaf = true;
    let deaf = world.run(&["image", "list"]).await;
    assert!(deaf.stderr.starts_with("kinhin: cannot listen for signals: "));
    world.is_deaf = false;
    world.set("KINHIN_INSTANCE_PREFIX", "-");
    assert_ne!(world.run(&["image", "list"]).await.code, 0);
}

/// Ctrl-C while Docker works, or while a registry is asked.
#[tokio::test]
async fn a_request_to_end_leaves_everything_as_it_was() {
    let registry = Registry::new().await;
    let slow = || ResponseTemplate::new(200).set_delay(std::time::Duration::from_hours(1));
    let world = world(&registry.config(""));
    world.runner.on("run", [Reply::Hangs]);
    world.runner.on("images", [Reply::Hangs]);
    for command in [
        &["image", "prepare", "--docker"][..],
        &["image", "list"],
        &["image", "update"],
        &["image", "digest", &registry.reference],
    ] {
        registry.server.reset().await;
        Mock::given(path("/token"))
            .respond_with(slow())
            .mount(&registry.server)
            .await;
        let (interrupt, interrupts) = unbounded_channel();
        *world.interrupts.lock().unwrap() = Some(interrupts);
        interrupt.send(()).unwrap();
        let ended = world.run(command).await;
        assert_eq!((ended.code, ended.stdout.as_str()), (130, ""), "{command:?}");
        assert_eq!(ended.stderr, "cancelled — the images are as they were\n");
    }
}

/// `RegistryDigestResolverTests` and `ImageCommand.runDigest`
#[tokio::test]
async fn a_digest_can_be_pinned() {
    let registry = Registry::new().await;
    let world = World::new();
    let reference = registry.reference.as_str();
    let pinned = format!("{reference}@sha256:{}", "a".repeat(64));
    for command in [
        &["image", "digest", reference][..],
        &["image", "digest", "--ref", reference],
    ] {
        registry.publish("a").await;
        let expected = format!("{pinned}\npin it: base_image: \"{pinned}\"\n");
        assert_eq!(world.run(command).await, printed(&expected));
    }
    registry.serve(ResponseTemplate::new(500)).await;
    let text = format!("could not resolve a digest for {reference}: registry answered HTTP 500");
    assert_eq!(world.run(&["image", "digest", reference]).await, failed(4, &text));
    registry.serve(ResponseTemplate::new(401)).await;
    let refused = world.run(&["image", "digest", reference]).await;
    assert_eq!(refused.code, 4);
    assert!(refused.stderr.contains("is not a public image on "), "{refused:?}");
    let text = "'a b' is not a usable image reference: must not contain spaces";
    assert_eq!(world.run(&["image", "digest", "a b"]).await, failed(2, text));
    let text = "'a@sha256:b' is already digest-pinned — there is nothing to resolve";
    assert_eq!(world.run(&["image", "digest", "a@sha256:b"]).await, failed(2, text));
}

#[tokio::test]
async fn an_image_is_made_again_from_a_newer_version() {
    let registry = Registry::new().await;
    let world = world(&registry.config(""));
    let update = ["image", "update"];
    registry.publish("a").await;
    let text = "docker:mine: no earlier bake was recorded, so sha256:aaaaaaaaaaaa is now the baseline\n";
    assert_eq!(world.run(&update).await, printed(text));
    registry.publish("a").await;
    let text = "docker:mine: up to date (sha256:aaaaaaaaaaaa)\n";
    assert_eq!(
        world.run(&[&update[..], &["--check", "--all"]].concat()).await,
        printed(text)
    );

    let newer = "docker:mine: newer version available (baked sha256:aaaaaaaaaaaa, registry sha256:bbbbbbbbbbbb)\n";
    registry.publish("b").await;
    let text = format!("{newer}run `kinhin image update --apply` to rebuild docker:mine\n");
    assert_eq!(world.run(&update).await, printed(&text));
    let apply = [&update[..], &["--apply"]].concat();
    for version in ["b", "b"] {
        registry.publish(version).await;
    }
    let text = format!("{newer}rebuilding docker:mine…\nimage ready: docker:mine\n");
    assert_eq!(world.run(&apply).await, printed(&text));
    assert!(has_call(&world, &format!("{}@sha256:bbbb", registry.reference)));

    // Docker breaks down in the middle.
    world.runner.on("run", [Reply::fails(1, "no space left")]);
    for version in ["c", "c"] {
        registry.publish(version).await;
    }
    assert_eq!(world.run(&apply).await.code, 4);

    registry.serve(ResponseTemplate::new(401)).await;
    let outcome = world.run(&update).await;
    assert!(outcome.stdout.starts_with("docker:mine: not tracked: "), "{outcome:?}");
    registry.serve(ResponseTemplate::new(500)).await;
    let outcome = world.run(&update).await;
    assert!(
        outcome.stdout.starts_with("docker:mine: could not check: "),
        "{outcome:?}"
    );
}

#[tokio::test]
async fn an_image_that_is_not_followed_is_only_looked_at_by_name() {
    let registry = Registry::new().await;
    let world = world(&registry.config("image_updates: {mode: off}\n"));
    let nothing = printed("no image has a registry source that can move (all are off or pinned)\n");
    assert_eq!(world.run(&["image", "update"]).await, nothing);
    for name in ["mine", "docker:mine"] {
        registry.publish("a").await;
        let looked = world.run(&["image", "update", "--image", name]).await;
        assert!(looked.stdout.starts_with("docker:mine: "), "{looked:?}");
    }
    let text = "'other' has nothing to check: it is not a configured image, or its base_image is pinned to a digest \
                or the name of a local VM";
    assert_eq!(
        world.run(&["image", "update", "--image", "other"]).await,
        failed(2, text)
    );
    world.write("config.yaml", &config(", base_image: 'a@sha256:b'", ""));
    assert_eq!(world.run(&["image", "update"]).await, nothing);
}

/// What Docker has: the image of the runners, one that kinhin made before, one that runs and one of somebody else.
pub fn stock(world: &World) {
    let images = "mine:latest\t650MB\nold:latest\t2.5GB\nbusy:latest\t1GB\nnginx:latest\t?\n";
    world.runner.on("images", [Reply::says(images)]);
    let users = "one\tbusy\ntwo\tbusy\nthree\tbusy\nfour\tbusy\n";
    world.runner.on("ps", [Reply::says(users)]);
    let record = |name: &str| {
        json!({"image": format!("docker:{name}"), "source": "ubuntu:24.04", "digests": ["sha256:aa"],
               "bakedAt": "2026-12-01T00:00:00Z", "toolchains": ["go", "node@22"]})
    };
    let records = json!([record("mine"), record("old"), record("busy")]);
    world.write("state/baked-images.json", &records.to_string());
}

/// Images are told apart by what they run when nobody says anything.
pub fn is_idle(world: &World) {
    let idle = Reply::says(r#"["/bin/sh","-c","while true; do sleep 3600; done"]"#);
    world.runner.on("{{json .Config.Cmd}}", [idle]);
}

#[tokio::test]
async fn the_images_are_listed() {
    let world = world(&config("", ""));
    let users = "one\tbusy\ntwo\tbusy\nthree\tbusy\nfour\tbusy\nfive\tnginx\n";
    let nobody = || Reply::says("");
    world.runner.on("ps", [nobody(), nobody(), Reply::says(users)]);
    let empty = "docker images:\n  mine  base     not built  run: kinhin image prepare --docker --target mine\n";
    assert_eq!(world.run(&["image", "list"]).await, printed(empty));
    let empty = world.run(&["image", "list", "--json"]).await.json();
    let missing = json!({"name": "mine", "present": false, "required": false, "role": "base", "runtime": "docker",
                         "stale": false, "usedBy": []});
    let expected = json!({"images": [missing], "totalGB": {}, "unavailable": {}, "usageUnknown": {}});
    assert_eq!(empty, expected);

    stock(&world);
    let expected = "docker images:\n  4 images, 5 GB total\n  mine:latest   base     1 GB       baked go, node@22\n  \
                    old:latest    local    3 GB       baked go, node@22\n  busy:latest   local    1 GB       baked go, \
                    node@22 · in use by 4 runners: one, two, three, …\n  nginx:latest  local    —          in use by \
                    1 runner: five\n\ndelete one with: \
                    kinhin image delete <name>\n";
    assert_eq!(world.run(&["image", "list"]).await, printed(expected));
    let listed = world
        .run(&["image", "list", "--json", "--runtime", "docker"])
        .await
        .json();
    assert_eq!(listed["totalGB"], json!({"docker": 5}));
    let busy = json!({"name": "busy:latest", "present": true, "required": false, "role": "local", "runtime": "docker",
                      "sizeGB": 1, "stale": false, "toolchains": ["go", "node@22"],
                      "usedBy": ["one", "two", "three", "four"]});
    assert_eq!(listed["images"][2], busy);
}

#[tokio::test]
async fn images_are_deleted_by_name() {
    let world = world(&config("", ""));
    stock(&world);
    let shown = world.run(&["image", "delete", "mine", "nginx"]).await;
    let expected = "would delete 2 images:\n  mine:latest  (docker, base)\n  nginx:latest  (docker, local)\n\nnothing was \
                    deleted; re-run with --yes to remove the above (stop the fleet first: kinhin stop)\n";
    assert_eq!((shown.code, shown.stdout.as_str()), (0, expected));
    let warning = "warning: 'mine:latest' is a configured image — rebuild it with `kinhin image prepare --docker \
                   --target mine` before the fleet runs again\n";
    assert_eq!(shown.stderr, warning);
    assert!(!has_call(&world, "image rm"));

    let unknown = world.run(&["image", "delete", "gone", "nginx", "--yes"]).await;
    assert_eq!(unknown.code, 2);
    assert!(unknown.stderr.starts_with("kinhin: no installed image named 'gone'"));
    let busy = world.run(&["image", "delete", "gone", "busy", "--yes"]).await;
    assert_eq!((busy.code, busy.stderr.lines().count()), (4, 2));
    assert!(!has_call(&world, "image rm"));

    let deleted = world.run(&["image", "delete", "nginx", "--yes"]).await;
    let expected = "deleting 1 image:\n  nginx:latest  (docker, local)\ndeleted 1 image: nginx:latest\n";
    assert_eq!(deleted, printed(expected));
    assert!(has_call(&world, "image rm nginx:latest"));
    world.runner.on("rm", [Reply::fails(1, "conflict")]);
    let failure = world.run(&["image", "delete", "nginx", "--yes"]).await;
    assert_eq!(failure.code, 4);
    assert!(failure.stderr.contains("docker/nginx:latest: conflict"), "{failure:?}");
}

#[tokio::test]
async fn only_what_kinhin_made_is_pruned() {
    let world = world(&config("", ""));
    assert_eq!(world.run(&["image", "prune"]).await, printed("nothing to prune\n"));
    stock(&world);
    is_idle(&world);
    let what = "1 unused image (up to ~3 GB allocated):\n  old:latest  (docker, local)  up to 3 GB allocated\n  kept \
                busy:latest (docker) — in use by 4 runners: one, two, three, …\n";
    let expected = format!("would prune {what}\nnothing was pruned; re-run with --yes to remove the above\n");
    assert_eq!(world.run(&["image", "prune"]).await, printed(&expected));
    assert!(!has_call(&world, "image rm"));
    let expected = format!("pruning {what}deleted 1 image: old:latest\n");
    assert_eq!(world.run(&["image", "prune", "--yes"]).await, printed(&expected));
    assert!(has_call(&world, "image rm old:latest"));
}
