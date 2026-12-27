//! The calls that look at the machine and its config. They work without a fleet.

use std::collections::BTreeMap;
use std::sync::atomic::Ordering;

use kinhin_core::host;
use kinhin_core::paths::Platform;
use kinhin_daemon::{Client, ContainerFindings, TartFindings};
use kinhin_domain::{HostOs, RuntimeHealth};
use kinhin_schema::rpc::{
    ConfigReply, ConfigValidateRequest, ConfigValidation, DoctorReply, DoctorReplyInstall, DoctorRequest,
    HostInfoReply, HostInfoReplySystem, RpcMethod, RuntimeId, SetupProblem,
};
use kinhin_testkit::command::Reply;
use serde_json::json;

use crate::images::with_docker;
use crate::jobs::working;
use crate::world::{CONFIG, PANIC, World, ask, read};

/// What `kinhin config init` leaves: a file nobody has filled in.
fn without_accounts() -> String {
    let rest = CONFIG.split_once('\n').unwrap().1;
    format!("accounts: []\n{rest}")
}

async fn validate(client: &Client, text: &str) -> ConfigValidation {
    let text = Some(text.to_owned());
    let asked = ConfigValidateRequest { text };
    let answer = client.command_with(RpcMethod::ConfigValidate, &asked).await.unwrap();
    read(answer)
}

async fn check_tokens(client: &Client) -> DoctorReply {
    let asked = DoctorRequest {
        check_tokens: Some(true),
    };
    let answer = client.command_with(RpcMethod::Doctor, &asked);
    read(answer.await.unwrap())
}

