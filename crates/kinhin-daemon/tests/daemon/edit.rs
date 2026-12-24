//! `config_edit`: what is written, what is refused, and what the engine makes of it.

use std::fs;
use std::io::ErrorKind;

use kinhin_daemon::Error;
use kinhin_schema::rpc::{
    ConfigEditReply, ConfigEditReplyOutcome, ConfigEditRequest, ConfigEditRequestEdit, ConfigEditRequestEditAction,
    ConfigEditRequestEditList, ConfigEditRequestEditValue, ConfigReply, RpcMethod,
};
use kinhin_testkit::os::Call;

use crate::world::{CONFIG, Running, World};

/// With a webhook, whose address is a secret.
fn with_webhook() -> String {
    let hook = "https://hooks.example.com/T1/secret";
    format!("# ours\n{CONFIG}alerts: {{webhooks: [{{name: chat, url: '{hook}'}}]}}\n")
}

fn key(key: &str) -> ConfigEditRequestEditValue {
    ConfigEditRequestEditValue {
        flag: None,
        key: key.to_owned(),
        list: None,
        number: None,
        shares: None,
        text: None,
    }
}

fn number(name: &str, number: i64) -> ConfigEditRequestEditValue {
    let number = Some(number);
    ConfigEditRequestEditValue { number, ..key(name) }
}

fn text(name: &str, text: &str) -> ConfigEditRequestEditValue {
    let text = Some(text.to_owned());
    ConfigEditRequestEditValue { text, ..key(name) }
}

fn list(name: &str, items: &[&str]) -> ConfigEditRequestEditValue {
    let list = Some(items.iter().map(|&item| item.to_owned()).collect());
    ConfigEditRequestEditValue { list, ..key(name) }
}

fn set(values: Vec<ConfigEditRequestEditValue>) -> ConfigEditRequestEdit {
    ConfigEditRequestEdit {
        action: ConfigEditRequestEditAction::Set,
        list: None,
        name: None,
        new_name: None,
        values: Some(values),
    }
}

fn webhook(
    action: ConfigEditRequestEditAction,
    name: &str,
    values: Vec<ConfigEditRequestEditValue>,
) -> ConfigEditRequestEdit {
    ConfigEditRequestEdit {
        action,
        list: Some(ConfigEditRequestEditList::Webhooks),
        name: Some(name.to_owned()),
        ..set(values)
    }
}

async fn get(daemon: &Running) -> ConfigReply {
    let answer = daemon.client.command(RpcMethod::ConfigGet, None).await.unwrap();
    serde_json::from_slice(answer.payload.unwrap().document()).unwrap()
}

async fn send(daemon: &Running, asked: &ConfigEditRequest) -> Result<ConfigEditReply, String> {
    match daemon.client.command_with(RpcMethod::ConfigEdit, asked).await {
        Ok(answer) => Ok(serde_json::from_slice(answer.payload.unwrap().document()).unwrap()),
        Err(Error::Rejected(why)) => Err(why),
        Err(error) => panic!("{error}"),
    }
}

async fn edit_at(
    daemon: &Running,
    revision: &str,
    edits: Vec<ConfigEditRequestEdit>,
) -> Result<ConfigEditReply, String> {
    let asked = ConfigEditRequest {
        edits: Some(edits),
        revision: revision.to_owned(),
        text: None,
    };
    send(daemon, &asked).await
}

/// An edit of the file as it is now.
async fn edit(daemon: &Running, edits: Vec<ConfigEditRequestEdit>) -> Result<ConfigEditReply, String> {
    let revision = get(daemon).await.revision;
    edit_at(daemon, &revision, edits).await
}

async fn replace(daemon: &Running, text: &str) -> Result<ConfigEditReply, String> {
    let asked = ConfigEditRequest {
        edits: None,
        revision: get(daemon).await.revision,
        text: Some(text.to_owned()),
    };
    send(daemon, &asked).await
}

fn on_disk(world: &World) -> String {
    fs::read_to_string(world.file("config.yaml")).unwrap()
}

