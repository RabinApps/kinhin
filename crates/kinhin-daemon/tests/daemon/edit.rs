//! `config_edit`: what is written, what is refused, and what the engine makes of it.

use std::fs;
use std::io::ErrorKind;

use kinhin_daemon::Error;
use kinhin_schema::rpc::{
    ConfigEditReply, ConfigEditReplyOutcome, ConfigEditRequest, ConfigEditRequestEdit, ConfigEditRequestEditAction,
    ConfigEditRequestEditList, ConfigEditRequestEditValue, ConfigReply, RpcMethod,
};
use kinhin_testkit::os::{Call, Recorded};

use crate::world::{CONFIG, Running, World, until};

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
    let old = format!(
        "# url: https://hooks.example.com/secret\n{CONFIG}healing: {{enabled: false}}\nmax_runners: 4 # enough\n"
    );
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

    world.write("config.yaml", b"\xff");
    let not_text = edit(&daemon, Vec::new()).await.unwrap_err();
    assert!(not_text.contains("config could not be read"), "{not_text}");
    daemon.end().await.unwrap();
}

/// An edit has only new values, so a mask in one stands for nothing.
#[tokio::test]
async fn a_mask_is_no_new_value() {
    let world = World::new();
    world.configure(&with_webhook());
    let daemon = world.start().await;
    let url = "https://hooks.example.com/[REDACTED]";
    let update = |new_name: Option<&str>, values| ConfigEditRequestEdit {
        new_name: new_name.map(str::to_owned),
        ..webhook(ConfigEditRequestEditAction::Update, "chat", values)
    };
    let add = |name: &str, values| webhook(ConfigEditRequestEditAction::Add, name, values);
    let mut answers = Vec::new();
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
    // The engine writes files of its own at any moment, which must not take the faults planned here.
    let file = world.file("config.yaml");
    world.os.fail_for(&file, Call::Rename, 1, ErrorKind::StorageFull);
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

    // Not even its look at the file goes wrong for the client. The tasks look at it too, now and then: when they are first,
    // the edit only finds a file that changed.
    until("its look at the file goes wrong", async || {
        world.os.before_for(&file, Call::Open, 1, || panic!("the disk is gone"));
        edit_at(&daemon, "whatever", change()).await.is_err()
    })
    .await;

    // The mode only matters to other users.
    world.os.fail_for(&file, Call::SetMode, 1, ErrorKind::PermissionDenied);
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

fn account(name: &str) -> ConfigEditRequestEdit {
    let values = vec![
        text("forge", "gitea"),
        text("scope", "acme/api"),
        text("instance", "https://git.example.com"),
    ];
    ConfigEditRequestEdit {
        list: Some(ConfigEditRequestEditList::Accounts),
        ..webhook(ConfigEditRequestEditAction::Add, name, values)
    }
}

/// A Mac needs no Docker, so there the file loads from the start.
#[cfg(not(target_os = "macos"))]
#[tokio::test]
async fn a_setup_is_saved_step_by_step() {
    let world = World::empty();
    world.configure("accounts: []\n");
    let daemon = world.start().await;
    let shown = get(&daemon).await;
    assert!(shown.problem.unwrap().contains("add a docker: section"));
    assert_eq!(shown.config.unwrap().accounts, Some(Vec::new()));

    let reply = edit(&daemon, vec![account("gitea")]).await.unwrap();
    assert_eq!(reply.outcome, ConfigEditReplyOutcome::Saved);
    assert!(reply.config.problem.unwrap().contains("add a docker: section"));
    assert!(reply.reload_problem.unwrap().contains("add a docker: section"));
    assert_eq!(reply.config.config.unwrap().accounts.unwrap().len(), 1);
    // A step into another mistake is none.
    let before = on_disk(&world);
    let worse = edit(&daemon, vec![set(vec![number("max_runners", 0)])]).await;
    assert!(worse.unwrap_err().contains("max_runners must be"));
    assert_eq!(on_disk(&world), before);

    let docker = ConfigEditRequestEditValue {
        flag: Some(true),
        ..key("docker.enabled")
    };
    let reply = edit(&daemon, vec![set(vec![docker])]).await.unwrap();
    assert_eq!((reply.config.problem, reply.reload_problem), (None, None));
    assert!(daemon.status().await.running);
    // Now that it loads, it stays that way.
    let text = "accounts: []\n";
    assert!(replace(&daemon, text).await.unwrap_err().contains("nothing was saved"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_first_edit_makes_the_file() {
    let world = World::empty();
    let daemon = world.start().await;
    let shown = get(&daemon).await;
    assert_eq!((shown.revision.as_str(), shown.config), ("none", None));
    for (wrong, expected) in [
        (replace(&daemon, "max_runners: 0").await, "max_runners must be"),
        (replace(&daemon, "labels: ['[REDACTED]']").await, "cut out"),
        (
            edit(&daemon, vec![set(vec![number("max_runners", 0)])]).await,
            "max_runners must be",
        ),
    ] {
        let why = wrong.unwrap_err();
        assert!(why.contains(expected), "{why}");
        assert!(!world.file("config.yaml").exists());
    }

    let reply = edit(&daemon, vec![account("gitea")]).await.unwrap();
    assert_eq!(reply.outcome, ConfigEditReplyOutcome::Saved);
    assert_eq!(reply.config.problem, None);
    let text = on_disk(&world);
    assert!(text.starts_with("# kinhin configuration\n") && text.contains("name: \"gitea\""));
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let mode = fs::metadata(world.file("config.yaml")).unwrap().permissions().mode();
        assert_eq!(mode & 0o777, 0o600);
    }

    // The same request again comes too late, and so does an edit of a file that is gone.
    let again = edit_at(&daemon, "none", vec![account("gitea")]).await.unwrap();
    // The template of a Mac has an example of a webhook, whose address looks like a secret.
    let shown = text.replace("hooks.slack.com/services/XXX", "hooks.slack.com/[REDACTED]");
    assert_eq!(
        (again.outcome, again.config.text),
        (ConfigEditReplyOutcome::Conflict, shown)
    );
    fs::remove_file(world.file("config.yaml")).unwrap();
    let gone = edit_at(&daemon, &reply.config.revision, vec![account("b")]).await;
    assert_eq!(gone.unwrap().outcome, ConfigEditReplyOutcome::Conflict);
    assert!(!world.file("config.yaml").exists());

    // No change at all makes the file that `config init` does. A whole text needs no template.
    assert_eq!(
        edit(&daemon, Vec::new()).await.unwrap().outcome,
        ConfigEditReplyOutcome::Saved
    );
    assert!(on_disk(&world).starts_with("# kinhin configuration\n"));
    fs::remove_file(world.file("config.yaml")).unwrap();
    assert_eq!(
        replace(&daemon, CONFIG).await.unwrap().outcome,
        ConfigEditReplyOutcome::Saved
    );
    assert_eq!(on_disk(&world), CONFIG);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_first_file_does_not_replace_one_that_just_appeared() {
    let world = World::empty();
    let daemon = world.start().await;
    // The daemon answers before its start is over, and several of its tasks look at the file then, in any order. One that
    // came later would count as a look of the edit.
    let looks_of_the_start = 5;
    let is_look = |call: &&Recorded| {
        let path = call.path.as_ref();
        call.call == Call::Open && path.is_some_and(|path| path.ends_with("config.yaml"))
    };
    let is_up = async || world.os.calls().iter().filter(is_look).count() == looks_of_the_start;
    until("the start is over", is_up).await;
    // The first look at the file finds none, the second one theirs.
    let file = world.file("config.yaml");
    let path = file.clone();
    world
        .os
        .before_for(&file, Call::Open, 2, move || fs::write(path, CONFIG).unwrap());
    let reply = edit_at(&daemon, "none", vec![account("gitea")]).await.unwrap();
    assert_eq!(
        (reply.outcome, reply.config.text.as_str()),
        (ConfigEditReplyOutcome::Conflict, CONFIG)
    );
    assert_eq!(on_disk(&world), CONFIG);

    fs::remove_file(&file).unwrap();
    world.os.fail_for(&file, Call::Rename, 1, ErrorKind::StorageFull);
    let why = edit_at(&daemon, "none", Vec::new()).await.unwrap_err();
    assert!(why.starts_with("config could not be written: "), "{why}");
    assert!(!world.file("config.yaml").exists());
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
    let reply = edit(&daemon, vec![account("gitea")]).await.unwrap();
    assert_eq!(
        (reply.outcome, reply.reload_problem),
        (ConfigEditReplyOutcome::Saved, None)
    );
    assert!(daemon.status().await.running);
    daemon.end().await.unwrap();
}

/// The whole text goes back with its masks: the secrets are still there, and only what was changed is new.
#[tokio::test]
async fn a_text_with_masks_keeps_the_secrets() {
    let world = World::new();
    let old = format!("# url: https://hooks.example.com/T0/older\n{}", with_webhook());
    world.configure(&old);
    let daemon = world.start().await;
    let shown = get(&daemon).await;
    assert!(shown.masked && !shown.text.contains("secret") && !shown.text.contains("older"));
    let same = replace(&daemon, &shown.text).await.unwrap();
    assert_eq!(same.outcome, ConfigEditReplyOutcome::Unchanged);

    let more = ", {name: new, url: 'https://hooks.example.com/T9/typed'}]}\npoll_interval: 45\n";
    let reply = replace(&daemon, &shown.text.replace("]}\n", more)).await.unwrap();
    assert_eq!(reply.outcome, ConfigEditReplyOutcome::Saved);
    assert_eq!(on_disk(&world), old.replace("]}\n", more));
    let text = reply.config.text;
    assert!(
        !["secret", "older", "typed"].iter().any(|part| text.contains(part)),
        "{text}"
    );

    // The text is of an older file now.
    let asked = ConfigEditRequest {
        edits: None,
        revision: shown.revision,
        text: Some(shown.text),
    };
    let late = send(&daemon, &asked).await.unwrap();
    assert_eq!(late.outcome, ConfigEditReplyOutcome::Conflict);
    daemon.end().await.unwrap();
}

/// A secret that goes on from one value to the next belongs to none of them.
#[tokio::test]
async fn a_secret_over_several_values_is_hidden_but_not_put_back() {
    let world = World::new();
    world.redactor.register_secret("one, two, three");
    let old = format!("{CONFIG}x-list: [one, two, three]\n");
    world.configure(&old);
    let daemon = world.start().await;
    let shown = get(&daemon).await;
    assert_eq!(shown.text, old.replace("one, two, three", "[REDACTED]"));
    // As values it cannot be hidden, so there are none.
    assert!(shown.masked && shown.config.is_none() && shown.problem.is_none());
    let same = replace(&daemon, &shown.text).await.unwrap();
    assert_eq!(same.outcome, ConfigEditReplyOutcome::Unchanged);
    let changed = replace(&daemon, &format!("{}# more\n", shown.text)).await.unwrap_err();
    assert!(changed.contains("cannot be put back into this file"), "{changed}");
    assert_eq!(on_disk(&world), old);
    daemon.end().await.unwrap();
}

/// Whatever is done to a text with masks, no secret comes out: not in the file, an answer or the log.
#[tokio::test]
async fn a_mask_cannot_bring_a_secret_to_light() {
    let world = World::new();
    let hook = "https://hooks.example.com/T1/secret";
    // The same address in a comment and a note, where only the webhook says that it is a secret.
    let old = format!("{}x-note: {{seen: '{hook}'}} # {hook}\n", with_webhook());
    world.configure(&old);
    let daemon = world.start().await;
    let shown = get(&daemon).await.text;
    let mask = "https://hooks.example.com/[REDACTED]";
    assert_eq!(shown.matches(mask).count(), 3);
    let webhooks = shown.split_once("alerts:").unwrap().1.split_once('\n').unwrap().0;
    for (from, to, expected) in [
        (
            "x-note",
            format!("labels: ['{mask}']\nx-note"),
            "labels: there is no hidden",
        ),
        (
            "x-note",
            format!("x-copy: '{mask}'\nx-note"),
            "x-copy: there is no hidden",
        ),
        ("x-note", format!("# {mask} too\nx-note"), "has a hidden part"),
        (
            "name: chat",
            "name: other".to_owned(),
            "alerts.webhooks.other: there is no hidden",
        ),
        (
            "url: 'https://hooks.example.com",
            "url: 'https://evil.example.com".to_owned(),
            "was changed",
        ),
        (
            "url: 'https",
            "format: 'https".to_owned(),
            "alerts.webhooks.chat.format: there is no hidden",
        ),
        ("{name: chat", "&x {name: chat".to_owned(), ""),
        ("[{name: chat", "[*x, &x {name: chat".to_owned(), "not valid YAML"),
        ("seen: ", "seen: &x ".to_owned(), ""),
        ("} #", "} # [REDACTED]".to_owned(), "has a hidden part"),
        // Without the webhook its address is no secret any more.
        (webhooks, " {}".to_owned(), "would no longer be hidden"),
        // A value that does not fit is not repeated.
        (", url:", ", format: nonsense, url:".to_owned(), "nothing was saved"),
        ("x-note", "x-note: 1\nunknown".to_owned(), "unknown: there is no hidden"),
    ] {
        assert!(shown.contains(from), "{from}");
        world.configure(&old);
        let answer = replace(&daemon, &shown.replacen(from, &to, 1)).await;
        match answer {
            Ok(reply) => assert!(expected.is_empty() && !reply.config.text.contains("secret"), "{to}"),
            Err(why) => {
                assert!(!expected.is_empty() && why.contains(expected), "{to}: {why}");
                assert!(!why.contains("secret"), "{why}");
                assert_eq!(on_disk(&world), old);
            }
        }
        assert!(!daemon.logged("T1/secret"), "{to}");
    }
    daemon.end().await.unwrap();
}

/// While a file does not load, more is hidden than what a good one hides.
#[tokio::test]
async fn a_file_that_does_not_load_can_be_mended_with_its_masks() {
    let world = World::new();
    let daemon = world.start().await;
    // As the name of a key the address would be shown, and logged as an unknown key of a newer version.
    let key = "'https://hooks.example.com/T2/secret': 1\n";
    world.configure(&format!("{}{key}", with_webhook()));
    let shown = get(&daemon).await;
    let alerts = shown.config.unwrap().alerts.unwrap();
    let url = alerts.webhooks.unwrap().remove(0).url.unwrap();
    assert!(shown.problem.is_some() && url == "https://hooks.example.com/[REDACTED]");
    let newer = replace(&daemon, &format!("{}version: 2\n", shown.text))
        .await
        .unwrap_err();
    assert!(newer.contains("would no longer be hidden"), "{newer}");
    // That of the webhook is hidden there too, also in the log.
    let same = format!("{}'https://hooks.example.com/T1/secret': 1\n", with_webhook());
    world.configure(&same);
    let text = format!("{}version: 2\n", get(&daemon).await.text);
    let reply = replace(&daemon, &text).await.unwrap();
    assert_eq!(
        (reply.outcome, reply.config.text),
        (ConfigEditReplyOutcome::Saved, text)
    );
    assert_eq!(on_disk(&world), format!("{same}version: 2\n"));
    assert!(daemon.logged("is newer than this") && !daemon.logged("secret"));

    // Something else can be changed first. The answer says what is still wrong.
    let wrong = format!("{}{key}", with_webhook());
    world.configure(&wrong);
    let more = replace(&daemon, &format!("{}max_runners: 3\n", shown.text))
        .await
        .unwrap();
    assert_eq!(more.outcome, ConfigEditReplyOutcome::Saved);
    assert_eq!(on_disk(&world), format!("{wrong}max_runners: 3\n"));
    for problem in [more.config.problem, more.reload_problem].map(Option::unwrap) {
        assert!(
            problem.contains("Unknown keys") && !problem.contains("secret"),
            "{problem}"
        );
    }

    // Why it may not get worse is said without what is hidden.
    world.configure(&wrong);
    let still = replace(&daemon, &format!("{}more: 3\n", shown.text)).await.unwrap_err();
    assert!(still.contains("Unknown keys") && !still.contains("secret"), "{still}");
    assert!(still.contains("[REDACTED]") && !still.contains("_REDACTED_"), "{still}");
    let lines: Vec<_> = shown.text.lines().filter(|line| !line.starts_with("'https")).collect();
    replace(&daemon, &(lines.join("\n") + "\n")).await.unwrap();
    assert_eq!(on_disk(&world), with_webhook());

    // Only the hidden value is wrong, so nothing can be said about it.
    let instance = format!("{CONFIG}alerts: {{webhooks: [{{name: chat, url: 'ftp://h/secret'}}]}}\n");
    world.configure(&instance);
    let shown = get(&daemon).await;
    let edited = shown.text.replace("name: chat", "name: chat, format: slack");
    let wrong = replace(&daemon, &edited).await.unwrap_err();
    assert!(
        wrong.contains("nothing was saved") && !wrong.contains("secret"),
        "{wrong}"
    );
    assert!(!daemon.logged("secret"));

    // This one is not YAML, so nobody knows where a mask belongs.
    world.configure(&format!("{}nonsense: [", with_webhook()));
    let shown = get(&daemon).await;
    assert!(shown.masked);
    let unclear = replace(&daemon, &format!("{}]", shown.text)).await.unwrap_err();
    assert!(unclear.contains("cannot be put back into this file"), "{unclear}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_file_that_cannot_be_read_is_not_edited() {
    let world = World::empty();
    std::fs::create_dir_all(world.file("config.yaml")).unwrap();
    let daemon = world.start().await;
    let revision = get(&daemon).await.revision;
    let refused = edit_at(&daemon, &revision, vec![set(vec![number("max_runners", 2)])]).await;
    assert!(refused.unwrap_err().contains("config could not be read"));
    daemon.end().await.unwrap();
}

/// `ConfigCommands.configInit`
#[test]
fn a_first_config_only_replaces_another_one_when_it_has_to() {
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    assert!(workshop.init_config(false).unwrap());
    let first = on_disk(&world);
    world.configure("mine: 1");
    assert!(!workshop.init_config(false).unwrap());
    assert_eq!(on_disk(&world), "mine: 1");
    assert!(workshop.init_config(true).unwrap());
    assert_eq!(on_disk(&world), first);
}
