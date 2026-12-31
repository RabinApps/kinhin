//! `config`.

use std::io::BufReader;
use std::{fs, io};

use serde_json::{Value, json};

use crate::start::status;
use crate::world::{Script, World};

/// `ConfigCommands.configInit`
#[tokio::test]
async fn a_starter_config_is_written_once() {
    let world = World::new();
    let file = world.support().join("config.yaml");
    let path = file.display();
    let first = world.run(&["config", "init"]).await;
    let text = format!("wrote {path}\nnext: set your repo in {path}, then `kinhin auth set`\n");
    assert_eq!((first.code, first.stdout, first.stderr.as_str()), (0, text.clone(), ""));
    let starter = fs::read_to_string(&file).unwrap();
    assert!(starter.contains("accounts:"));

    world.write("config.yaml", "mine: 1");
    let kept = world.run(&["config"]).await;
    let exists = format!("config already exists at {path} (use --force to overwrite)\n");
    assert_eq!((kept.code, kept.stdout), (0, exists));
    assert_eq!(fs::read_to_string(&file).unwrap(), "mine: 1");
    for arguments in [&["config", "init", "--force"][..], &["config", "--force"]] {
        world.write("config.yaml", "mine: 1");
        assert_eq!(world.run(arguments).await.stdout, text);
        assert_eq!(fs::read_to_string(&file).unwrap(), starter);
    }
}

#[tokio::test]
async fn a_folder_that_cannot_be_made_is_a_failure() {
    let mut world = World::new();
    // No system can say what is at such a path. That is no missing file, so only `--force` tries to write.
    world.set("KINHIN_SUPPORT_DIR", "a\0b");
    let failed = world.run(&["config", "init", "--force"]).await;
    assert_eq!((failed.code, failed.stdout.as_str()), (1, ""));
    assert!(failed.stderr.starts_with("kinhin: "), "{failed:?}");
}

const CONFIG: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]
docker: {image: runner}
runtimes: {default: docker, tart: {enabled: false}}
";

fn moving() -> World {
    let world = World::new();
    world.write("config.yaml", CONFIG);
    world
}

fn failure(why: &str) -> String {
    format!("kinhin: {why}\n")
}

/// `scripts/golden/expected/config-export-import.txt`
#[tokio::test]
async fn an_export_goes_to_a_file_or_to_standard_output() {
    let world = moving();
    for arguments in [&["config", "export"][..], &["config", "export", "-"]] {
        let shown = world.run(arguments).await;
        assert_eq!((shown.code, shown.stderr.as_str()), (0, ""));
        assert!(shown.stdout.starts_with("# kinhin export: from "), "{shown:?}");
        assert!(shown.stdout.ends_with(CONFIG), "{shown:?}");
    }
    let file = world.folder.path().join("out.yaml");
    let path = file.display();
    let wrote = format!(
        "wrote {path} — tokens are not included\nnext: on the other machine run `kinhin config import out.yaml`\n"
    );
    let first = world.run(&["config", "export", "./out.yaml"]).await;
    assert_eq!((first.code, first.stdout.as_str()), (0, wrote.as_str()));
    assert!(fs::read_to_string(&file).unwrap().ends_with(CONFIG));

    fs::write(&file, "mine").unwrap();
    let kept = world.run(&["config", "export", "out.yaml"]).await;
    let exists = failure(&format!("{path} already exists (use --force to overwrite)"));
    assert_eq!((kept.code, kept.stderr), (2, exists));
    assert_eq!(fs::read_to_string(&file).unwrap(), "mine");
    let forced = world.run(&["config", "export", "out.yaml", "--force"]).await;
    assert_eq!((forced.code, forced.stdout), (0, wrote));
    assert!(fs::read_to_string(&file).unwrap().ends_with(CONFIG));
}