#[tokio::test]
async fn an_edit_changes_one_line_and_the_fleet() {
    let world = World::new();
    // An address behind `url:` counts as that of a webhook, also in a comment.
    let old = format!("# url: https://hooks.example.com/secret\n{CONFIG}max_runners: 4 # enough\n");
    world.configure(&old);
    let daemon = world.start().await;
    let edits = vec![
        set(vec![number("max_runners", 7)]),
        set(vec![number("poll_interval", 45)]),
    ];
    let reply = edit(&daemon, edits).await.unwrap();
    assert_eq!(
        (&reply.outcome, &reply.reload_problem),
        (&ConfigEditReplyOutcome::Saved, &None)
    );
    let expected = old.replace("4 # enough", "7 # enough") + "poll_interval: 45\n";
    assert_eq!(on_disk(&world), expected);
    assert_eq!(daemon.status().await.poll_interval, Some(45));
    // The answer is what `config_get` says now, without the secret.
    assert_eq!(reply.config, get(&daemon).await);
    assert!(reply.config.masked && !reply.config.text.contains("secret"));

    // The same again changes nothing, and nothing is written.
    let writes = world.os.count(Call::Rename);
    let again = edit(&daemon, vec![set(vec![number("max_runners", 7)])]).await.unwrap();
    assert_eq!(again.outcome, ConfigEditReplyOutcome::Unchanged);
    assert_eq!(world.os.count(Call::Rename), writes);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_whole_text_can_be_replaced() {
    let world = World::new();
    let daemon = world.start().await;
    let new = format!("{CONFIG}# mine\r\npoll_interval: 50");
    let reply = replace(&daemon, &new).await.unwrap();
    assert_eq!(
        (reply.outcome, reply.config.text.as_str()),
        (ConfigEditReplyOutcome::Saved, new.as_str())
    );
    assert_eq!(on_disk(&world), new);
    assert_eq!(daemon.status().await.poll_interval, Some(50));
    // That also mends a file that is not YAML, which cannot be edited.
    world.configure("accounts: [");
    let broken = edit(&daemon, vec![set(vec![number("max_runners", 7)])])
        .await
        .unwrap_err();
    assert!(broken.starts_with("config is not valid YAML — "), "{broken}");
    replace(&daemon, CONFIG).await.unwrap();
    assert_eq!(on_disk(&world), CONFIG);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_file_that_changed_since_is_a_conflict() {
    let world = World::new();
    let daemon = world.start().await;
    let old = get(&daemon).await.revision;
    let edited = format!("{CONFIG}max_runners: 3\n");
    world.configure(&edited);
    let edits = || vec![set(vec![number("max_runners", 7)])];
    let reply = edit_at(&daemon, &old, edits()).await.unwrap();
    assert_eq!(
        (reply.outcome, reply.reload_problem),
        (ConfigEditReplyOutcome::Conflict, None)
    );
    assert_eq!(
        (reply.config.text.as_str(), on_disk(&world).as_str()),
        (edited.as_str(), edited.as_str())
    );

    // Someone else is faster by a moment: between the read and the write, where the mode of the file is asked for.
    let revision = reply.config.revision;
    let (path, theirs) = (world.file("config.yaml"), format!("{CONFIG}max_runners: 5\n"));
    let text = theirs.clone();
    world
        .os
        .before(Call::Metadata, 1, move || fs::write(path, text).unwrap());
    let reply = edit_at(&daemon, &revision, edits()).await.unwrap();
    assert_eq!(
        (reply.outcome, reply.config.text),
        (ConfigEditReplyOutcome::Conflict, theirs.clone())
    );
    assert_eq!(on_disk(&world), theirs);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn of_two_edits_at_once_none_is_lost() {
    let world = World::new();
    let daemon = world.start().await;
    let revision = get(&daemon).await.revision;
    let at_once = |name| edit_at(&daemon, &revision, vec![set(vec![number(name, 7)])]);
    let (one, other) = tokio::join!(at_once("max_runners"), at_once("poll_interval"));
    let outcomes = [one.unwrap().outcome, other.unwrap().outcome];
    assert!(outcomes.contains(&ConfigEditReplyOutcome::Saved), "{outcomes:?}");
    assert!(outcomes.contains(&ConfigEditReplyOutcome::Conflict), "{outcomes:?}");
    assert_eq!(on_disk(&world).matches(": 7\n").count(), 1);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_wrong_config_is_not_written() {
    let world = World::new();
    world.configure(&with_webhook());
    let daemon = world.start().await;
    let missing = edit(
        &daemon,
        vec![webhook(ConfigEditRequestEditAction::Remove, "nope", Vec::new())],
    )
    .await;
    assert_eq!(missing.unwrap_err(), "no webhook named 'nope' in config.yaml");
    let wrong = edit(&daemon, vec![set(vec![number("max_runners", -1)])])
        .await
        .unwrap_err();
    assert!(wrong.starts_with("config: max_runners"), "{wrong}");
    let rejected = replace(&daemon, "accounts: 1").await.unwrap_err();
    assert!(
        rejected.starts_with("config validation failed — nothing was saved:\n\nconfig: "),
        "{rejected}"
    );
    // The reason does not repeat what may be a secret.
    let secret = "ftp://hooks.example.com/T2/hidden";
    for asked in [
        replace(&daemon, &format!("{CONFIG}'{secret}': 1\n")).await,
        edit(
            &daemon,
            vec![webhook(
                ConfigEditRequestEditAction::Update,
                "chat",
                vec![text(secret, "x")],
            )],
        )
        .await,
    ] {
        let why = asked.unwrap_err();
        assert!(why.contains("hooks.example.com") && !why.contains("hidden"), "{why}");
    }
    assert!(!daemon.logged("hidden") && !daemon.logged("secret"));
    assert_eq!(on_disk(&world), with_webhook());

    fs::remove_file(world.file("config.yaml")).unwrap();
    let gone = edit(&daemon, Vec::new()).await.unwrap_err();
    assert!(gone.contains("config not found"), "{gone}");
    world.write("config.yaml", b"\xff");
    let not_text = edit(&daemon, Vec::new()).await.unwrap_err();
    assert!(not_text.contains("config could not be read"), "{not_text}");
    daemon.end().await.unwrap();
}

/// What `config_get` cut out is gone for good if it is saved.
#[tokio::test]
async fn a_masked_text_is_never_saved() {
    let world = World::new();
    world.configure(&with_webhook());
    let daemon = world.start().await;
    let shown = get(&daemon).await;
    assert!(shown.masked);
    let url = "https://hooks.example.com/[REDACTED]";
    let update = |new_name: Option<&str>, values| ConfigEditRequestEdit {
        new_name: new_name.map(str::to_owned),
        ..webhook(ConfigEditRequestEditAction::Update, "chat", values)
    };
    let add = |name: &str, values| webhook(ConfigEditRequestEditAction::Add, name, values);
    let mut answers = vec![replace(&daemon, &shown.text).await];
    for change in [
        update(None, vec![text("url", url)]),
        update(Some("[REDACTED]"), Vec::new()),
        add("b", vec![text("url", url)]),
        add("[REDACTED]", Vec::new()),
        set(vec![list("labels", &["a", "[REDACTED]"])]),
    ] {
        answers.push(edit(&daemon, vec![change]).await);
    }
    for answer in answers {
        assert!(answer.unwrap_err().contains("stands for a secret that was cut out"));
    }
    assert_eq!(on_disk(&world), with_webhook());

    // What is not masked can be changed beside it.
    let change = update(None, vec![text("format", "slack"), key("events")]);
    edit(&daemon, vec![change]).await.unwrap();
    assert_eq!(
        on_disk(&world),
        with_webhook().replace("secret'", "secret', format: slack")
    );
    let removed = webhook(ConfigEditRequestEditAction::Remove, "chat", Vec::new());
    edit(&daemon, vec![removed]).await.unwrap();
    assert!(!on_disk(&world).contains("chat"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_disk_that_refuses_leaves_the_file_as_it_was() {
    let world = World::new();
    let daemon = world.start().await;
    world.os.fail(Call::Rename, 1, ErrorKind::StorageFull);
    let change = || vec![set(vec![number("poll_interval", 45)])];
    let why = edit(&daemon, change()).await.unwrap_err();
    assert!(why.starts_with("config could not be written: "), "{why}");
    assert_eq!(on_disk(&world), CONFIG);
    let left: Vec<_> = fs::read_dir(world.paths().support())
        .unwrap()
        .map(|entry| entry.unwrap().file_name().into_string().unwrap())
        .filter(|name| name.contains(".tmp"))
        .collect();
    assert_eq!(left, Vec::<String>::new());

    // Not even its look at the file goes wrong for the client.
    world.os.before(Call::Open, 1, || panic!("the disk is gone"));
    let revision = "whatever";
    assert!(edit_at(&daemon, revision, change()).await.is_err());

    // The mode only matters to other users.
    world.os.fail(Call::SetMode, 1, ErrorKind::PermissionDenied);
    let reply = edit(&daemon, change()).await.unwrap();
    assert_eq!(reply.outcome, ConfigEditReplyOutcome::Saved);
    assert!(daemon.logged("is readable for its owner only now"));
    daemon.end().await.unwrap();
}

#[cfg(unix)]
#[tokio::test]
async fn the_file_keeps_its_mode_and_a_link_becomes_a_file() {
    use std::os::unix::fs::{PermissionsExt, symlink};

    use kinhin_core::private_file::PRIVATE_FILE_MODE;

    let world = World::new();
    let daemon = world.start().await;
    let path = world.file("config.yaml");
    let mode = || fs::symlink_metadata(&path).unwrap().permissions().mode() & 0o777;
    fs::set_permissions(&path, fs::Permissions::from_mode(0o640)).unwrap();
    edit(&daemon, vec![set(vec![number("poll_interval", 45)])])
        .await
        .unwrap();
    assert_eq!(mode(), 0o640);

    // As with Swift's atomic write, the file that the link led to stays what it was.
    let kept = world.file("dotfile.yaml");
    fs::rename(&path, &kept).unwrap();
    fs::set_permissions(&kept, fs::Permissions::from_mode(PRIVATE_FILE_MODE)).unwrap();
    symlink(&kept, &path).unwrap();
    edit(&daemon, vec![set(vec![number("poll_interval", 50)])])
        .await
        .unwrap();
    assert!(fs::symlink_metadata(&path).unwrap().is_file());
    assert_eq!(mode(), PRIVATE_FILE_MODE);
    assert!(on_disk(&world).contains("poll_interval: 50"));
    assert!(fs::read_to_string(&kept).unwrap().contains("poll_interval: 45"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_engine_that_refuses_the_new_file_is_no_failed_save() {
    let world = World::new();
    let daemon = world.start().await;
    // It is a good config, for another engine.
    let reply = edit(&daemon, vec![set(vec![number("warm_pool", 1)])]).await.unwrap();
    assert_eq!(reply.outcome, ConfigEditReplyOutcome::Saved);
    let problem = reply.reload_problem.unwrap();
    assert!(
        problem.starts_with("reload failed: ") && problem.contains("warm_pool"),
        "{problem}"
    );
    assert!(on_disk(&world).ends_with("warm_pool: 1\n"));
    assert!(daemon.status().await.running);

    // The forge refuses the new engine, with an address that is nobody's business.
    world.refuse("no answer from https://git.example.com/hidden/path");
    let edits = vec![set(vec![key("warm_pool"), number("poll_interval", 45)])];
    let problem = edit(&daemon, edits).await.unwrap().reload_problem.unwrap();
    assert!(
        problem.starts_with("restart failed: ") && !problem.contains("hidden"),
        "{problem}"
    );
    daemon.end().await.unwrap();
}

/// Setting kinhin up in the app ends with the first edit that lets it work.
#[tokio::test]
async fn an_edit_can_end_the_setup_mode() {
    let world = World::empty();
    let rest = CONFIG.split_once('\n').unwrap().1;
    world.configure(&format!("accounts: []\n{rest}"));
    let daemon = world.start().await;
    assert!(!daemon.status().await.running);
    let account = ConfigEditRequestEdit {
        list: Some(ConfigEditRequestEditList::Accounts),
        ..webhook(
            ConfigEditRequestEditAction::Add,
            "gitea",
            vec![
                text("forge", "gitea"),
                text("scope", "acme/api"),
                text("instance", "https://git.example.com"),
            ],
        )
    };
    let reply = edit(&daemon, vec![account]).await.unwrap();
    assert_eq!(
        (reply.outcome, reply.reload_problem),
        (ConfigEditReplyOutcome::Saved, None)
    );
    assert!(daemon.status().await.running);
    daemon.end().await.unwrap();
}
