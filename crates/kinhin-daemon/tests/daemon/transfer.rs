//! `kinhin config export` and `import`. `ConfigTransferTests`.

use std::io::ErrorKind;
use std::path::Path;
use std::{fs, io};

use kinhin_core::host;
use kinhin_core::paths::Platform;
use kinhin_daemon::{ImportPlan, MAX_IMPORT_BYTES, TransferError, Workshop};
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::os::Call;

use crate::world::{CONFIG, World};

const HOOK: &str = "https://hooks.example.com/T1/key";

/// With a webhook, whose address is a secret.
fn with_webhook() -> String {
    format!("{CONFIG}alerts: {{webhooks: [{{name: chat, url: '{HOOK}'}}]}}\n")
}

async fn plan(workshop: &Workshop, text: &str) -> Result<ImportPlan, TransferError> {
    workshop.plan_import(text.as_bytes().to_vec()).await
}

fn assert_config(error: &TransferError, part: &str) {
    assert_eq!(error.category(), ErrorCategory::Config);
    assert!(error.to_string().contains(part), "{error}");
}

fn config_of(world: &World) -> String {
    fs::read_to_string(world.file("config.yaml")).unwrap()
}

fn link(target: &Path, at: &Path) -> io::Result<()> {
    #[cfg(unix)]
    return std::os::unix::fs::symlink(target, at);
    #[cfg(windows)]
    std::os::windows::fs::symlink_file(target, at)
}

#[tokio::test]
async fn an_export_moves_to_another_machine() {
    let world = World::new();
    let export = world.workshop().0.export_config().await.unwrap();
    assert!(!export.is_masked);
    let (header, config) = export.text.split_at(export.text.len() - CONFIG.len());
    assert_eq!(config, CONFIG);
    let header: Vec<_> = header.lines().collect();
    let [from, tokens, next] = header[..] else {
        panic!("{header:?}");
    };
    assert!(from.starts_with("# kinhin export: from "), "{from}");
    let noun = host::OS.noun();
    assert_eq!(
        tokens,
        format!("# kinhin export: tokens are not included; they stay on that {noun}.")
    );
    assert_eq!(
        next,
        "# kinhin export: on the other machine run: kinhin config import <this file>"
    );
    // The token of the account is none of it.
    assert!(!export.text.contains("a-stored-token"), "{}", export.text);

    let mut other = World::empty();
    other.environment.retain(|(name, _)| *name != "KINHIN_TOKEN_GITEA");
    let (workshop, _) = other.workshop();
    let plan = plan(&workshop, &export.text).await.unwrap();
    assert!(!plan.replaces() && !plan.is_unchanged);
    assert_eq!(plan.warnings, Vec::<String>::new());
    let names: Vec<_> = plan.without_token.iter().map(|one| one.name.as_str()).collect();
    assert_eq!(names, ["gitea"]);
    assert!(
        plan.review
            .contains(&"accounts.gitea.instance = https://git.example.com".to_owned())
    );
    assert!(!other.file("config.yaml").exists());
    workshop.import_config(plan).await.unwrap();
    assert_eq!(config_of(&other), CONFIG);
    assert!(!other.file("config.yaml.bak").exists());
}

#[tokio::test]
async fn an_import_keeps_the_config_it_replaces() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let same = plan(&workshop, CONFIG).await.unwrap();
    assert!(same.is_unchanged && same.replaces());
    assert_eq!(same.without_token, []);

    let new = CONFIG.replace("https://git.example.com", "https://elsewhere.example.com") + "tart_path: /no/such/tart\n";
    let planned = plan(&workshop, &new).await.unwrap();
    assert!(planned.replaces() && !planned.is_unchanged);
    let noun = host::OS.noun();
    assert_eq!(
        planned.warnings,
        [
            format!("tart_path /no/such/tart does not exist on this {noun}; fix or remove it after the import"),
            format!(
                "account gitea changes server from https://git.example.com to https://elsewhere.example.com: its token \
                 on this {noun} would be sent to https://elsewhere.example.com"
            ),
        ]
    );
    assert_eq!(config_of(&world), CONFIG);
    workshop.import_config(planned.clone()).await.unwrap();
    assert_eq!(config_of(&world), new);
    assert_eq!(fs::read_to_string(planned.backup).unwrap(), CONFIG);

    // Tart is there, and what is replaced does not load.
    world.configure("max_runners: lots\n");
    let tart = world.file("config.yaml").display().to_string();
    let new = format!("{CONFIG}tart_path: '{tart}'\n");
    let planned = plan(&workshop, &new).await.unwrap();
    let [warning] = &planned.warnings[..] else {
        panic!("{:?}", planned.warnings);
    };
    assert!(warning.contains("already stores under that name"), "{warning}");
}

