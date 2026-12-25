//! `toolchains add`. What it does is tested in `kinhin-daemon`. `ToolchainsCommandTests`

use kinhin_testkit::command::Reply;
use serde_json::json;
use tokio::sync::mpsc::unbounded_channel;

use crate::image::{failed, printed, world};
use crate::world::{Script, World};

const CONFIG: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
                      docker: {image: mine}\nruntimes: {default: docker, tart: {enabled: false}}\nisolation: shared\n";
const ADD: [&str; 5] = ["toolchains", "add", "go", "--pool", "docker"];

/// A Docker with the image and the container `kinhin-a`.
fn docker() -> World {
    let world = world(CONFIG);
    let id = format!("sha256:{}", "a".repeat(64));
    let settings = Reply::says(format!(r#"{{"id":"{id}","config":{{}}}}"#));
    world
        .runner
        .on(r#"{"id":{{json .Id}},"config":{{json .Config}}}"#, [settings]);
    world.runner.on("{{.Id}}", [Reply::says(id)]);
    let record = json!({"id": "kinhin-a", "phase": "ready", "createdAt": 0, "updatedAt": 0, "runtime": "docker"});
    world.write("state/fleet.json", &json!([record]).to_string());
    world
}

#[tokio::test]
async fn it_says_what_got_the_tools() {
    let world = docker();
    world
        .runner
        .on("kinhin-a", [Reply::fails(1, "disk full"), Reply::says("")]);
    let first = world.run(&ADD).await;
    assert_eq!(first.code, 1);
    let expected = "  installing on kinhin-a…\n  adding to the Docker image (no rebake)…\n✓ config.yaml: toolchains added to \
                    the Docker image\nNo running instance was updated.\n✓ added to the Docker image: new instances have \
                    the tools\n";
    assert_eq!(first.stdout, expected);
    assert_eq!(first.stderr, "not updated: kinhin-a: disk full\n");

    let expected = "  installing on kinhin-a…\nconfig.yaml already lists these for the Docker image\n✓ installed on 1 \
                    running: kinhin-a\nthe Docker image already has them\n";
    assert_eq!(world.run(&ADD).await, printed(expected));
}

#[tokio::test]
async fn an_image_that_failed_says_what_to_do() {
    let world = world(CONFIG);
    world
        .runner
        .on("inspect", [Reply::fails(1, "Error: No such image: mine")]);
    let shown = world.run(&ADD).await;
    let end = "✗ the Docker image was not updated (mine is not built yet); new instances lack the tools until you run the \
               command again or `kinhin image prepare --docker`\n";
    assert!(shown.code == 1 && shown.stdout.ends_with(end), "{shown:?}");
}

#[tokio::test]
async fn a_wrong_command_changes_nothing() {
    let world = docker();
    for arguments in [
        &["toolchains", "add"][..],
        &["toolchains", "add", "--pool", "docker"],
        &["toolchains", "add", "go", "--pool"],
        &["toolchains", "add", "go", "--nope"],
    ] {
        assert_eq!(world.run(arguments).await.code, 2, "{arguments:?}");
    }
    let unknown = world.run(&["toolchains", "add", "nope", "--pool", "docker"]).await;
    assert_eq!(
        unknown,
        failed(2, "unknown toolchain id: nope (see: kinhin toolchains)")
    );
    assert_eq!(
        world
            .run(&["toolchains", "add", "elixir", "--pool", "docker"])
            .await
            .code,
        3
    );
    world.write("state/fleet.json", "[");
    assert_eq!(world.run(&ADD).await.code, 4);
    assert_eq!(
        std::fs::read_to_string(world.support().join("config.yaml")).unwrap(),
        CONFIG
    );
    assert!(world.runner.calls().is_empty());
}

/// Every command that needs the workshop says when there is none.
#[tokio::test]
async fn without_a_redactor_nothing_happens() {
    let mut world = docker();
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    let commands = [
        &ADD[..],
        &["toolchains"],
        &["toolchains", "--project", "acme/api"],
        &["toolchains", "inspect", "--project", "acme/api"],
        &["toolchains", "list-images"],
        &["toolchains", "prune"],
    ];
    for command in commands {
        let refused = world.run(command).await;
        assert_eq!(
            refused,
            failed(1, "cannot mask credentials: no such class"),
            "{command:?}"
        );
    }
}

/// A daemon that runs starts new instances with the new config.
#[tokio::test]
async fn a_daemon_hears_about_the_new_config() {
    let answers = [
        (Ok(None), "daemon notified — config reloaded\n", ""),
        (Err("no"), "", "saved, but the daemon did not accept the reload — "),
    ];
    for (answer, said, warned) in answers {
        let mut world = docker();
        let daemon = Script::new(&[("reload_config", answer)]);
        world.daemon = Some(daemon.clone());
        let shown = world.run(&ADD).await;
        assert!(shown.stdout.ends_with(said), "{shown:?}");
        assert!(shown.stderr.contains(warned), "{shown:?}");
        assert_eq!((shown.code, daemon.calls()), (0, vec!["reload_config".to_owned()]));
        // Nothing is new now.
        assert_eq!(world.run(&ADD).await.code, 0);
        assert_eq!(daemon.calls().len(), 1);
    }
}

#[tokio::test]
async fn a_request_to_end_leaves_the_image_as_it_was() {
    let mut world = docker();
    let daemon = Script::new(&[("reload_config", Ok(None))]);
    world.daemon = Some(daemon.clone());
    world.runner.on("kinhin-a", [Reply::Hangs]);
    for reloads in [1, 1] {
        let (interrupt, interrupts) = unbounded_channel();
        *world.interrupts.lock().unwrap() = Some(interrupts);
        interrupt.send(()).unwrap();
        let ended = world.run(&ADD).await;
        assert_eq!(ended.code, 130);
        let note = "cancelled — run the same command again to finish\n";
        assert_eq!(ended.stderr, note);
        // The config was new the first time only.
        assert_eq!(daemon.calls().len(), reloads);
    }
}
