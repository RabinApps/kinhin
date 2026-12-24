//! `kinhin task`: `TaskCommandTests`, as far as it is about secrets.

use tokio::sync::mpsc;

use crate::world::World;

const CONFIG: &str = "\
accounts: [{name: hub, forge: github, scope: acme/api}]
docker: {image: runner}
runtimes: {default: docker, tart: {enabled: false}}
isolation: shared
";
const SECRET: &str = "a-value-that-nobody-sees";

#[tokio::test]
async fn a_secret_is_stored_from_a_pipe_or_a_prompt() {
    let mut world = World::new();
    world.answers = format!("{SECRET}\n");
    let stored = world.run(&["task", "set-secret", "api", "--token-stdin"]).await;
    assert_eq!(stored.code, 0, "{stored:?}");
    assert!(stored.stdout.starts_with("secret 'api' stored in "), "{stored:?}");
    world.is_interactive = true;
    let stored = world.run(&["task", "secrets", "rotate", "api"]).await;
    assert!(
        stored.stdout.starts_with("Value for 'api' (input hidden)"),
        "{stored:?}"
    );
    assert!(
        !stored.stdout.contains(SECRET) && !stored.stderr.contains(SECRET),
        "{stored:?}"
    );

    let refused = world.run(&["task", "set-secret", "a b", "--token-stdin"]).await;
    assert_eq!(refused.code, 1);
    assert!(refused.stderr.contains("cannot be the name of a secret"), "{refused:?}");
    world.answers = " \n".to_owned();
    let refused = world.run(&["task", "set-secret", "api"]).await;
    assert_eq!(
        (refused.code, refused.stderr.as_str()),
        (1, "kinhin: no value entered\n")
    );
    world.is_hidden = None;
    let refused = world.run(&["task", "set-secret", "api"]).await;
    assert!(refused.stderr.contains("add --token-stdin"), "{refused:?}");
}

#[tokio::test]
async fn an_interrupt_stores_nothing() {
    let world = World::new();
    let (ask, asked) = mpsc::unbounded_channel();
    ask.send(()).unwrap();
    *world.interrupts.lock().unwrap() = Some(asked);
    let ended = world.run(&["task", "set-secret", "api", "--token-stdin"]).await;
    assert_eq!(ended.code, 130, "{ended:?}");
}

#[tokio::test]
async fn the_items_are_listed_with_their_tasks() {
    let world = World::new();
    let missing = world.run(&["task", "secrets", "list"]).await;
    assert_ne!(missing.code, 0, "{missing:?}");
    world.write("config.yaml", CONFIG);
    let none = world.run(&["task", "secrets", "list"]).await;
    assert_eq!(none.stdout, "no secrets referenced by any task\n", "{none:?}");
    let task = |name: &str, secrets: &str| {
        format!("{{name: {name}, run: x, isolation: shared, runtime: docker, secrets: {{{secrets}}}}}")
    };
    let tasks = [task("b", "A: api, B: other"), task("a", "KEY: api, SAME: api")];
    world.write("config.yaml", &format!("{CONFIG}tasks: [{}]\n", tasks.join(", ")));
    let listed = world.run(&["task", "secrets", "list"]).await;
    assert_eq!(listed.stdout, "item\ttasks\napi\ta, b\nother\tb\n", "{listed:?}");
}

#[tokio::test]
async fn a_check_says_whether_there_is_a_value() {
    let mut world = World::new();
    world.set("KINHIN_TOKEN_TASK_API", SECRET);
    let there = world.run(&["task", "secrets", "check", "api"]).await;
    assert_eq!((there.code, there.stdout.as_str()), (0, "secret 'api': stored\n"));
    let missing = world.run(&["task", "secrets", "check", "other"]).await;
    assert_eq!(
        (missing.code, missing.stdout.as_str()),
        (1, "secret 'other': missing\n")
    );
    let gone = world.run(&["task", "secrets", "delete", "other"]).await;
    assert_eq!((gone.code, gone.stdout.as_str()), (0, "secret 'other' deleted\n"));
    for command in ["check", "delete"] {
        let refused = world.run(&["task", "secrets", command, "a b"]).await;
        assert_eq!(refused.code, 1, "{refused:?}");
    }
}

#[tokio::test]
async fn a_machine_that_is_not_set_up_right_stops_every_command() {
    let mut world = World::new();
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    world.answers = SECRET.to_owned();
    for command in [
        &["task", "secrets", "list"][..],
        &["task", "secrets", "check", "api"],
        &["task", "secrets", "delete", "api"],
        &["task", "set-secret", "api", "--token-stdin"],
    ] {
        assert_ne!(world.run(command).await.code, 0, "{command:?}");
    }
    world.is_deaf = true;
    let deaf = world.run(&["task", "set-secret", "api"]).await;
    assert!(deaf.stderr.contains("cannot listen for signals"), "{deaf:?}");
}