/// Swift exports the address of a webhook, with which anybody can post to it.
#[tokio::test]
async fn a_secret_is_cut_out_and_has_to_be_written_in_again() {
    let world = World::new();
    world.configure(&with_webhook());
    let (workshop, _) = world.workshop();
    let export = workshop.export_config().await.unwrap();
    assert!(export.is_masked);
    assert!(!export.text.contains("T1/key"), "{}", export.text);
    assert!(
        export
            .text
            .contains("[REDACTED] stands for a secret that was cut out: write the value in"),
        "{}",
        export.text
    );
    // Where it comes from, nothing changed.
    assert!(plan(&workshop, &export.text).await.unwrap().is_unchanged);

    let other = World::empty();
    let (workshop, _) = other.workshop();
    let refused = plan(&workshop, &export.text).await.unwrap_err();
    assert_config(
        &refused,
        "has [REDACTED] where a secret was cut out (line 10). Write the value in first",
    );
    let mended = export.text.replace("https://hooks.example.com/[REDACTED]", HOOK);
    let planned = plan(&workshop, &mended).await.unwrap();
    let shown = "alerts.webhooks.chat.url = https://hooks.example.com/[REDACTED]".to_owned();
    assert!(planned.review.contains(&shown), "{:?}", planned.review);
    workshop.import_config(planned).await.unwrap();
    assert_eq!(config_of(&other), with_webhook());
}

#[tokio::test]
async fn what_is_no_good_config_is_refused() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let limit = usize::try_from(MAX_IMPORT_BYTES).unwrap();
    let fits = format!("{CONFIG}{}", "#".repeat(limit - CONFIG.len()));
    plan(&workshop, &fits).await.unwrap();
    let error = plan(&workshop, &format!("{fits}#")).await.unwrap_err();
    assert_eq!(error.to_string(), "config: the config to import is larger than 1024 KB");
    let error = workshop.plan_import(vec![0xff]).await.unwrap_err();
    assert_eq!(error.to_string(), "config: the config to import is not valid UTF-8");
    let error = plan(&workshop, "max_runners: lots\n").await.unwrap_err();
    assert_config(&error, "max_runners must be");
    assert_eq!(config_of(&world), CONFIG);

    let world = World::empty();
    let (workshop, _) = world.workshop();
    assert_config(&workshop.export_config().await.unwrap_err(), "config not found");
    world.configure("max_runners: lots\n");
    assert_config(&workshop.export_config().await.unwrap_err(), "max_runners must be");
}

/// It could not be kept, or something else than the config file would change.
#[tokio::test]
async fn a_config_that_cannot_be_kept_is_not_replaced() {
    let world = World::empty();
    let (workshop, _) = world.workshop();
    world.write("other.yaml", CONFIG);
    link(&world.file("other.yaml"), &world.file("config.yaml")).unwrap();
    assert_config(&plan(&workshop, CONFIG).await.unwrap_err(), "config.yaml is a link");
    fs::remove_file(world.file("config.yaml")).unwrap();
    fs::create_dir(world.file("config.yaml")).unwrap();
    assert_config(
        &plan(&workshop, CONFIG).await.unwrap_err(),
        "config could not be read at",
    );
}

#[tokio::test]
async fn a_config_that_changed_meanwhile_stays() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let planned = plan(&workshop, &format!("{CONFIG}max_runners: 3\n")).await.unwrap();
    let newer = format!("{CONFIG}max_runners: 2\n");
    world.configure(&newer);
    let error = workshop.import_config(planned.clone()).await.unwrap_err();
    assert_config(&error, "nothing was imported. Try again");
    assert_eq!(config_of(&world), newer);

    fs::remove_file(world.file("config.yaml")).unwrap();
    fs::create_dir(world.file("config.yaml")).unwrap();
    workshop.import_config(planned).await.unwrap_err();
    assert!(!world.file("config.yaml.bak").exists());
}