#[tokio::test]
async fn an_export_that_cannot_be_made_writes_nothing() {
    let world = World::new();
    let none = world.run(&["config", "export", "out.yaml"]).await;
    assert_eq!(none.code, 3, "{none:?}");
    assert!(!world.folder.path().join("out.yaml").exists());

    let world = moving();
    let nowhere = world.run(&["config", "export", "no/such/out.yaml"]).await;
    assert_eq!(nowhere.code, 1, "{nowhere:?}");
    assert!(nowhere.stderr.contains("was not written"), "{nowhere:?}");
    let itself = world.run(&["config", "export", "support/config.yaml", "--force"]).await;
    assert_eq!(itself.code, 2);
    assert!(itself.stderr.contains("is the config file itself"), "{itself:?}");
    assert_eq!(fs::read_to_string(world.support().join("config.yaml")).unwrap(), CONFIG);
}

/// Swift writes the address as it is.
#[tokio::test]
async fn an_export_says_that_a_secret_was_cut_out() {
    let world = World::new();
    let hook = "https://hooks.example.com/T1/key";
    let text = format!("{CONFIG}alerts: {{webhooks: [{{name: chat, url: '{hook}'}}]}}\n");
    world.write("config.yaml", &text);
    let shown = world.run(&["config", "export"]).await;
    assert_eq!(shown.code, 0);
    assert!(!shown.stdout.contains("T1/key"), "{shown:?}");
    assert!(
        shown.stderr.starts_with("warning: [REDACTED] stands for a secret"),
        "{shown:?}"
    );
}

/// `scripts/golden/expected/config-export-import.txt`
#[tokio::test]
async fn an_import_replaces_a_config_only_when_told_to() {
    let mut world = moving();
    let file = world.support().join("config.yaml");
    let (path, noun) = (file.display().to_string(), kinhin_core::host::OS.noun());
    let review = format!(
        "review: this config sets keys that run code, name a server or choose what runs on this {noun} and how:\n  \
         accounts.gitea.instance = https://git.example.com\n"
    );
    let tokens = format!("tokens to store on this {noun}:\n  kinhin auth set --account gitea   (gitea)\n");
    let next = format!("next: `kinhin doctor` shows what is still missing on this {noun}\n");
    assert_eq!(world.run(&["config", "export", "out.yaml"]).await.code, 0);
    let same = world.run(&["config", "import", "out.yaml"]).await;
    let expected = format!("{path} already matches; nothing to import\n{review}{tokens}{next}");
    assert_eq!((same.code, same.stdout, same.stderr.as_str()), (0, expected, ""));

    let new = format!("{CONFIG}max_runners: 3\n");
    world.answers.clone_from(&new);
    let asked = world.run(&["config", "import", "-"]).await;
    let expected = format!(
        "valid config; it would replace {path}\nrun again with --yes to replace it (the current one is kept as \
         config.yaml.bak)\n{review}{tokens}"
    );
    assert_eq!((asked.code, asked.stdout), (0, expected));
    assert_eq!(fs::read_to_string(&file).unwrap(), CONFIG);

    world.daemon = Some(Script::new(&[]));
    let done = world.run(&["config", "import", "-", "--yes"]).await;
    let running = "the running fleet uses the new config after you restart the app or the daemon\n";
    let expected = format!("imported into {path}\nprevious config kept at {path}.bak\n{review}{tokens}{next}{running}");
    assert_eq!((done.code, done.stdout), (0, expected));
    assert_eq!(fs::read_to_string(&file).unwrap(), new);
    assert_eq!(
        fs::read_to_string(world.support().join("config.yaml.bak")).unwrap(),
        CONFIG
    );
}

/// The machine of the other config is not this one, so this one has to sign in itself.
#[tokio::test]
async fn an_imported_relay_account_has_to_sign_in() {
    let mut world = World::new();
    world.answers = CONFIG.replace(
        "accounts: [",
        "accounts: [{name: relay, forge: kinhin-relay, scope: m-1}, ",
    );
    let done = world.run(&["config", "import", "-"]).await;
    let hint = "\n  kinhin auth relay --account relay   (kinhin-relay)\n";
    assert!(done.stdout.contains(hint), "{done:?}");
}