#[tokio::test]
async fn the_machine_says_what_it_is() {
    let world = World::empty();
    let daemon = world.start().await;
    let info: HostInfoReply = ask(&daemon.client, RpcMethod::HostInfo).await;
    assert_eq!((info.cpus, info.memory_gb, info.setup_complete), (64, 128, false));
    assert_eq!(info.daemon_version, "1.2.3");
    let everywhere = [RuntimeId::Docker, RuntimeId::Host];
    let of_a_mac = [
        RuntimeId::AppleContainer,
        RuntimeId::Docker,
        RuntimeId::Host,
        RuntimeId::Tart,
    ];
    // The protocol has no name of its own for it.
    let of_windows = [
        RuntimeId::Docker,
        RuntimeId::Host,
        RuntimeId::Unknown("hyperV".to_owned()),
    ];
    let expected = match host::OS {
        HostOs::MacOs => &of_a_mac[..],
        HostOs::Linux => &everywhere,
        HostOs::Windows => &of_windows,
    };
    assert_eq!(info.runtimes, expected);
    assert!(!info.name.is_empty() && !info.chip.is_empty());
    let system = match host::OS {
        HostOs::MacOs => HostInfoReplySystem::Macos,
        HostOs::Linux => HostInfoReplySystem::Linux,
        HostOs::Windows => HostInfoReplySystem::Windows,
    };
    assert_eq!(info.system, system);

    world.configure(CONFIG);
    daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap();
    let info: HostInfoReply = ask(&daemon.client, RpcMethod::HostInfo).await;
    assert_eq!((info.setup_complete, info.setup_problem), (true, None));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_config_is_shown_as_it_is() {
    let world = World::new();
    let daemon = world.start().await;
    let get = async || ask::<ConfigReply>(&daemon.client, RpcMethod::ConfigGet).await;
    let first = get().await;
    assert_eq!(
        (first.text.as_str(), first.masked, first.problem),
        (CONFIG, false, None)
    );
    assert_eq!(first.path, world.file("config.yaml").display().to_string());
    assert_eq!(get().await.revision, first.revision);

    world.configure("accounts: [");
    let broken = get().await;
    assert_ne!(broken.revision, first.revision);
    assert_eq!(broken.text, "accounts: [");
    assert!(broken.problem.is_some());

    world.write("config.yaml", b"\xff");
    let not_text = get().await;
    assert_eq!(not_text.text, "");
    assert!(not_text.problem.unwrap().contains("config could not be read"));

    std::fs::remove_file(world.file("config.yaml")).unwrap();
    let missing = get().await;
    assert_eq!((missing.revision.as_str(), missing.text.as_str()), ("none", ""));
    assert!(missing.problem.unwrap().contains("config not found"));
    daemon.end().await.unwrap();
}

/// The app fills its fields from it and does not read YAML.
#[tokio::test]
async fn the_config_comes_as_values_too() {
    let world = World::new();
    let hook = "alerts: {webhooks: [{name: 1.10, url: 'https://hooks.example.com/T1/secret', min_severity: ~}]}\n";
    world.configure(&format!(
        "x-more: &more {{labels: [a, 7]}}\n<<: *more\n{CONFIG}{hook}auto_resume: off\npoll_interval: 0x2d\n"
    ));
    let daemon = world.start().await;
    let get = async || ask::<ConfigReply>(&daemon.client, RpcMethod::ConfigGet).await;
    let reply = get().await;
    let config = serde_json::to_value(reply.config.unwrap()).unwrap();
    assert_eq!(config["accounts"][0]["scope"], "acme/api");
    assert_eq!(
        config["alerts"]["webhooks"],
        json!([{"name": "1.10", "url": "https://hooks.example.com/[REDACTED]"}])
    );
    assert_eq!(
        (&config["auto_resume"], &config["poll_interval"]),
        (&json!("off"), &json!(45))
    );
    assert_eq!(config["labels"], json!(["a", 7]));
    // What the file leaves out has a default that is not in it.
    let keys: Vec<_> = config.as_object().unwrap().keys().map(String::as_str).collect();
    assert!(!keys.contains(&"max_runners") && !keys.contains(&"x-more"), "{keys:?}");

    world.configure(&format!("{CONFIG}max_runners: -1\n"));
    let wrong = get().await;
    // It is there to be mended.
    let bounds = wrong.config.map(|config| config.max_runners);
    assert!(wrong.problem.is_some() && bounds.is_some_and(|most| most.is_some()));
    world.configure(&format!("{CONFIG}max_runners: many\n"));
    let wrong = get().await;
    assert!(wrong.problem.is_some() && wrong.config.is_none());
    daemon.end().await.unwrap();
}

/// Whoever knows the address of a webhook can write to it.
#[tokio::test]
async fn secrets_do_not_leave_the_machine() {
    let world = World::new();
    let daemon = world.start().await;
    let get = async |text: &str| {
        world.configure(text);
        ask::<ConfigReply>(&daemon.client, RpcMethod::ConfigGet).await
    };
    let hook = |url: &str| {
        format!("{CONFIG}alerts: {{webhooks: [{{name: chat, url: {url}}}]}}\n# see https://example.com/docs/a\n")
    };
    let shown = get(&hook("https://hooks.example.com/T1/secret")).await;
    assert!(shown.masked);
    assert_eq!(shown.problem, None);
    assert_eq!(shown.text, hook("https://hooks.example.com/[REDACTED]"));

    // Written so that the text does not have the address, or used through an alias.
    let shown = get(&hook(r#""https://hooks.example.com/\u0054secret""#)).await;
    assert_eq!(shown.problem, None);
    assert_eq!(shown.text, hook(r#""https://hooks.example.com/[REDACTED]""#));
    let alias = format!("x-hook: &hook https://hooks.example.com/T1/secret\n{}", hook("*hook"));
    let shown = get(&alias).await;
    assert_eq!(shown.text, alias.replace("T1/secret", "[REDACTED]"));

    // While the config does not load nobody knows which address is that of a webhook, so all are cut, also in the reason.
    let shown = get(&format!("{}nonsense: [", hook("https://hooks.example.com/T1/secret"))).await;
    assert!(shown.masked && shown.problem.is_some());
    assert!(!shown.text.contains("secret"), "{}", shown.text);

    // A value is hidden to its end, whatever key it has and however it is written.
    let notes = "x-notes:\n  password: correct horse # mine\n  API_TOKEN: {from: 'it''s here'}\n  run: [--token, abcdef]\n  \
                 authorization: token qwerty\n  secret: |\n    line one\n    line two\n";
    let shown = get(&format!("{CONFIG}{notes}")).await;
    let expected = "x-notes:\n  password: [REDACTED] # mine\n  API_TOKEN: {from: '[REDACTED]'}\n  run: [--token, \
                    [REDACTED]]\n  authorization: token [REDACTED]\n  secret: |\n    [REDACTED]\n";
    assert_eq!(shown.text, format!("{CONFIG}{expected}"));
    assert!(shown.config.is_some());

    let token = format!("{CONFIG}# gh{}\n", "p_0123456789abcdefghijklmnopqrstuvwxyz");
    let shown = get(&token).await;
    assert!(shown.masked && !shown.text.contains("0123456789"), "{}", shown.text);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_config_can_be_checked_before_it_is_saved() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let own: ConfigValidation = ask(client, RpcMethod::ConfigValidate).await;
    assert!(own.valid);
    assert_eq!((own.error.as_deref(), own.runtime_routes), (None, 0));
    let account = &own.accounts[0];
    assert_eq!(
        [&account.name, &account.forge, &account.scope],
        ["gitea", "gitea", "acme/api"]
    );
    assert!(!own.labels.is_empty());
    assert_eq!(own.unsupported, None);

    let refused = async |text: &str| {
        let answer = validate(client, text).await;
        assert!(!answer.valid && answer.accounts.is_empty() && answer.notes.is_none());
        assert_eq!(answer.unsupported, None);
        answer.error.unwrap()
    };
    assert!(refused(&without_accounts()).await.contains("has no accounts yet"));
    assert!(!refused("nonsense: [").await.is_empty());

    // It loads, but this engine cannot run it.
    let text = format!("{CONFIG}warm_pool: 1\n");
    let wanting = validate(client, &text).await;
    assert!(wanting.valid);
    assert_eq!(wanting.unsupported.unwrap(), ["warm_pool"]);
    let notes = wanting.notes.unwrap();
    assert!(
        notes.iter().any(|note| note.contains("the Rust engine only")),
        "{notes:?}"
    );

    std::fs::remove_file(world.file("config.yaml")).unwrap();
    let missing: ConfigValidation = ask(client, RpcMethod::ConfigValidate).await;
    assert!(missing.error.unwrap().contains("config not found"));
    daemon.end().await.unwrap();
}

/// `kinhin config validate FILE`
#[test]
fn another_file_can_be_checked() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let file = world.file("other.yaml");
    std::fs::write(&file, CONFIG).unwrap();
    let good = workshop.validate_file(&file);
    assert!(good.valid);
    std::fs::write(&file, without_accounts()).unwrap();
    let refused = workshop.validate_file(&file).error.unwrap();
    assert!(refused.contains("other.yaml has no accounts yet"), "{refused}");
    std::fs::write(&file, [0xff]).unwrap();
    let refused = workshop.validate_file(&file).error.unwrap();
    assert!(refused.contains("other.yaml: "), "{refused}");
    std::fs::remove_file(&file).unwrap();
    let missing = workshop.validate_file(&file).error.unwrap();
    assert!(missing.starts_with("config not found at"), "{missing}");
}

/// `ConfigCommandsTests`: a folder may be missing, but must not be a file.
#[tokio::test]
async fn a_storage_folder_must_not_be_a_file() {
    let world = World::new();
    let daemon = world.start().await;
    // These paths have no drive on Windows and count from that of the current folder, as this one does.
    let folder = tempfile::tempdir_in(env!("CARGO_TARGET_TMPDIR")).unwrap();
    let with = |name: &str| {
        let path = folder.path().join(name).display().to_string().replace('\\', "/");
        let start = path.find('/').unwrap();
        format!("{CONFIG}toolchain_cache_path: '{}'\n", &path[start..])
    };
    std::fs::write(folder.path().join("a-file"), "").unwrap();
    std::fs::create_dir(folder.path().join("a-folder")).unwrap();
    for name in ["missing", "a-folder"] {
        let answer = validate(&daemon.client, &with(name)).await;
        assert_eq!((answer.valid, answer.error), (true, None), "{name}");
    }
    let answer = validate(&daemon.client, &with("a-file")).await;
    assert!(answer.error.unwrap().contains("exists but is not a directory"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_doctor_finds_nothing_in_the_way() {
    let world = World::new();
    let daemon = world.start().await;
    let found: DoctorReply = ask(&daemon.client, RpcMethod::Doctor).await;
    let bad: Vec<_> = found.checks.iter().filter(|check| !check.ok).collect();
    // The architecture of a Mac is the machine's, and the fake one is not Apple Silicon.
    assert!(bad.iter().all(|check| check.id == "arch"), "{bad:?}");
    assert_eq!(found.ready, bad.is_empty());
    assert_eq!((found.token_checks, found.setup_problem), (None, None));
    // The tokens of this test are in its environment, and no text names a file.
    let place = &found.auth.accounts[0].detail;
    assert!(place.starts_with("stored in the environment"), "{place}");
    assert_eq!(world.outside.refusals.lock().unwrap().len(), 0);

    let checks = check_tokens(&daemon.client).await.token_checks.unwrap();
    assert!(checks.len() == 1 && checks[0].ok, "{checks:?}");
    world.refuse("the token was refused");
    let found = check_tokens(&daemon.client).await;
    let checks = found.token_checks.unwrap();
    assert!(!found.ready && !checks[0].ok);
    assert!(checks[0].message.contains("the token was refused"), "{checks:?}");
    daemon.end().await.unwrap();
}

/// What only a look at the disk and at the runtimes says.
#[tokio::test]
async fn the_doctor_looks_at_the_folders_the_sizes_and_the_images() {
    let world = World::new();
    let runner = with_docker(&world);
    let look = async |more: &str| {
        world.configure(&format!("{CONFIG}{more}"));
        world.workshop().0.doctor(false).await.unwrap()
    };
    runner.on(
        "images",
        [Reply::says("old:latest\t650MB\n"), Reply::fails(1, "denied")],
    );
    let has = |found: &DoctorReply, name: &str| found.not_checked.iter().any(|other| other == name);
    let found = look("").await;
    assert!(found.image_total_gb.unwrap().contains_key("docker"));
    let denied = look("").await;
    assert!(has(&denied, "imageTotalGB") && denied.image_total_gb.is_none());

    let away = "toolchain_cache_path: /Volumes/kinhin-test-away/cache\n";
    let found = look(away).await;
    assert!(!found.ready);
    let storage = found.storage.unwrap();
    assert_eq!(
        (storage.ok, storage.paths[0].key.as_str()),
        (false, "toolchain_cache_path")
    );
    assert!(storage.paths[0].problem.as_ref().unwrap().contains("is not mounted"));

    let big = CONFIG.replace("max_slots: 20", "max_slots: 20, memory_gb: 9000");
    world.configure(&big);
    let found = world.workshop().0.doctor(false).await.unwrap();
    let row = found.checks.iter().find(|check| check.id == "room-docker").unwrap();
    assert!(!row.ok && !found.ready, "{row:?}");

    // One that does not work is not asked.
    world.outside.docker.lock().unwrap().health = Some(RuntimeHealth::Broken("it sleeps".to_owned()));
    let asked = runner.calls().len();
    assert!(has(&look("").await, "imagePrune"));
    assert_eq!(runner.calls().len(), asked);
}

/// How kinhin was installed comes with the answer of a daemon, and is never in the way of the fleet.
#[tokio::test]
async fn the_doctor_says_how_kinhin_was_installed() {
    let world = World::new();
    let daemon = world.start().await;
    let look = async || ask::<DoctorReply>(&daemon.client, RpcMethod::Doctor).await;
    let found = look().await;
    assert!(found.install.is_none() && found.not_checked.iter().any(|name| name == "install"));
    let is_ready = found.ready;

    let copy = DoctorReplyInstall {
        missing_daemon_binary: Some("/old/kinhin".to_owned()),
        path: "/usr/bin/kinhin".to_owned(),
        path_copies: None,
        source: "deb".to_owned(),
        version: "1.2.3".to_owned(),
        warnings: vec!["the daemon's binary is gone".to_owned()],
    };
    *world.outside.install.lock().unwrap() = Some(copy.clone());
    let found = look().await;
    assert_eq!((found.install, found.ready), (Some(copy), is_ready));
    assert!(!found.not_checked.iter().any(|name| name == "install"));
    daemon.end().await.unwrap();
}

/// On a Mac there can be all three.
#[tokio::test]
async fn the_doctor_looks_at_the_images_of_each_runtime() {
    let world = World::new();
    with_docker(&world);
    let look = async |health: RuntimeHealth| {
        *world.outside.container.lock().unwrap() = Some(ContainerFindings {
            health: health.clone(),
            ..working()
        });
        *world.outside.tart.lock().unwrap() = Some(TartFindings {
            program: None,
            health,
            blocked: None,
            has_softnet: false,
            image: None,
            base: None,
            named: BTreeMap::new(),
            overlaps: Vec::new(),
        });
        world.workshop().0.doctor(false).await.unwrap()
    };
    assert!(look(RuntimeHealth::Ready).await.docker.is_some());
    // Two of them cannot be asked, so the sum is not known.
    let found = look(RuntimeHealth::Broken("it sleeps".to_owned())).await;
    assert!(found.not_checked.iter().any(|name| name == "imageTotalGB"));
}

#[tokio::test]
async fn the_doctor_works_without_a_fleet() {
    let world = World::empty();
    let daemon = world.start().await;
    let config = async || {
        let found = check_tokens(&daemon.client).await;
        assert!(!found.ready);
        assert_eq!(found.docker, None);
        assert_eq!(found.token_checks, None);
        let checks = found.checks.into_iter();
        let details = checks.filter(|check| ["config", "daemon"].contains(&check.id.as_str()));
        details.map(|check| check.detail).collect::<Vec<_>>()
    };
    let missing = config().await;
    assert_eq!(missing[0], "not created yet");
    assert!(missing[1].contains("config not found"), "{missing:?}");
    world.configure(&without_accounts());
    assert!(config().await[0].starts_with("template created"));
    world.configure("accounts: [");
    assert!(config().await[0].contains("(invalid): "));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_token_that_cannot_be_checked_fails() {
    let mut world = World::new();
    let daemon = world.start().await;
    world.outside.has_no_connector.store(true, Ordering::SeqCst);
    let checks = check_tokens(&daemon.client).await.token_checks.unwrap();
    assert!(
        !checks[0].ok && checks[0].message.contains("no certificates"),
        "{checks:?}"
    );
    world.configure(&format!("{CONFIG}warm_pool: 1\n"));
    let checks = check_tokens(&daemon.client).await.token_checks.unwrap();
    assert!(
        !checks[0].ok && checks[0].message.contains("the Rust engine only"),
        "{checks:?}"
    );
    daemon.end().await.unwrap();

    // The Keychain of a Mac, which this build cannot open or does not have.
    world.platform = Platform::MacOs;
    world.environment.clear();
    world.configure(CONFIG);
    world.outside.has_no_connector.store(false, Ordering::SeqCst);
    let daemon = world.start().await;
    let found = check_tokens(&daemon.client).await;
    let account = &found.auth.accounts[0];
    assert!(
        !account.stored && account.detail.contains("cannot keep tokens"),
        "{account:?}"
    );
    let checks = found.token_checks.unwrap();
    assert!(checks[0].message.contains("cannot keep tokens"), "{checks:?}");
    daemon.end().await.unwrap();
}

/// `kinhin doctor` asks no daemon.
#[tokio::test]
async fn the_doctor_needs_no_daemon() {
    let world = World::new();
    let (workshop, _writer) = world.workshop();
    let found = workshop.doctor(false).await.unwrap();
    assert_eq!(found.setup_problem, None);
    let row = |found: &DoctorReply| found.checks.iter().find(|check| check.id == "daemon").unwrap().clone();
    assert!(row(&found).ok);
    // It only looks: a daemon would have made its folders.
    assert!(!world.paths().state().exists());

    world.configure(&format!("{CONFIG}warm_pool: 1\n"));
    let found = workshop.doctor(false).await.unwrap();
    assert_eq!(found.setup_problem, Some(SetupProblem::Unsupported));
    assert!(!row(&found).ok && row(&found).detail.contains("warm_pool"));
    world.outside.panics.store(true, Ordering::SeqCst);
    assert!(workshop.doctor(false).await.is_err());
}

/// A check that breaks down is an answer, not the end of the daemon.
#[tokio::test]
async fn a_probe_that_panics_is_an_error() {
    let world = World::new();
    let daemon = world.start().await;
    world.outside.panics.store(true, Ordering::SeqCst);
    for method in [
        RpcMethod::HostInfo,
        RpcMethod::Doctor,
        RpcMethod::ConfigValidate,
        RpcMethod::IsolationStatus,
    ] {
        assert!(daemon.client.command(method, None).await.is_err());
    }
    world.outside.panics.store(false, Ordering::SeqCst);
    world.refuse(PANIC);
    let asked = DoctorRequest {
        check_tokens: Some(true),
    };
    assert!(daemon.client.command_with(RpcMethod::Doctor, &asked).await.is_err());
    world.outside.connector_panics.store(true, Ordering::SeqCst);
    let checks = check_tokens(&daemon.client).await.token_checks.unwrap();
    assert!(!checks[0].ok, "{checks:?}");
    let _: HostInfoReply = ask(&daemon.client, RpcMethod::HostInfo).await;
    daemon.end().await.unwrap();
}

/// The fleet goes on with the config it had, so the file is what has to be mended.
#[tokio::test]
async fn a_config_that_was_refused_while_the_fleet_runs_is_in_the_way() {
    let world = World::new();
    let daemon = world.start().await;
    let row = async || {
        let report = check_tokens(&daemon.client).await;
        let row = report.checks.into_iter().find(|check| check.id == "daemon").unwrap();
        assert!(row.ok || !report.ready);
        assert_eq!(report.setup_problem, None, "there is a fleet");
        (row.ok, row.detail)
    };
    assert!(row().await.0);
    world.configure(&format!("{CONFIG}poll_interval: 30\n"));
    // First what the reload looks at, then the connection of the new engine.
    world.refuse("the token was refused");
    daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap_err();
    let (is_ok, detail) = row().await;
    assert!(!is_ok && detail.starts_with("config.yaml is not in use: "), "{detail}");
    assert!(detail.contains("the token was refused"), "{detail}");
    daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap();
    assert!(row().await.0);
    daemon.end().await.unwrap();
}
