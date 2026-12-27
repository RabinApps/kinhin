//! `auth relay`, `start --relay` and `relay`, against a server that answers like a Relay. `RelayCommandTests`.

use kinhin_core::paths::Platform;
use kinhin_testkit::command::Reply as Ran;
use serde_json::{Value, json};
use wiremock::matchers::{method, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::start::{DOCKER, status};
use crate::world::{Reply, Script, World};

const TOKEN: &str = "relay-machine-token";

/// A Relay that answers `answers`: a method, a path, a status and a body.
async fn relay(answers: &[(&str, &str, u16, Value)]) -> MockServer {
    let server = MockServer::start().await;
    for (verb, at, status, body) in answers {
        let answer = ResponseTemplate::new(*status).set_body_json(body);
        let mock = Mock::given(method(*verb)).and(path(*at)).respond_with(answer);
        mock.mount(&server).await;
    }
    server
}

/// One that approves every machine, which then takes jobs from `workspaces`.
async fn welcoming(workspaces: &[&str]) -> MockServer {
    let workspaces: Vec<_> = workspaces.iter().map(|name| json!({"name": name})).collect();
    let code = json!({
        "device_code": "device-code-of-this-test", "user_code": "ABCD-1234", "expires_in": 60, "interval": 0.01,
        "verification_uri": "https://relay.example.com/device",
    });
    let claimed = json!({
        "machine": {"id": "m-1", "name": "Mini"}, "token": TOKEN, "workspaces": workspaces,
    });
    relay(&[
        ("POST", "/api/auth/device/code", 200, code),
        (
            "POST",
            "/api/auth/device/token",
            200,
            json!({"access_token": "session-of-this-test"}),
        ),
        ("POST", "/api/machines/claim", 200, claimed),
    ])
    .await
}

fn world(accounts: &str, daemon: &[(&'static str, Reply)]) -> World {
    let mut world = World::new();
    world.daemon = (!daemon.is_empty()).then(|| Script::new(daemon));
    world.platform = Platform::Linux;
    world.write("config.yaml", &format!("accounts: [{accounts}]\n{DOCKER}"));
    world
}

fn config(world: &World) -> String {
    std::fs::read_to_string(world.support().join("config.yaml")).unwrap()
}

/// A machine that signed in to `server` as the account `relay`.
fn signed_in(server: &MockServer) -> World {
    let uri = server.uri();
    let mut world = world(
        &format!("{{name: relay, forge: kinhin-relay, scope: m-1, instance: '{uri}'}}"),
        &[],
    );
    world.set("KINHIN_TOKEN_RELAY", TOKEN);
    world
}

const GITEA: &str = "{name: relay, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";

#[tokio::test]
async fn a_machine_signs_in() {
    let server = welcoming(&["Acme", "Beta", "Gamma"]).await;
    let mut world = world(
        "{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}",
        &[],
    );
    world.set("DISPLAY", ":0");
    world.runner.on("xdg-open", [Ran::says(""), Ran::says("")]);
    let sign_in = ["auth", "relay", "--server", &server.uri()];
    let done = world.run(&sign_in).await;
    assert_eq!((done.code, done.stderr.as_str()), (0, ""));
    let link = done.stdout.lines().nth(1).unwrap().trim();
    assert!(
        link.starts_with("https://relay.example.com/device?user_code=ABCD-1234&name="),
        "{link}"
    );
    let expected = format!(
        "To sign this machine in to Kinhin Relay, approve code ABCD-1234 at:\n  {link}\n\
         Waiting for approval… (Ctrl-C to cancel)\nSigned in as Mini (account 'relay', machine m-1).\n\
         It takes jobs from Acme, Beta and Gamma.\nStart the fleet to go online: kinhin start\n"
    );
    assert_eq!(done.stdout, expected);
    assert!(!world.log.text().contains(TOKEN));
    // The browser goes on when the command is done.
    let calls = world.runner.calls();
    assert_eq!((calls.len(), calls[0].last().unwrap().as_str()), (1, link));
    let text = config(&world);
    for part in [
        "name: gitea",
        "name: \"relay\"",
        "forge: kinhin-relay",
        "scope: \"m-1\"",
        &server.uri(),
    ] {
        assert!(text.contains(part), "{part}: {text}");
    }

    // Again: the account gets what is new, and there is still one.
    world.write("config.yaml", &text.replace("m-1", "m-0"));
    let again = [&sign_in[..], &["--no-browser"]].concat();
    assert_eq!(world.run(&again).await.code, 0);
    assert_eq!(config(&world), text);
    assert_eq!(world.runner.calls().len(), 1);
}

#[tokio::test]
async fn a_daemon_that_runs_hears_of_the_machine() {
    let server = welcoming(&[]).await;
    let stored = json!({"state": "present"});
    let world = world("", &[("credential_set", Ok(Some(stored))), ("reload_config", Ok(None))]);
    let done = world.run(&["auth", "relay", "--server", &server.uri()]).await;
    assert_eq!((done.code, done.stderr.as_str()), (0, ""));
    let hint = "\nIt takes jobs from no workspace yet: kinhin relay workspaces add WORKSPACE\n";
    assert!(done.stdout.contains(hint), "{}", done.stdout);
    let daemon = world.daemon.as_ref().unwrap();
    assert_eq!(daemon.calls(), ["credential_set", "reload_config"]);
}

#[tokio::test]
async fn a_machine_that_cannot_sign_in_changes_nothing() {
    let server = welcoming(&[]).await;
    let uri = server.uri();
    let world = world(GITEA, &[]);
    let before = config(&world);
    for (arguments, code, text) in [
        (
            vec!["--server", &uri],
            2,
            "account 'relay' is a Gitea account; pick another --account",
        ),
        (
            vec!["--account", "No Name"],
            2,
            "the name of an account: 'No Name' must be",
        ),
        (
            vec!["--account", "r", "--server", "http://relay.lan"],
            3,
            "'http://relay.lan' is not a Kinhin Relay server URL",
        ),
        (
            vec!["--account", "r", "--server", "http://127.0.0.1:1"],
            4,
            "Kinhin Relay did not answer",
        ),
    ] {
        let refused = world.run(&[&["auth", "relay"], &arguments[..]].concat()).await;
        assert_eq!(refused.code, code, "{refused:?}");
        assert!(refused.stderr.starts_with(&format!("kinhin: {text}")), "{refused:?}");
    }
    assert_eq!(config(&world), before);

    // Nobody is asked to approve a machine that cannot be saved.
    let empty = World::new();
    let missing = empty.run(&["auth", "relay", "--server", &uri]).await;
    assert_eq!(missing.code, 3);
    assert!(
        missing.stderr.starts_with("kinhin: config not found at "),
        "{missing:?}"
    );
    empty.write("config.yaml", "accounts: [");
    let broken = empty.run(&["auth", "relay", "--server", &uri]).await;
    assert_eq!((broken.code, broken.stdout.as_str()), (3, ""));
    assert!(server.received_requests().await.unwrap().is_empty());
}

/// Whoever approves it can take long, and somebody else can write the files meanwhile.
#[tokio::test]
async fn a_sign_in_can_fail_late() {
    let code = json!({
        "device_code": "device-code-of-this-test", "user_code": "ABCD-1234", "expires_in": 60, "interval": 0.01,
        "verification_uri": "https://relay.example.com/device",
    });
    let denied = json!({"error": "access_denied"});
    let server = relay(&[
        ("POST", "/api/auth/device/code", 200, code),
        ("POST", "/api/auth/device/token", 400, denied),
    ])
    .await;
    let mut world = world("", &[]);
    let refused = world.run(&["auth", "relay", "--server", &server.uri()]).await;
    assert_eq!(refused.code, 5);
    assert_eq!(refused.stderr, "kinhin: The sign-in was denied in the browser.\n");

    // The config cannot have a name twice, but one that does not load can.
    let server = welcoming(&[]).await;
    world.write(
        "config.yaml",
        &format!("accounts: [{GITEA}, {{name: a, forge: gitea}}]\nnonsense: 1\n{DOCKER}"),
    );
    let warned = world
        .run(&["auth", "relay", "--account", "r", "--server", &server.uri()])
        .await;
    assert!(
        warned.stderr.starts_with("warning: the config does not load: "),
        "{warned:?}"
    );

    world.daemon = Some(Script::new(&[("credential_set", Err("the store is locked"))]));
    world.write("config.yaml", &format!("accounts: []\n{DOCKER}"));
    let unsaved = world.run(&["auth", "relay", "--server", &server.uri()]).await;
    assert_eq!(
        (unsaved.code, unsaved.stderr.as_str()),
        (5, "kinhin: the store is locked\n")
    );
}

#[tokio::test]
async fn a_start_signs_in_first() {
    let server = welcoming(&["Acme"]).await;
    let uri = server.uri();
    let daemon = || {
        [
            ("credential_set", Ok(Some(json!({"state": "present"})))),
            ("status", Ok(Some(status(false, false)))),
            ("status", Ok(Some(status(true, false)))),
        ]
    };
    // The name of the usual account is taken.
    let world = world(GITEA, &daemon());
    let started = world.run(&["start", "--relay", &uri]).await;
    assert_eq!((started.code, started.stderr.as_str()), (0, ""));
    for part in [
        "\nSigned in as Mini (account 'relay-127-0-0-1', machine m-1).\n",
        "\ndaemon fleet started (`kinhin stop` stops it)\n",
    ] {
        assert!(started.stdout.contains(part), "{part}: {}", started.stdout);
    }
    assert!(!started.stdout.contains("Start the fleet"), "{}", started.stdout);

    // There is an account of this Relay. With a token there is nothing to do, and without one it gets a new one.
    let mut known = signed_in(&server);
    known.daemon = Some(Script::new(&daemon()));
    known.set("KINHIN_RELAY_URL", &uri);
    let started = known.run(&["start"]).await;
    assert_eq!(started.stdout, "daemon fleet started (`kinhin stop` stops it)\n");
    known.set("KINHIN_TOKEN_RELAY", "");
    known.daemon = Some(Script::new(&daemon()));
    let started = known.run(&["start"]).await;
    assert!(started.stdout.contains("(account 'relay', machine m-1)"), "{started:?}");

    let wrong = known.run(&["start", "--relay", "nonsense"]).await;
    assert_eq!(wrong.code, 3, "{wrong:?}");
    let empty = World::new().run(&["start", "--relay", &uri]).await;
    assert_eq!(empty.code, 3, "{empty:?}");
}

/// Such an account can also be typed by hand.
#[tokio::test]
async fn a_machine_token_can_be_stored_by_hand() {
    let mut world = world("{name: relay, forge: kinhin-relay, scope: m-1}", &[]);
    world.answers = format!("{TOKEN}\n");
    let stored = world.run(&["auth", "set", "--kinhin-relay", "--token-stdin"]).await;
    assert_eq!(stored.code, 0, "{stored:?}");
    assert!(
        stored
            .stdout
            .starts_with("Kinhin Relay machine token for account 'relay' stored"),
        "{stored:?}"
    );
    world.write("config.yaml", DOCKER);
    let missing = world.run(&["auth", "set", "--kinhin-relay", "--token-stdin"]).await;
    let text = "kinhin: no Kinhin Relay account in config — sign this machine in first: kinhin auth relay\n";
    assert_eq!((missing.code, missing.stderr.as_str()), (5, text));
}

/// Nothing is known of the account that has the name, because its forge is none, but the name is taken.
#[tokio::test]
async fn an_account_that_cannot_be_added_is_a_failure() {
    let server = welcoming(&[]).await;
    let world = world("{name: relay, forge: nonsense, scope: a}", &[]);
    let refused = world.run(&["auth", "relay", "--server", &server.uri()]).await;
    assert_eq!(refused.code, 5, "{refused:?}");
    assert!(!refused.stdout.contains("Signed in"), "{refused:?}");
}

/// Without a daemon the fleet runs here afterwards, and is told to end at once.
#[tokio::test]
async fn a_start_without_a_daemon_signs_in_too() {
    let server = welcoming(&["Acme"]).await;
    let mut world = world("", &[]);
    world.set("KINHIN_DOCKER_PATH", "no-docker");
    let outcome = world.run(&["start", "--relay", &server.uri()]).await;
    assert!(outcome.stdout.contains("\nSigned in as Mini "), "{outcome:?}");
    assert!(
        outcome.stdout.ends_with("\nstopping…\n") || outcome.code == 4,
        "{outcome:?}"
    );
}

#[tokio::test]
async fn an_account_has_to_be_chosen() {
    let two = "{name: a, forge: kinhin-relay, scope: m-1}, {name: b, forge: kinhin-relay, scope: m-2}";
    for (accounts, arguments, code, text) in [
        (
            GITEA,
            &["relay", "share"][..],
            3,
            "no Kinhin Relay account in the config: sign this machine in with kinhin auth relay",
        ),
        (
            two,
            &["relay", "share"],
            2,
            "several Kinhin Relay accounts: pick one with --account NAME",
        ),
        (
            two,
            &["relay", "share", "--account", "c"],
            3,
            "no Kinhin Relay account named 'c' in the config",
        ),
        (
            two,
            &["relay", "--account", "b", "share"],
            5,
            "account 'b' has no machine token: kinhin auth relay --account b",
        ),
    ] {
        let refused = world(accounts, &[]).run(arguments).await;
        assert_eq!((refused.code, refused.stderr), (code, format!("kinhin: {text}\n")));
    }
}

/// The token file is damaged. Windows would open the real store of this user, and a debug build on macOS has none.
#[cfg(target_os = "linux")]
#[tokio::test]
async fn a_token_that_cannot_be_read_is_an_auth_failure() {
    let mut world = world("{name: relay, forge: kinhin-relay, scope: m-1}", &[]);
    world.set("KINHIN_TOKEN_STORE", "");
    world.write("tokens-com.kinhin.runner.json", "nonsense");
    let refused = world.run(&["relay", "share"]).await;
    assert_eq!(refused.code, 5, "{refused:?}");
    assert!(!refused.stderr.contains("no machine token"), "{refused:?}");
}

fn workspaces(used: &[Value], others: &[Value], sharing: &str) -> Value {
    json!({
        "machine": {"id": "m-1", "name": "Mini", "sharing": sharing}, "workspaces": used, "others": others,
    })
}

#[tokio::test]
async fn workspaces_are_shown_and_chosen() {
    let (acme, beta) = (
        json!({"id": "w-1", "name": "Acme"}),
        json!({"id": "w-2", "name": "Beta Team", "slug": "beta"}),
    );
    let now = workspaces(std::slice::from_ref(&acme), std::slice::from_ref(&beta), "only_me");
    let both = workspaces(&[acme.clone(), beta.clone()], &[], "only_me");
    let none = workspaces(&[], &[acme, beta], "only_me");
    let server = relay(&[
        ("GET", "/api/machines/me/workspaces", 200, now.clone()),
        ("PUT", "/api/machines/me/workspaces/w-2", 200, both),
        ("DELETE", "/api/machines/me/workspaces/w-1", 200, none),
    ])
    .await;
    let world = signed_in(&server);
    let shown = world.run(&["relay", "workspaces"]).await;
    let expected = "Mini takes jobs from Acme.\nIt could also take jobs from: Beta Team\n";
    assert_eq!((shown.code, shown.stdout.as_str()), (0, expected));
    assert_eq!(world.run(&["relay", "workspaces", "--json"]).await.json(), now);
    for name in ["w-2", "beta team", "BETA"] {
        let added = world.run(&["relay", "workspaces", "add", name]).await;
        assert_eq!(added.stdout, "Mini takes jobs from Acme and Beta Team.\n", "{name}");
    }
    let removed = world.run(&["relay", "workspaces", "remove", "acme"]).await;
    let expected = "Mini takes jobs from no workspace.\nIt could also take jobs from: Acme and Beta Team\n";
    assert_eq!(removed.stdout, expected);
    for (action, name) in [("add", "Acme"), ("remove", "beta")] {
        let unknown = world.run(&["relay", "workspaces", action, name]).await;
        let text = format!("kinhin: no workspace '{name}' to {action}\n");
        assert_eq!((unknown.code, unknown.stderr), (2, text));
    }
}

#[tokio::test]
async fn a_machine_is_shared() {
    for (sharing, shown) in [("only_me", "only-me"), ("friends", "friends")] {
        let server = relay(&[("GET", "/api/machines/me/workspaces", 200, workspaces(&[], &[], sharing))]).await;
        let now = signed_in(&server).run(&["relay", "share"]).await;
        assert_eq!(now.stdout, format!("Mini is shared with: {shown}\n"));
    }
    for (choice, sharing, said) in [
        ("only-me", "only_me", "Now runs only jobs you started.\n"),
        ("anyone", "anyone", "Now runs any job in its workspaces.\n"),
    ] {
        let answer = json!({"machine": {"id": "m-1", "sharing": sharing}});
        let server = relay(&[("PUT", "/api/machines/me/sharing", 200, answer)]).await;
        let world = signed_in(&server);
        assert_eq!(world.run(&["relay", "share", choice]).await.stdout, said);
        let refused = world.run(&["relay", "share", "nobody"]).await;
        assert_eq!(refused.code, 2);
        assert!(
            refused.stderr.contains("use kinhin relay share only-me or"),
            "{refused:?}"
        );
    }
}

#[tokio::test]
async fn settings_are_shown_and_changed() {
    let values = |workspaces: &[&str], is_open: bool| {
        json!({
            "sharing": "anyone", "workspaces": workspaces, "cacheGb": 5, "cacheTotalGb": 50, "cacheDays": 14,
            "dockerCacheGb": 10, "localNetwork": is_open,
        })
    };
    let server = relay(&[
        (
            "GET",
            "/api/machines/me/settings",
            200,
            json!({"values": values(&["w-1", "w-2"], false)}),
        ),
        (
            "PUT",
            "/api/machines/me/settings",
            200,
            json!({"values": values(&[], true)}),
        ),
    ])
    .await;
    let world = signed_in(&server);
    let shown = world.run(&["relay", "settings"]).await;
    let rows = |workspaces: &str, network: &str| {
        format!(
            "sharing         anyone\nworkspaces      {workspaces}\ncache-gb        5\ncache-total-gb  50\n\
             cache-days      14\ndocker-cache-gb 10\nlocal-network   {network}\n"
        )
    };
    assert_eq!((shown.code, shown.stdout), (0, rows("w-1, w-2", "off")));
    let changed = world.run(&["relay", "settings", "local-network", "on"]).await;
    assert_eq!(changed.stdout, rows("none", "on"));
    let requests = server.received_requests().await.unwrap();
    let sent: Value = serde_json::from_slice(&requests.last().unwrap().body).unwrap();
    assert_eq!(sent, json!({"localNetwork": true}));
    let document = world.run(&["relay", "settings", "--json"]).await.json();
    assert_eq!(document, values(&["w-1", "w-2"], false));

    let wrong = world.run(&["relay", "settings", "cache-gb", "many"]).await;
    let text = "kinhin: 'many' isn't a value for 'cache-gb' (keys: sharing, workspaces, cache-gb, cache-total-gb, \
                cache-days, docker-cache-gb, local-network)\n";
    assert_eq!((wrong.code, wrong.stderr.as_str()), (2, text));
    assert_eq!(world.run(&["relay", "settings", "cache-gb"]).await.code, 2);
}

#[tokio::test]
async fn jobs_are_listed() {
    let page = json!({"active": [], "jobs": [{"id": 7, "name": "test", "conclusion": "success"}], "next": null});
    let job = json!({"job": {"id": 7}, "steps": [], "failure": null});
    let server = relay(&[
        ("GET", "/api/machines/me/jobs", 200, page.clone()),
        ("GET", "/api/machines/me/jobs/7", 200, job.clone()),
        ("GET", "/api/machines/me/jobs/-17", 200, job.clone()),
    ])
    .await;
    let world = signed_in(&server);
    let filters = [
        "--limit",
        "5",
        "--before",
        "9",
        "--since",
        "1",
        "--repo",
        "acme/web",
        "--workflow",
        "CI",
    ];
    let listed = [&["relay", "jobs", "--result", "success"], &filters[..]].concat();
    let listed = world.run(&listed).await;
    let expected = "✓ 7  test\nSteps for one job: kinhin relay jobs ID\n";
    assert_eq!((listed.code, listed.stdout.as_str()), (0, expected));
    let requests = server.received_requests().await.unwrap();
    assert_eq!(
        requests[0].url.query().unwrap(),
        "limit=5&before=9&since=1&repo=acme%2Fweb&workflow=CI&result=success"
    );
    assert_eq!(world.run(&["relay", "jobs", "--json"]).await.json(), page);
    assert_eq!(world.run(&["relay", "jobs", "7"]).await.json(), job);
    assert_eq!(world.run(&["relay", "jobs", "-17"]).await.json(), job);
    let gone = world.run(&["relay", "jobs", "8"]).await;
    let text = "kinhin: job 8 didn't run on this machine, or it's older than a week\n";
    assert_eq!((gone.code, gone.stderr.as_str()), (1, text));
}

#[tokio::test]
async fn feedback_is_sent() {
    let server = relay(&[("POST", "/api/machines/me/feedback", 200, json!({}))]).await;
    let world = signed_in(&server);
    let sent = world
        .run(&["relay", "feedback", "works", "well", "--category", "bug"])
        .await;
    assert_eq!((sent.code, sent.stdout.as_str()), (0, "Sent. Thanks for telling us.\n"));
    let requests = server.received_requests().await.unwrap();
    let body: Value = serde_json::from_slice(&requests[0].body).unwrap();
    assert_eq!(
        body,
        json!({"message": "works well", "category": "bug", "contact": true})
    );
    let empty = world.run(&["relay", "feedback", " "]).await;
    assert_eq!(empty.code, 2);
    assert_eq!(empty.stderr, "kinhin: say what to send: kinhin relay feedback \"…\"\n");
    assert_eq!(
        world
            .run(&["relay", "feedback", "x", "--category", "praise"])
            .await
            .code,
        2
    );
}

/// Each command says what the server did not do, with an exit code of its own for a token that is not good any more.
#[tokio::test]
async fn a_server_that_refuses_is_a_failure() {
    let commands = [
        &["relay", "workspaces"][..],
        &["relay", "share"],
        &["relay", "share", "anyone"],
        &["relay", "settings"],
        &["relay", "settings", "cache-gb", "1"],
        &["relay", "jobs"],
        &["relay", "jobs", "7"],
        &["relay", "feedback", "hello"],
    ];
    for (status, code) in [(401, 5), (500, 4)] {
        let server = MockServer::start().await;
        let answer = ResponseTemplate::new(status);
        Mock::given(wiremock::matchers::any())
            .respond_with(answer)
            .mount(&server)
            .await;
        let world = signed_in(&server);
        for command in commands {
            let refused = world.run(command).await;
            assert_eq!(refused.code, code, "{command:?}: {refused:?}");
            assert!(!refused.stderr.contains(TOKEN), "{refused:?}");
        }
    }
    let some = workspaces(&[], &[json!({"id": "w-1", "name": "Acme"})], "anyone");
    let server = relay(&[("GET", "/api/machines/me/workspaces", 200, some)]).await;
    let refused = signed_in(&server).run(&["relay", "workspaces", "add", "Acme"]).await;
    assert_eq!(refused.code, 4, "{refused:?}");
}