#[tokio::test]
async fn an_import_needs_no_yes_where_there_is_no_config() {
    let mut world = World::new();
    world.set("KINHIN_TOKEN_GITEA", "a-token");
    world.answers = format!("{CONFIG}tart_path: /no/such/tart\n");
    let done = world.run(&["config", "import", "-"]).await;
    assert_eq!(done.code, 0, "{done:?}");
    assert!(done.stdout.starts_with("imported into "), "{done:?}");
    assert!(
        done.stdout
            .contains("\nwarning: tart_path /no/such/tart does not exist"),
        "{done:?}"
    );
    assert!(!done.stdout.contains("tokens to store") && !done.stdout.contains("previous config"));
    world.answers = "docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}\n".to_owned();
    let bare = world.run(&["config", "import", "-", "--yes"]).await;
    assert!(!bare.stdout.contains("review:"), "{bare:?}");
}

#[tokio::test]
async fn an_import_of_what_is_no_config_changes_nothing() {
    let mut world = moving();
    let outside = world.folder.path().to_owned();
    let usage = failure("usage: kinhin config import FILE [--yes] (FILE - reads stdin)");
    let missing = failure(&format!("cannot read {}", outside.join("nosuch.yaml").display()));
    let large = "#".repeat(1024 * 1024 + 1);
    let too_large = failure("config: the config to import is larger than 1024 KB");
    fs::write(outside.join("large.yaml"), &large).unwrap();
    fs::create_dir(outside.join("folder.yaml")).unwrap();
    for (arguments, code, stderr) in [
        (&["config", "import"][..], 2, &usage),
        (&["config", "import", "nosuch.yaml", "--yes"], 2, &missing),
        (&["config", "import", "large.yaml", "--yes"], 3, &too_large),
    ] {
        let refused = world.run(arguments).await;
        assert_eq!(
            (refused.code, refused.stdout.as_str(), &refused.stderr),
            (code, "", stderr)
        );
    }
    let folder = world.run(&["config", "import", "folder.yaml", "--yes"]).await;
    assert_eq!(folder.code, 2, "{folder:?}");
    let link = outside.join("link.yaml");
    #[cfg(unix)]
    std::os::unix::fs::symlink(world.support().join("config.yaml"), link).unwrap();
    #[cfg(windows)]
    std::os::windows::fs::symlink_file(world.support().join("config.yaml"), link).unwrap();
    let link = world.run(&["config", "import", "link.yaml", "--yes"]).await;
    assert_eq!(link.code, 2);
    assert!(
        link.stderr.contains("it is a link. Name the file it leads to"),
        "{link:?}"
    );

    world.answers = large;
    let piped = world.run(&["config", "import", "-", "--yes"]).await;
    assert_eq!((piped.code, piped.stderr), (3, too_large));
    world.answers = "max_runners: lots\n".to_owned();
    let wrong = world.run(&["config", "import", "-", "--yes"]).await;
    assert_eq!(
        (wrong.code, wrong.stderr),
        (3, failure("config: max_runners must be Int"))
    );
    *world.stdin.lock().unwrap() = Some(Box::new(BufReader::new(Broken)));
    let broken = world.run(&["config", "import", "-", "--yes"]).await;
    assert_eq!(broken.code, 2, "{broken:?}");
    assert_eq!(fs::read_to_string(world.support().join("config.yaml")).unwrap(), CONFIG);
    assert!(!world.support().join("config.yaml.bak").exists());
}

/// Without the copy of the old config nothing is replaced.
#[tokio::test]
async fn an_import_that_cannot_keep_the_old_config_stops() {
    let mut world = moving();
    std::fs::create_dir_all(world.support().join("config.yaml.bak/x")).unwrap();
    world.answers = format!("{CONFIG}max_runners: 3\n");
    let stopped = world.run(&["config", "import", "-", "--yes"]).await;
    assert_eq!((stopped.code, stopped.stdout.as_str()), (1, ""));
    assert!(
        stopped.stderr.starts_with("kinhin: nothing was imported: "),
        "{stopped:?}"
    );
    assert_eq!(fs::read_to_string(world.support().join("config.yaml")).unwrap(), CONFIG);
}

/// Standard input that cannot be read.
struct Broken;

impl io::Read for Broken {
    fn read(&mut self, _: &mut [u8]) -> io::Result<usize> {
        Err(io::Error::other("broken"))
    }
}

