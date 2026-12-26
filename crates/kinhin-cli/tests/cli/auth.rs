//! `auth`: `AuthCommandTests`, `AuthAccountsCommandTests`, `AuthTokenStdinTests` and `AuthStatusReportTests`.

use std::sync::atomic::Ordering;

use serde_json::json;
use tokio::sync::mpsc;
use wiremock::matchers::{any, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::{Reply, Script, World};

const SECRET: &str = "a-secret-token";
/// One account with a token, and one without. Nobody is at their addresses.
const CONFIG: &str = "accounts:
  - {name: gitea, forge: gitea, scope: acme/api, instance: 'http://127.0.0.1:1'}
  - {name: work, forge: forgejo, scope: acme, instance: 'http://127.0.0.1:1'} # ours
docker: {image: runner}
runtimes: {default: docker, tart: {enabled: false}}
isolation: shared
";
const IN_MEMORY: &str = "stored in memory, until this process ends\n";

fn world(daemon: &[(&'static str, Reply)]) -> World {
    let mut world = World::new();
    // Nothing is what a daemon that is not there answers.
    world.daemon = (!daemon.is_empty()).then(|| Script::new(daemon));
    world.write("config.yaml", CONFIG);
    world.set("KINHIN_TOKEN_GITEA", SECRET);
    world.answers = format!(" {SECRET} \n");
    world
}

fn calls(world: &World) -> Vec<String> {
    world.daemon.as_ref().unwrap().calls()
}

fn config(world: &World) -> String {
    std::fs::read_to_string(world.support().join("config.yaml")).unwrap()
}

#[tokio::test]
async fn a_token_is_stored_here_without_a_daemon() {
    let mut world = world(&[]);
    let stored = world.run(&["auth", "set", "--account", "work", "--token-stdin"]).await;
    assert_eq!((stored.code, stored.stderr.as_str()), (0, ""));
    assert_eq!(
        stored.stdout,
        format!("Forgejo access token for account 'work' {IN_MEMORY}")
    );

    // The hidden prompt says what the token needs. `auth` alone is `auth set`.
    world.is_interactive = true;
    let stored = world.run(&["auth", "--gitea"]).await;
    let (needed, rest) = stored.stdout.split_once("\n\nPaste your ").unwrap();
    assert!(
        needed.starts_with("Gitea token permissions for repository 'acme/api':"),
        "{needed}"
    );
    assert_eq!(
        rest,
        format!("Gitea access token (input hidden), then press Enter:\n\nGitea access token {IN_MEMORY}")
    );
    assert!(!world.is_hidden.as_ref().unwrap().load(Ordering::SeqCst));
    assert!(!world.log.text().contains(SECRET));
}

/// It has spaces, which no token has, and the daemon that runs hears that it may start now.
#[tokio::test]
async fn the_password_of_the_hyper_v_vms_is_stored() {
    let set = ["auth", "set", "--hyperv", "--token-stdin"];
    let mut world = world(&[("reload_config", Ok(None))]);
    world.answers = " a pass phrase \n".to_owned();
    let stored = world.run(&set).await;
    let text = format!("password of the Windows in the Hyper-V VMs {IN_MEMORY}");
    assert_eq!((stored.code, stored.stdout, stored.stderr.as_str()), (0, text, ""));
    assert_eq!(calls(&world), ["reload_config"]);

    let mut world = self::world(&[]);
    world.is_interactive = true;
    let stored = world.run(&["auth", "set", "--hyperv"]).await;
    assert_eq!(stored.code, 0);
    assert!(
        stored.stdout.starts_with("Type the password of hyperv.user"),
        "{}",
        stored.stdout
    );
    world.answers = "\n".to_owned();
    assert_eq!(world.run(&set).await.code, 5);
    assert_eq!(world.run(&["auth", "set", "--hyperv"]).await.code, 5);
    world.answers = "bell\u{7}\n".to_owned();
    let refused = world.run(&set).await;
    assert!(refused.stderr.contains("a password has at least"), "{refused:?}");
    world.is_hidden = None;
    let refused = world.run(&["auth", "set", "--hyperv"]).await;
    assert!(refused.stderr.contains("add --token-stdin"), "{refused:?}");
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    assert_ne!(world.run(&set).await.code, 0);
    // It is no token of an account.
    assert_eq!(world.run(&["auth", "set", "--hyperv", "--gitea"]).await.code, 2);
}

/// It is the daemon that uses the token, so it says at once what the forge thinks of it.
#[tokio::test]
async fn a_daemon_that_runs_stores_the_token() {
    let set = ["auth", "set", "--gitea", "--token-stdin"];
    let world = world(&[("credential_set", Ok(Some(json!({}))))]);
    let stored = world.run(&set).await;
    let text = "Gitea access token stored in the environment\n";
    assert_eq!(
        (stored.code, stored.stdout.as_str(), stored.stderr.as_str()),
        (0, text, "")
    );
    assert_eq!(calls(&world), ["credential_set"]);

    let world = self::world(&[("credential_set", Ok(Some(json!({"problem": "401"}))))]);
    let stored = world.run(&set).await;
    assert_eq!(stored.code, 0);
    assert_eq!(stored.stderr, "warning: the daemon does not use it yet: 401\n");

    let world = self::world(&[("credential_set", Err("the token file is locked"))]);
    let refused = world.run(&set).await;
    assert_eq!(
        (refused.code, refused.stderr.as_str()),
        (5, "kinhin: the token file is locked\n")
    );
    let world = self::world(&[("credential_set", Ok(None))]);
    assert_eq!(world.run(&set).await.code, 5, "an answer without a payload is none");
}

/// Swift's daemon has no such method. It only wants to hear of a token that is stored.
#[tokio::test]
async fn an_older_daemon_hears_of_the_token() {
    let old = ("credential_set", Err("undecodable request"));
    let world = world(std::slice::from_ref(&old));
    let stored = world.run(&["auth", "set", "--account", "work", "--token-stdin"]).await;
    assert_eq!((stored.code, stored.stderr.as_str()), (0, ""));
    assert!(stored.stdout.ends_with(IN_MEMORY), "{stored:?}");
    assert_eq!(calls(&world), ["credential_set", "replace_account_token"]);
    let world = self::world(&[old, ("replace_account_token", Err("401"))]);
    let stored = world.run(&["auth", "set", "--account", "work", "--token-stdin"]).await;
    assert_eq!(
        (stored.code, stored.stderr.as_str()),
        (0, "warning: the daemon does not use it yet: 401\n")
    );
}

#[tokio::test]
async fn nothing_is_stored_without_a_token() {
    let mut world = world(&[("credential_set", Ok(Some(json!({}))))]);
    // Without a terminal nothing shows what is typed, so there is nothing to hide.
    world.answers.clear();
    let refused = world.run(&["auth", "set"]).await;
    assert_eq!(
        (refused.code, refused.stderr.as_str()),
        (5, "kinhin: no token entered\n")
    );
    world.answers = " \n".to_owned();
    let refused = world.run(&["auth", "set", "--token-stdin"]).await;
    assert_eq!(refused.code, 5);
    assert!(
        refused.stderr.contains("no token on stdin; pipe it in: printf"),
        "{refused:?}"
    );
    world.is_interactive = true;
    let refused = world.run(&["auth", "set"]).await;
    assert_eq!(
        (refused.code, refused.stderr.as_str()),
        (5, "kinhin: no token entered\n")
    );
    world.answers = "two words\n".to_owned();
    world.daemon = None;
    let refused = world.run(&["auth", "set", "--token-stdin"]).await;
    assert!(refused.stderr.contains("a space or a line break"), "{refused:?}");

    world.is_hidden = None;
    let refused = world.run(&["auth", "set"]).await;
    assert!(refused.stderr.contains("add --token-stdin"), "{refused:?}");
    let unknown = world.run(&["auth", "set", "--account", "nobody"]).await;
    assert!(unknown.stderr.contains("no account 'nobody' in config"), "{unknown:?}");
    // Never an argument, which others can read. It is not repeated either.
    let refused = world.run(&["auth", "set", "--token", SECRET]).await;
    assert_eq!(refused.code, 2);
    assert!(
        refused.stderr.contains("--token-stdin") && !refused.stderr.contains(SECRET),
        "{refused:?}"
    );
    let refused = world.run(&["auth", "set", &format!("--token={SECRET}")]).await;
    assert!(refused.code == 2 && !refused.stderr.contains(SECRET), "{refused:?}");
    world.is_deaf = true;
    for command in [
        &["auth", "set"][..],
        &["auth", "set", "--hyperv"],
        &["auth", "add", "x", "--github", "--scope", "a/b"],
    ] {
        assert!(world.run(command).await.stderr.contains("cannot listen for signals"));
    }
}

#[tokio::test]
async fn an_interrupt_changes_nothing() {
    let set = ["auth", "set", "--token-stdin"];
    let add = ["auth", "add", "new", "--github", "--scope", "a/b", "--token-stdin"];
    let hyperv = ["auth", "set", "--hyperv"];
    for command in [&set[..], &["auth", "set"], &hyperv, &add] {
        let mut world = world(&[]);
        world.is_interactive = true;
        let (ask, asked) = mpsc::unbounded_channel();
        ask.send(()).unwrap();
        *world.interrupts.lock().unwrap() = Some(asked);
        let ended = world.run(command).await;
        assert_eq!(
            (ended.code, ended.stderr.as_str()),
            (130, "cancelled — nothing was stored\n")
        );
        assert_eq!(config(&world), CONFIG);
    }
}

#[tokio::test]
async fn an_account_is_added_with_its_token() {
    let world = world(&[]);
    let add = [
        "auth",
        "add",
        "new",
        "--gitea",
        "--scope",
        "acme/web",
        "--instance",
        "https://git.example.com",
    ];
    let added = world.run(&add).await;
    let text = "account 'new' added to config (gitea: acme/web)\nnext: kinhin auth set --account new\n";
    assert_eq!(
        (added.code, added.stdout.as_str(), added.stderr.as_str()),
        (0, text, "")
    );
    let new = config(&world);
    assert!(
        new.contains("acme/web") && new.contains("# ours"),
        "the rest stays: {new}"
    );
    let twice = world.run(&add).await;
    assert_eq!(twice.code, 5);
    assert!(
        twice.stderr.contains("an account named 'new' already exists"),
        "{twice:?}"
    );
    assert_eq!(config(&world), new);

    // The daemon gets the config after the token, so that it can use both.
    let world = self::world(&[("credential_set", Ok(Some(json!({}))))]);
    let added = world
        .run(&["auth", "add", "hub", "--github", "--scope", "acme", "--token-stdin"])
        .await;
    let text = "account 'hub' added to config (github: acme)\ntoken stored in the environment\n";
    assert_eq!(
        (added.code, added.stdout.as_str(), added.stderr.as_str()),
        (0, text, "")
    );
    assert_eq!(calls(&world), ["credential_set", "reload_config"]);
    let world = self::world(&[("reload_config", Err("reload failed: no token"))]);
    let added = world.run(&["auth", "add", "hub", "--github", "--scope", "acme"]).await;
    let warning = "warning: the daemon does not use the new config yet: reload failed: no token\n";
    assert_eq!((added.code, added.stderr.as_str()), (0, warning));
}

#[tokio::test]
async fn an_account_that_cannot_be_is_not_added() {
    let mut world = world(&[]);
    for (command, code, expected) in [
        (
            &["Bad Name", "--github", "--scope", "a/b"][..],
            2,
            "'Bad Name' must be lowercase letters",
        ),
        (&["new", "--scope", "a/b"], 2, "choose exactly one of --github, "),
        (
            &["new", "--gitea", "--github", "--scope", "a/b"],
            2,
            "cannot be used with",
        ),
        (
            &["new", "--gitlab"],
            2,
            "--scope is required (a GitLab project or group path",
        ),
        (&["new", "--gitea", "--scope", "a/b"], 5, "instance is required"),
        (
            &[
                "new",
                "--gitea",
                "--scope",
                "a/b",
                "--instance",
                "http://git.example.com",
            ],
            5,
            "allow_insecure_http: true",
        ),
    ] {
        let refused = world.run(&[&["auth", "add"], command].concat()).await;
        assert!(refused.code == code && refused.stderr.contains(expected), "{refused:?}");
    }
    world.answers = String::new();
    let refused = world
        .run(&["auth", "add", "new", "--github", "--scope", "a/b", "--token-stdin"])
        .await;
    assert!(refused.stderr.contains("no token on stdin"), "{refused:?}");
    assert_eq!(config(&world), CONFIG);
    // It is no command to make a config.
    let refused = World::new()
        .run(&["auth", "add", "new", "--github", "--scope", "a/b"])
        .await;
    assert!(refused.stderr.contains("run `kinhin config init`"), "{refused:?}");
}

#[tokio::test]
async fn an_account_is_removed_with_its_token() {
    let world = world(&[]);
    let unknown = world.run(&["auth", "remove", "nobody"]).await;
    assert_eq!(
        (unknown.code, unknown.stderr.as_str()),
        (5, "kinhin: no account 'nobody' in the accounts: list\n")
    );
    let removed = world.run(&["auth", "remove", "work"]).await;
    let text = "account 'work' removed (config entry and stored token)\n";
    assert_eq!(
        (removed.code, removed.stdout.as_str(), removed.stderr.as_str()),
        (0, text, "")
    );
    assert!(!config(&world).contains("work"));

    let world = self::world(&[("credential_delete", Err("locked"))]);
    let removed = world.run(&["auth", "remove", "work"]).await;
    let text = "kinhin: account 'work' is no longer in the config, but its token may still be stored: locked\n";
    assert_eq!(
        (removed.code, removed.stdout.as_str(), removed.stderr.as_str()),
        (5, "", text)
    );
    assert_eq!(calls(&world), ["credential_delete", "reload_config"]);
}

#[tokio::test]
async fn a_token_is_removed() {
    let world = world(&[("credential_delete", Ok(None))]);
    let removed = world.run(&["auth", "clear", "--account", "work"]).await;
    let text = "Forgejo access token for account 'work' removed\n";
    assert_eq!(
        (removed.code, removed.stdout.as_str(), removed.stderr.as_str()),
        (0, text, "")
    );
    assert_eq!(calls(&world), ["credential_delete"]);

    let world = self::world(&[("credential_delete", Err("undecodable request"))]);
    assert_eq!(world.run(&["auth", "clear", "--account", "work"]).await.code, 0);
    let unknown = world.run(&["auth", "clear", "--gitlab"]).await;
    assert_eq!(unknown.code, 5);
}

#[tokio::test]
async fn a_list_shows_no_token() {
    let world = world(&[]);
    let listed = world.run(&["auth", "list"]).await;
    let text = "gitea\tgitea\tacme/api @ http://127.0.0.1:1\ttoken stored\n\
                work\tforgejo\tacme @ http://127.0.0.1:1\tno token\n";
    assert_eq!(
        (listed.code, listed.stdout.as_str(), listed.stderr.as_str()),
        (0, text, "")
    );
    let document = world.run(&["auth", "list", "--json"]).await.json();
    assert_eq!(
        (&document[0]["token"], &document[1]["token"]),
        (&json!("stored"), &json!("none"))
    );

    world.write("config.yaml", "accounts: []\nnonsense: 1\n");
    let listed = world.run(&["auth", "list"]).await;
    assert_eq!((listed.code, listed.stdout.as_str()), (0, "no accounts configured\n"));
    assert!(
        listed.stderr.starts_with("warning: the config does not load: "),
        "{listed:?}"
    );
    let none = World::new().run(&["auth", "repair"]).await;
    let text = "no tokens stored; store a token first: kinhin auth set\n";
    assert_eq!((none.code, none.stdout.as_str()), (1, text));
}

#[tokio::test]
async fn the_status_document_asks_no_forge() {
    let world = world(&[]);
    let all = world.run(&["auth", "status", "--json"]).await;
    let document = all.json();
    assert_eq!((all.code, &document["allGood"]), (1, &json!(false)));
    assert_eq!(document["accounts"].as_array().unwrap().len(), 2);
    assert!(!all.stdout.contains(SECRET));
    let one = world.run(&["auth", "status", "--json", "--account", "gitea"]).await;
    let document = one.json();
    assert_eq!((one.code, &document["allGood"]), (0, &json!(true)));
    let sizes = ["accounts", "forges"].map(|key| document[key].as_array().unwrap().len());
    assert_eq!(sizes, [1, 1]);
    let quiet = world.run(&["auth", "status", "--json", "-q", "--forgejo"]).await;
    assert_eq!((quiet.code, quiet.stdout.as_str()), (1, ""));
    let unknown = world.run(&["auth", "status", "--json", "--gitlab"]).await;
    assert_eq!(unknown.code, 5);
}

#[tokio::test]
async fn a_status_asks_the_forge() {
    let world = world(&[]);
    let missing = world.run(&["auth", "status", "--account", "work"]).await;
    let text = "no Forgejo access token for account 'work' stored\n";
    assert_eq!((missing.code, missing.stdout.as_str()), (1, text));
    let failed = world.run(&["auth", "status", "--gitea"]).await;
    let first = "token stored, checking acme/api @ http://127.0.0.1:1…\ntoken check failed: ";
    assert!(failed.code == 1 && failed.stdout.starts_with(first), "{failed:?}");
    assert!(
        failed
            .stdout
            .contains("\n\nGitea token permissions for repository 'acme/api':"),
        "{failed:?}"
    );
    let quiet = world.run(&["auth", "status", "--gitea", "-q"]).await;
    assert_eq!((quiet.code, quiet.stdout.as_str(), quiet.stderr.as_str()), (1, "", ""));
    let unknown = world.run(&["auth", "status", "--gitlab"]).await;
    assert_eq!(unknown.code, 5);

    // A token can wait for its account.
    let mut world = World::new();
    world.set("KINHIN_TOKEN_GITHUB", SECRET);
    let waiting = world.run(&["auth", "status"]).await;
    let text = "kinhin: no github account in config — add one before checking the GitHub token\n";
    assert_eq!((waiting.code, waiting.stderr.as_str()), (5, text));
}

/// What goes wrong before anything is changed ends the command, and nothing is lost.
#[tokio::test]
async fn a_machine_that_is_not_set_up_right_stops_every_command() {
    let mut world = world(&[]);
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    for command in [
        &["auth", "set", "--gitea", "--token-stdin"][..],
        &["auth", "add", "more", "--github", "--scope", "acme"],
        &["auth", "list"],
        &["auth", "remove", "work"],
        &["auth", "repair"],
        &["auth", "status"],
        &["auth", "clear", "--gitea"],
        &["sandbox", "status"],
    ] {
        assert_eq!(world.run(command).await.code, 1, "{command:?}");
    }
    assert_eq!(config(&world), CONFIG);
}

/// An account is only removed when the rest of the file stays a config.
#[tokio::test]
async fn an_account_that_the_file_needs_stays() {
    let world = world(&[]);
    let needed = CONFIG.replace("- {name: work", "- &work {name: work") + "x-copy: *work\n";
    world.write("config.yaml", &needed);
    let refused = world.run(&["auth", "remove", "work"]).await;
    assert_eq!((refused.code, refused.stdout.as_str()), (5, ""), "{refused:?}");
    assert_eq!(config(&world), needed);
}

/// A daemon that runs but does not do it is no reason to write beside it.
#[tokio::test]
async fn a_daemon_that_fails_is_not_passed_by() {
    let world = world(&[
        ("credential_set", Ok(None)),
        ("credential_delete", Err("the store is locked")),
    ]);
    let set = world.run(&["auth", "set", "--gitea", "--token-stdin"]).await;
    assert!(set.code != 0 && !set.stderr.is_empty(), "{set:?}");
    let add = ["auth", "add", "more", "--github", "--scope", "acme", "--token-stdin"];
    let added = world.run(&add).await;
    assert!(added.code != 0 && added.stdout.contains("added to config"), "{added:?}");
    let cleared = world.run(&["auth", "clear", "--gitea"]).await;
    assert_eq!(
        (cleared.code, cleared.stderr.as_str()),
        (5, "kinhin: the store is locked\n")
    );
}

/// A server that lets the token do everything.
#[tokio::test]
async fn a_token_that_works_is_a_good_status() {
    let server = MockServer::start().await;
    let answer = |body: serde_json::Value| ResponseTemplate::new(200).set_body_json(body);
    let version = Mock::given(path("/api/v1/version")).respond_with(answer(json!({"version": "1.25.0"})));
    version.mount(&server).await;
    let rest = answer(json!({"token": "a-registration-token", "runners": [], "jobs": [], "total_count": 0}));
    Mock::given(any())
        .respond_with(rest)
        .with_priority(9)
        .mount(&server)
        .await;
    let world = world(&[]);
    world.write("config.yaml", &CONFIG.replace("http://127.0.0.1:1", &server.uri()));
    let status = world.run(&["auth", "status", "--gitea"]).await;
    let place = format!("acme/api @ {}", server.uri());
    let text = format!("token stored, checking {place}…\ntoken works against {place}\n");
    assert_eq!((status.code, status.stdout, status.stderr.as_str()), (0, text, ""));
}

/// `scripts/golden/expected/keychain-verify.txt`
#[tokio::test]
async fn the_environment_is_no_keychain_to_verify() {
    let world = World::new();
    for word in ["keychain-verify", "--keychain-verify"] {
        let answer = world.run(&[word]).await;
        let text = "environment mode: no Keychain to verify\n";
        assert_eq!(
            (answer.code, answer.stdout.as_str(), answer.stderr.as_str()),
            (2, "", text)
        );
    }
    assert_eq!(world.run(&["--keychain-verify", "now"]).await.code, 2);
}

/// Not the store of who runs the tests: on Linux it is a file of the test's own, and a debug build opens none on macOS.
#[cfg(unix)]
#[tokio::test]
async fn a_store_is_verified_without_the_environment() {
    let mut world = World::new();
    world.environment.remove(std::ffi::OsStr::new("KINHIN_TOKEN_STORE"));
    let answer = world.run(&["keychain-verify"]).await;
    let text = if cfg!(target_os = "macos") {
        "keychain enumerate failed: "
    } else {
        "no tokens stored: nothing to verify\n"
    };
    assert_eq!((answer.code, answer.stdout.as_str()), (2, ""));
    assert!(answer.stderr.starts_with(text), "{answer:?}");
}