#[tokio::test]
async fn a_disk_that_refuses_leaves_the_old_config() {
    // The first is that of the copy, the second that of the config.
    for nth in [1, 2] {
        let world = World::new();
        let (workshop, _) = world.workshop();
        let planned = plan(&workshop, &format!("{CONFIG}max_runners: 3\n")).await.unwrap();
        world.os.fail(Call::Rename, nth, ErrorKind::StorageFull);
        let error = workshop.import_config(planned).await.unwrap_err();
        assert_eq!(error.category(), ErrorCategory::Other);
        assert!(error.to_string().starts_with("nothing was imported: "), "{error}");
        assert_eq!(config_of(&world), CONFIG);
        assert_eq!(world.file("config.yaml.bak").exists(), nth == 2);
        workshop.export_config().await.unwrap();
    }
}

#[tokio::test]
async fn a_token_that_cannot_be_checked_is_a_warning() {
    let mut world = World::new();
    world.environment.clear();
    // The Keychain of a Mac, which this build cannot open or does not have.
    world.platform = Platform::MacOs;
    let (workshop, _) = world.workshop();
    let planned = plan(&workshop, CONFIG).await.unwrap();
    let [warning] = &planned.warnings[..] else {
        panic!("{:?}", planned.warnings);
    };
    assert!(
        warning.starts_with("could not check the Keychain for account gitea: "),
        "{warning}"
    );
    assert_eq!(planned.without_token.len(), 1);
}

#[tokio::test]
async fn work_that_breaks_down_is_an_error() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    world.os.before(Call::Open, 1, || panic!("a bug"));
    let error = workshop.export_config().await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
}

/// `ConfigMigratorTests`, for what the file adds to it
#[tokio::test]
async fn a_migration_keeps_the_config_it_replaces() {
    let old =
        format!("{CONFIG}toolchains:\n  cache: {{max_gb: 5}}\nalerts: {{webhooks: [{{name: chat, url: '{HOOK}'}}]}}\n");
    let world = World::new();
    world.configure(&old);
    let (workshop, _) = world.workshop();
    let plan = workshop.plan_migration().await.unwrap();
    assert_eq!(plan.changes.len(), 1, "{:?}", plan.changes);
    assert_eq!(plan.warnings, Vec::<String>::new());
    assert!(
        plan.text.contains("toolchain_cache:") && plan.text.contains(HOOK),
        "{}",
        plan.text
    );
    assert_eq!((config_of(&world), plan.backup.exists()), (old.clone(), false));
    let (text, path, backup) = (plan.text.clone(), plan.path.clone(), plan.backup.clone());
    assert_eq!(path, world.file("config.yaml"));
    workshop.write_migration(plan.clone()).await.unwrap();
    assert_eq!(config_of(&world), text);
    assert_eq!(fs::read_to_string(&backup).unwrap(), old);

    // Another time there is nothing to do, and what was planned before is not for this file.
    let again = workshop.plan_migration().await.unwrap();
    assert_eq!((again.changes.len(), &again.text), (0, &text));
    let late = workshop.write_migration(plan).await.unwrap_err();
    assert_config(&late, "nothing was migrated. Try again");
    assert_eq!(fs::read_to_string(&backup).unwrap(), old);
}

#[tokio::test]
async fn a_migration_says_what_is_still_wrong() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    // Neither knows its new place, nor would the rest load.
    world.configure(&format!(
        "{CONFIG}toolchains: {{cache: /big/cache}}\nnonsense: '{HOOK}'\n"
    ));
    let plan = workshop.plan_migration().await.unwrap();
    let [warning] = &plan.warnings[..] else {
        panic!("{:?}", plan.warnings);
    };
    assert!(
        warning.starts_with("the migrated config does not validate yet: "),
        "{warning}"
    );
    assert!(!warning.contains("T1"), "{warning}");

    world.configure("a: [");
    let error = workshop.plan_migration().await.unwrap_err();
    assert_config(&error, "config is not valid YAML");
    fs::remove_file(world.file("config.yaml")).unwrap();
    let error = workshop.plan_migration().await.unwrap_err();
    assert_config(&error, "config not found");
    fs::write(world.file("config.yaml"), [0xff]).unwrap();
    let error = workshop.plan_migration().await.unwrap_err();
    assert_config(&error, "config could not be read");
}