/// A fleet with an instance in each of these phases.
fn fleet(running: bool, phases: &[&str]) -> Value {
    let mut fleet = status(running, false);
    let records = phases.iter().enumerate();
    let records = records.map(|(number, phase)| {
        json!({"id": format!("kinhin-{number}"), "phase": phase, "createdAt": 0.0, "updatedAt": 0.0, "platform": "gitea"})
    });
    fleet["records"] = records.collect();
    fleet
}

const RUNNING: &str =
    "The fleet is running: 2 instances, 1 with a job. They go on.\nUse the config file as it is now? [y/N]: ";
const RELOADED: &str = "config reloaded; the fleet is still running: 2 instances, 1 with a job\n";

#[tokio::test]
async fn a_reload_asks_while_the_fleet_runs() {
    let running = || {
        (
            "status",
            Ok(Some(fleet(true, &["busy", "ready", "deleting", "failed"]))),
        )
    };
    let cancelled = "cancelled — the config in use did not change\n";
    for (answer, end, is_done) in [
        ("y\n", RELOADED, true),
        ("YES\n", RELOADED, true),
        ("n\n", cancelled, false),
        ("\n", cancelled, false),
        ("", cancelled, false),
    ] {
        let daemon = Script::new(&[running()]);
        let mut world = World::with_daemon(&daemon);
        (world.is_interactive, world.answers) = (true, answer.to_owned());
        let outcome = world.run(&["config", "reload"]).await;
        assert_eq!(
            (outcome.code, outcome.stdout),
            (0, format!("{RUNNING}{end}")),
            "{answer:?}"
        );
        assert_eq!(
            daemon.calls().contains(&"reload_config".to_owned()),
            is_done,
            "{answer:?}"
        );
    }

    // Nobody is there to answer.
    let daemon = Script::new(&[running()]);
    let world = World::with_daemon(&daemon);
    let outcome = world.run(&["config", "reload"]).await;
    let why = "kinhin: the fleet is running (2 instances, 1 with a job); add --yes to reload without a question\n";
    assert_eq!((outcome.code, outcome.stderr.as_str()), (2, why));
    assert_eq!(daemon.calls(), ["status"]);
    let outcome = world.run(&["config", "reload", "--yes"]).await;
    assert_eq!((outcome.code, outcome.stdout.as_str()), (0, RELOADED));
}

#[tokio::test]
async fn a_reload_needs_no_question_when_nothing_runs() {
    let outcome = World::new().run(&["config", "reload"]).await;
    let nobody = "no daemon running; the next one starts with the config as it is then\n";
    assert_eq!((outcome.code, outcome.stdout.as_str()), (1, nobody));

    let world = World::with_daemon(&Script::new(&[("status", Ok(Some(fleet(false, &[]))))]));
    let outcome = world.run(&["config", "reload"]).await;
    let stopped = "config reloaded; the fleet is not running\n";
    assert_eq!((outcome.code, outcome.stdout.as_str()), (0, stopped));
}

#[tokio::test]
async fn a_refused_reload_says_why() {
    let stopped = || Ok(Some(fleet(false, &[])));
    for replies in [
        vec![("status", Err("broken"))],
        vec![("status", stopped()), ("reload_config", Err("broken"))],
        vec![("status", stopped()), ("status", Err("broken"))],
    ] {
        let world = World::with_daemon(&Script::new(&replies));
        let outcome = world.run(&["config", "reload"]).await;
        assert_eq!((outcome.code, outcome.stderr.as_str()), (4, "kinhin: broken\n"));
    }
}

const CONFIG_WITHOUT_ACCOUNTS: &str = "docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}\n";

const TWO: &str = "accounts:
  - {name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}
  - {name: github, forge: github, scope: acme}
labels: [a, b]
docker: {image: runner}
runtimes: {default: docker, tart: {enabled: false}, routes: [{pattern: acme/api, runtime: docker}]}
";

/// `ConfigValidateTests`
#[tokio::test]
async fn a_config_is_checked_and_nothing_written() {
    let world = World::new();
    world.write("config.yaml", TWO);
    let path = world.support().join("config.yaml").display().to_string();
    let shown = world.run(&["config", "validate"]).await;
    let start = format!("config OK: {path}: 2 account(s) — gitea (gitea, acme/api), github (github, acme); labels ");
    assert_eq!((shown.code, shown.stderr.as_str()), (0, ""));
    assert!(shown.stdout.starts_with(&start), "{shown:?}");
    assert!(shown.stdout.ends_with("; 1 runtime route(s)\n"), "{shown:?}");
    let found = world.run(&["config", "validate", "--json"]).await;
    let document = found.json();
    assert_eq!((found.code, &document["valid"]), (0, &json!(true)));
    assert_eq!(
        (&document["path"], &document["runtimeRoutes"]),
        (&json!(path), &json!(1))
    );
    assert_eq!(
        document["accounts"][1],
        json!({"name": "github", "forge": "github", "scope": "acme"})
    );
    assert_eq!(document.get("error"), None);
    assert_eq!(fs::read_to_string(&path).unwrap(), TWO);

    let noted = format!("{CONFIG}runners_per_vm: 2\n");
    fs::write(world.folder.path().join("-1"), noted).unwrap();
    for arguments in [&["config", "validate", "-1"][..], &["config", "validate", "--", "-1"]] {
        let shown = world.run(arguments).await;
        assert_eq!(shown.code, 0, "{shown:?}");
        let file = world.folder.path().join("-1");
        assert!(
            shown.stdout.starts_with(&format!("config OK: {}: 1", file.display())),
            "{shown:?}"
        );
        assert!(
            shown.stderr.contains("note: runners_per_vm is 2 but strict keeps one"),
            "{shown:?}"
        );
    }
    assert_eq!(world.run(&["config", "validate", "a", "b"]).await.code, 2);
}

/// `scripts/golden/expected/config.txt`, `config-invalid.txt`
#[tokio::test]
async fn a_config_that_is_wrong_says_why() {
    let world = World::new();
    let at = |name: &str| world.folder.path().join(name).display().to_string();
    let missing = |path: &str| format!("config not found at {path} — run `kinhin config init` to create one");
    fs::write(at("bad.yaml"), "max_runners: lots\n").unwrap();
    fs::write(at("empty.yaml"), CONFIG_WITHOUT_ACCOUNTS).unwrap();
    fs::write(at("odd.yaml"), b"\xff").unwrap();
    let own = world.support().join("config.yaml").display().to_string();
    for (file, path, why) in [
        (None, own.clone(), missing(&own)),
        (Some("nosuch.yaml"), at("nosuch.yaml"), missing(&at("nosuch.yaml"))),
        (
            Some("./bad.yaml"),
            at("bad.yaml"),
            "config: max_runners must be Int".to_owned(),
        ),
        (
            Some("empty.yaml"),
            at("empty.yaml"),
            format!(
                "config: {} has no accounts yet; add one (accounts: [{{name: github, forge: github, scope: owner/name}}]) \
                 or run `kinhin auth add`",
                at("empty.yaml")
            ),
        ),
    ] {
        let arguments: Vec<_> = ["config", "validate"].into_iter().chain(file).collect();
        let refused = world.run(&arguments).await;
        assert_eq!((refused.code, refused.stdout.as_str()), (3, ""));
        assert_eq!(refused.stderr, failure(&why));
        let refused = world.run(&[&arguments[..], &["--json"]].concat()).await;
        assert_eq!(refused.code, 3);
        let expected = json!({
            "accounts": [], "error": why, "labels": [], "path": path, "runtimeRoutes": 0, "valid": false,
        });
        assert_eq!(refused.json(), expected);
    }
    let odd = world.run(&["config", "validate", "odd.yaml"]).await;
    assert!(odd.stderr.contains("config could not be read at"), "{odd:?}");
}

const OLD: &str = "repo: owner/name\ntoolchains:\n  cache:\n    max_gb: 20 # small\ndocker: {image: runner}\nruntimes: {default: docker, tart: {enabled: \
                   false}}\n";
const NEW: &str = "# Migrated from the old repo:/gitea:/forgejo: keys.\naccounts:\n  - name: \"github\"\n    forge: \
                   github\n    scope: \"owner/name\"\n# small\ntoolchain_cache:\n  max_gb: 20\ndocker: {image: runner}\nruntimes: \
                   {default: docker, tart: {enabled: false}}\n";
const MIGRATED: &str = "migrated: repo: owner/name -> accounts: {name: github, forge: github, scope: \
                        owner/name}\nmigrated: toolchains.cache -> toolchain_cache:\n";

/// `scripts/golden/expected/config-migrate.txt`
#[tokio::test]
async fn a_migration_writes_only_when_told_to() {
    let world = World::new();
    world.write("config.yaml", OLD);
    let file = world.support().join("config.yaml");
    let backup = world.support().join("config.yaml.bak");
    let shown = world.run(&["config", "migrate"]).await;
    assert_eq!(
        (shown.code, shown.stdout.as_str(), shown.stderr.as_str()),
        (0, NEW, MIGRATED)
    );
    assert_eq!(fs::read_to_string(&file).unwrap(), OLD);
    assert!(!backup.exists());

    world.write("config.yaml.bak", "older");
    let wrote = world.run(&["config", "migrate", "--write"]).await;
    let text = format!("wrote {} (original kept at {})\n", file.display(), backup.display());
    assert_eq!((wrote.code, wrote.stdout, wrote.stderr.as_str()), (0, text, MIGRATED));
    assert_eq!(fs::read_to_string(&file).unwrap(), NEW);
    assert_eq!(fs::read_to_string(&backup).unwrap(), OLD);
    #[cfg(unix)]
    for file in [&file, &backup] {
        use std::os::unix::fs::PermissionsExt;
        assert_eq!(fs::metadata(file).unwrap().permissions().mode() & 0o777, 0o600);
    }
    assert_eq!(world.run(&["config", "validate"]).await.code, 0);

    // The second time leaves the copy of the first alone.
    let again = world.run(&["config", "migrate", "--write"]).await;
    let nothing = "config already uses the current schema; nothing to migrate\n";
    assert_eq!(
        (again.code, again.stdout.as_str(), again.stderr.as_str()),
        (0, "", nothing)
    );
    assert_eq!(fs::read_to_string(&backup).unwrap(), OLD);
}

#[tokio::test]
async fn a_migration_that_cannot_be_made_changes_nothing() {
    let world = World::new();
    assert_eq!(world.run(&["config", "migrate"]).await.code, 3);
    let file = world.support().join("config.yaml");
    for (text, code, stderr) in [
        ("a: [", 3, "kinhin: config is not valid YAML — "),
        (
            "repo: [a]\n",
            0,
            "warning: repo: is not a string; left in place for you to convert\nnothing was migrated\n",
        ),
    ] {
        world.write("config.yaml", text);
        let left = world.run(&["config", "migrate", "--write"]).await;
        assert_eq!((left.code, left.stdout.as_str()), (code, ""));
        assert!(left.stderr.starts_with(stderr), "{left:?}");
        assert_eq!(fs::read_to_string(&file).unwrap(), text);
    }
    // One that still does not load says why.
    world.write("config.yaml", &format!("{OLD}max_runners: lots\n"));
    let shown = world.run(&["config", "migrate"]).await;
    let why = "warning: the migrated config does not validate yet: config: max_runners must be Int\n";
    assert_eq!((shown.code, shown.stderr), (0, format!("{MIGRATED}{why}")));

    world.write("config.yaml", OLD);
    fs::create_dir_all(world.support().join("config.yaml.bak/x")).unwrap();
    let stopped = world.run(&["config", "migrate", "--write"]).await;
    assert_eq!((stopped.code, stopped.stdout.as_str()), (1, ""));
    assert!(stopped.stderr.contains("kinhin: nothing was migrated: "), "{stopped:?}");
    assert_eq!(fs::read_to_string(&file).unwrap(), OLD);
}

/// Without the patterns nobody could mask a secret in what is shown.
#[tokio::test]
async fn nothing_is_shown_that_cannot_be_masked() {
    let mut world = World::new();
    world.redactor = || Err(regex::Error::Syntax("no".to_owned()));
    for command in ["validate", "migrate"] {
        let outcome = world.run(&["config", command]).await;
        assert_ne!(outcome.code, 0);
        assert_eq!(outcome.stdout, "");
    }
}
