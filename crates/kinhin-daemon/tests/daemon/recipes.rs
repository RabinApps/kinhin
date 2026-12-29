//! Setting up a recipe: the plan writes nothing, the result makes what the recipe says, and nothing else in the config
//! changes. `RecipeInstallerTests` and `ProTokenTests`

use std::io::ErrorKind;
use std::path::PathBuf;

use kinhin_config::Config;
use kinhin_daemon::{EntryChange, RecipePlace, RecipePlan, RecipeTrouble, ScriptChange, Workshop};
use kinhin_domain::{CategorizedError, ErrorCategory, HostArch, HostFacts, HostOs, LinuxPlatform, ToolchainsConfig};
use kinhin_features::recipes::{
    ProServer, Recipe, RecipeBase, RecipeClient, RecipeError, RecipeGuest, RecipeRuntime, RecipeSource,
};
use kinhin_testkit::os::Call;

use crate::world::{World, mac};

const DIGEST: &str = "sha256:a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1";
const BASE: &str = "# my fleet
accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]
isolation: shared
image: main  # the big one
labels: [self-hosted, macos]
";

/// A Mac with this config.
fn on_mac(config: &str) -> World {
    on(mac(), config)
}

fn on_linux(config: &str) -> World {
    let host = HostFacts {
        os: HostOs::Linux,
        ..mac()
    };
    on(host, config)
}

fn on(host: HostFacts, config: &str) -> World {
    let world = World::empty();
    *world.machine.lock().unwrap() = host;
    world.configure(config);
    world
}

fn text(world: &World) -> String {
    std::fs::read_to_string(world.file("config.yaml")).unwrap()
}

fn config(world: &World) -> Config {
    workshop(world).config().unwrap()
}

fn workshop(world: &World) -> Workshop {
    world.workshop().0
}

fn script_file(world: &World, name: &str) -> PathBuf {
    world.paths().state().join("recipes").join(name)
}

fn has_scripts(world: &World) -> bool {
    world.paths().state().join("recipes").exists()
}

fn recipe(runtime: RecipeRuntime, script: Option<&str>) -> Recipe {
    let is_tart = runtime == RecipeRuntime::Tart;
    let reference = if is_tart {
        "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
    } else {
        "ubuntu:24.04"
    };
    Recipe {
        runtime,
        guest: if is_tart {
            RecipeGuest::MacOs
        } else {
            RecipeGuest::Linux
        },
        base: RecipeBase {
            digest: Some(DIGEST.to_owned()),
            reference: reference.to_owned(),
        },
        platform: None,
        labels: vec!["big".to_owned()],
        toolchains: None,
        docker_inside: None,
        provision_script: script.map(str::to_owned),
    }
}

fn docker(script: Option<&str>) -> Recipe {
    Recipe {
        labels: Vec::new(),
        ..recipe(RecipeRuntime::Docker, script)
    }
}

async fn plan(world: &World, recipe: &Recipe, name: &str) -> Result<RecipePlan, RecipeTrouble> {
    workshop(world).plan_recipe(recipe.clone(), name.to_owned()).await
}

async fn problem(world: &World, recipe: &Recipe, name: &str) -> String {
    plan(world, recipe, name).await.unwrap_err().to_string()
}

async fn apply(world: &World, plan: RecipePlan) {
    workshop(world).apply_recipe(plan).await.unwrap();
}

/// The recipe that the config would save for `source`.
async fn saved(world: &World, source: RecipeSource) -> Recipe {
    workshop(world).draft_recipe(source, None).await.unwrap().recipe
}

fn change(plan: &RecipePlan) -> Option<ScriptChange> {
    plan.script.as_ref().map(|(_, change)| *change)
}

#[tokio::test]
async fn a_tart_recipe_becomes_an_entry_that_saves_the_same_recipe() {
    let world = on_mac(BASE);
    let script = "#!/bin/bash\n# café ☕\nxcodebuild -version\n";
    let toolchains = ToolchainsConfig {
        specs: Some(vec!["node@22".to_owned()]),
        brew: Some(vec!["swiftlint".to_owned()]),
        ..ToolchainsConfig::default()
    };
    let recipe = Recipe {
        toolchains: Some(toolchains),
        ..recipe(RecipeRuntime::Tart, Some(script))
    };
    let first = plan(&world, &recipe, "Xcode").await.unwrap();
    assert_eq!(
        (&first.config, change(&first)),
        (&EntryChange::Add, Some(ScriptChange::Add))
    );
    assert_eq!(first.command(), "kinhin image prepare --image Xcode");
    assert_eq!(first.entry, "images: entry 'Xcode'");
    assert!(first.writes_something() && !first.replaces_something());
    // A plan writes nothing.
    assert_eq!(text(&world), BASE);
    assert!(!has_scripts(&world));

    apply(&world, first).await;
    assert_eq!(saved(&world, RecipeSource::Tart("Xcode".to_owned())).await, recipe);
    assert!(text(&world).starts_with(BASE.trim_end()));
    let file = script_file(&world, "tart/Xcode.sh");
    assert_eq!(std::fs::read_to_string(&file).unwrap(), script);
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        assert_eq!(std::fs::metadata(&file).unwrap().permissions().mode() & 0o777, 0o600);
    }

    let again = plan(&world, &recipe, "Xcode").await.unwrap();
    assert_eq!(
        (&again.config, change(&again)),
        (&EntryChange::Keep, Some(ScriptChange::Keep))
    );
    assert!(!again.writes_something());
    let before = text(&world);
    apply(&world, again).await;
    assert_eq!(text(&world), before);
}

#[tokio::test]
async fn replacing_an_entry_keeps_what_the_recipe_does_not_cover() {
    let rest = "images:\n  # by hand\n  - name: big\n    base_image: ghcr.io/cirruslabs/macos-sequoia-xcode:latest\n    labels: \
                [old]\n    min_idle: 1\n  - name: other\n    labels: [other]\n    provision_script: /other.sh\nmax_runners: \
                2\n";
    let world = on_mac(&format!("{BASE}{rest}"));
    let plan = plan(&world, &recipe(RecipeRuntime::Tart, Some("echo hi\n")), "big")
        .await
        .unwrap();
    assert_eq!(plan.config, EntryChange::Replace);
    assert!(plan.replaces_something());
    apply(&world, plan).await;
    assert!(text(&world).contains("# by hand"));
    let config = config(&world);
    let [big, other] = config.images.as_slice() else {
        panic!("{:?}", config.images)
    };
    assert_eq!((big.name.as_str(), big.min_idle), ("big", 1));
    assert_eq!(big.labels.as_ref().unwrap(), &["big"]);
    assert_eq!(other.provision_script.as_deref(), Some("/other.sh"));
    assert_eq!(config.fleet.max_runners, 2);
}

#[tokio::test]
async fn some_names_cannot_be_used() {
    let world = on_mac(&format!("{BASE}images:\n  - {{name: Xcode, labels: [x]}}\n"));
    let tart = recipe(RecipeRuntime::Tart, None);
    for (name, why) in [
        ("MAIN", "is the name of your main Tart image"),
        ("xcode", "the config has an image called 'Xcode'"),
        ("kinhin-1", "are kept for runner VMs"),
        ("a b", "name"),
    ] {
        let problem = problem(&world, &tart, name).await;
        assert!(problem.contains(why), "{problem}");
    }
    let problem = problem(&world, &docker(None), "Not_A_Label").await;
    assert!(problem.contains("can't name a container image here"), "{problem}");
}

#[tokio::test]
async fn a_config_that_would_not_be_valid_is_refused() {
    let world = on_mac(BASE);
    let recipe = Recipe {
        labels: vec!["macos".to_owned()],
        ..recipe(RecipeRuntime::Tart, Some("echo hi\n"))
    };
    let error = plan(&world, &recipe, "x").await.unwrap_err();
    assert!(error.to_string().contains("would not be valid"), "{error}");
    assert_eq!(error.category(), ErrorCategory::Other);
    assert!(!has_scripts(&world));

    let broken = on_mac("docker: [");
    let error = plan(&broken, &docker(None), "x").await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Config);
    let missing = World::empty();
    let error = workshop(&missing)
        .draft_recipe(RecipeSource::Docker, None)
        .await
        .unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Config);
    let error = plan(&missing, &docker(None), "x").await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Config);
}

#[tokio::test]
async fn a_shared_script_is_mentioned_when_the_recipe_has_none() {
    let scripts = "tart:\n  macos: {provision_script: /mac.sh}\n  linux: {provision_script: /linux.sh}\n";
    let world = on_mac(&format!("{BASE}{scripts}"));
    let linux = Recipe {
        guest: RecipeGuest::Linux,
        ..recipe(RecipeRuntime::Tart, None)
    };
    for (recipe, key) in [
        (recipe(RecipeRuntime::Tart, Some(" \n")), "tart.macos.provision_script"),
        (linux, "tart.linux.provision_script"),
    ] {
        let plan = plan(&world, &recipe, "x").await.unwrap();
        assert_eq!(plan.script, None);
        assert!(plan.notes.iter().any(|note| note.contains(key)), "{:?}", plan.notes);
    }
}

#[tokio::test]
async fn a_recipe_for_a_mac_is_refused_elsewhere() {
    let world = on_linux("docker: {image: kinhin-ci}\n");
    let linux = Recipe {
        guest: RecipeGuest::Linux,
        ..recipe(RecipeRuntime::Tart, None)
    };
    for (recipe, what) in [
        (recipe(RecipeRuntime::Tart, None), "this recipe makes a macOS image"),
        (linux, "this recipe is for Tart"),
        (
            recipe(RecipeRuntime::Container, None),
            "this recipe is for Apple container",
        ),
    ] {
        let why = problem(&world, &recipe, "x").await;
        assert!(why.starts_with(what) && why.contains("only a Mac"), "{why}");
    }
}

#[tokio::test]
async fn a_container_recipe_becomes_a_section_and_then_a_pool() {
    let world = on_mac(BASE);
    let recipe = Recipe {
        platform: Some(LinuxPlatform::Amd64),
        docker_inside: Some(true),
        ..recipe(RecipeRuntime::Container, None)
    };
    let first = plan(&world, &recipe, "ci").await.unwrap();
    assert_eq!(first.config, EntryChange::Add);
    assert_eq!(first.command(), "kinhin image prepare --container --target kinhin-ci");
    assert_eq!(first.image.as_deref(), Some("kinhin-ci"));
    assert!(
        first
            .notes
            .iter()
            .any(|note| note.contains("has no container: section yet"))
    );
    assert!(
        first
            .notes
            .contains(&LinuxPlatform::CONTAINER_EMULATION_NOTICE.to_owned())
    );
    apply(&world, first).await;
    assert_eq!(saved(&world, RecipeSource::Container { pool: None }).await, recipe);

    let pools = "container:\n  provision_script: /section.sh\n  platform: linux/arm64\n  toolchains: {specs: [node@22]}\n  \
                 pools:\n    web: {image: kinhin-web, labels: [web], cpus: 6}\n";
    let world = on_mac(&format!("{BASE}{pools}"));
    let pool = plan(&world, &recipe, "ci").await.unwrap();
    assert_eq!(pool.config, EntryChange::Add, "{pool:?}");
    assert!(
        pool.notes
            .iter()
            .any(|note| note.contains("container.provision_script"))
    );
    assert_eq!(pool.command(), "kinhin image prepare --container --pool ci");
    apply(&world, pool).await;
    let container = config(&world).container.unwrap();
    let named = |name: &str| {
        let mut pools = container.named_pools.iter();
        pools.find(|pool| pool.name.as_deref() == Some(name)).unwrap()
    };
    let (ci, web) = (named("ci"), named("web"));
    assert_eq!((ci.image.as_str(), ci.platform), ("kinhin-ci", LinuxPlatform::Amd64));
    // Not those of the section.
    assert_eq!(ci.toolchains, Some(ToolchainsConfig::default()));
    assert_eq!(web.cpus, 6);

    // The pool changes, and keeps its image.
    let other = Recipe {
        platform: None,
        ..recipe.clone()
    };
    let change = plan(&world, &other, "web").await.unwrap();
    assert_eq!(
        (&change.config, change.image.as_deref()),
        (&EntryChange::Replace, Some("kinhin-web"))
    );
    apply(&world, change).await;
    let container = config(&world).container.unwrap();
    let web = container
        .named_pools
        .iter()
        .find(|pool| pool.name.as_deref() == Some("web"));
    assert_eq!(web.unwrap().cpus, 6);
}

#[tokio::test]
async fn a_section_for_another_image_is_left_alone() {
    let yaml = format!("{BASE}container:\n  image: kinhin-mine\n  cpus: 6\ndocker:\n  image: mine\n");
    let world = on_mac(&yaml);
    let mut with_script = recipe(RecipeRuntime::Container, Some("echo hi\n"));
    for (runtime, header, hint) in [
        (RecipeRuntime::Container, "container:\n", true),
        (RecipeRuntime::Docker, "docker:\n", false),
    ] {
        with_script.runtime = runtime;
        let plan = plan(&world, &with_script, "ci").await.unwrap();
        let EntryChange::ByHand(section) = &plan.config else {
            panic!("{plan:?}")
        };
        assert!(section.starts_with(header) && section.contains(DIGEST), "{section}");
        assert_eq!(plan.notes.iter().any(|note| note.contains("use --as mine")), hint);
        // It works as it is.
        let whole = on_mac(&format!("{BASE}{section}\n"));
        config(&whole);
        assert!(plan.writes_something());
        apply(&world, plan).await;
    }
    assert_eq!(text(&world), yaml);
    for file in ["container/ci.sh", "docker/ci.sh"] {
        assert!(script_file(&world, file).exists());
    }
}

#[tokio::test]
async fn a_docker_recipe_on_linux() {
    let start = BASE.replace("image: main  # the big one\n", "").replace(", macos", "");
    let world = on_linux(&format!(
        "{start}docker:\n  image: kinhin-ci  # the only one\n  cpus: 3\n"
    ));
    let mut recipe = docker(Some("apt-get install -y jq\n"));
    let first = plan(&world, &recipe, "ci").await.unwrap();
    assert_eq!(first.config, EntryChange::Replace, "{first:?}");
    apply(&world, first).await;
    assert_eq!(saved(&world, RecipeSource::Docker).await, recipe);
    assert_eq!(config(&world).docker.unwrap().cpus, 3);

    recipe.provision_script = Some("apt-get install -y yq\n".to_owned());
    recipe.labels = vec!["fast".to_owned()];
    recipe.platform = Some(LinuxPlatform::native(HostArch::X86_64));
    recipe.base.digest = None;
    let next = plan(&world, &recipe, "ci").await.unwrap();
    assert_eq!(
        (change(&next), next.replaces_something()),
        (Some(ScriptChange::Replace), true)
    );
    for note in [
        "Docker runners take no labels",
        "doesn't pin an exact version",
        LinuxPlatform::EMULATION_NOTICE,
    ] {
        assert!(next.notes.iter().any(|found| found.contains(note)), "{:?}", next.notes);
    }
}

#[tokio::test]
async fn nothing_is_written_when_something_changed_since_the_plan() {
    let world = on_mac(BASE);
    let recipe = docker(Some("echo hi\n"));
    let first = plan(&world, &recipe, "ci").await.unwrap();
    let changed = format!("{BASE}max_runners: 2\n");
    world.configure(&changed);
    let error = workshop(&world).apply_recipe(first).await.unwrap_err();
    assert!(error.to_string().starts_with("the config changed while"), "{error}");
    assert_eq!((text(&world), has_scripts(&world)), (changed, false));

    let next = plan(&world, &recipe, "ci").await.unwrap();
    let file = script_file(&world, "docker/ci.sh");
    std::fs::create_dir_all(file.parent().unwrap()).unwrap();
    std::fs::write(&file, "echo other\n").unwrap();
    let error = workshop(&world).apply_recipe(next).await.unwrap_err();
    assert!(
        error.to_string().starts_with("the setup script's file changed while"),
        "{error}"
    );
    assert_eq!(std::fs::read_to_string(&file).unwrap(), "echo other\n");
}

#[tokio::test]
async fn the_script_goes_back_when_the_config_cannot_change() {
    let world = on_mac(BASE);
    let config_file = world.file("config.yaml");
    let file = script_file(&world, "docker/ci.sh");
    let recipe = docker(Some("echo new\n"));
    let refused = ErrorKind::PermissionDenied;

    // The script itself cannot be written.
    let first = plan(&world, &recipe, "ci").await.unwrap();
    world.os.fail_for(&file, Call::Rename, 1, refused);
    let error = workshop(&world).apply_recipe(first).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert!(
        error.to_string().starts_with("the setup script could not be written: "),
        "{error}"
    );
    assert!(!file.exists());

    // A new script goes away again.
    let next = plan(&world, &recipe, "ci").await.unwrap();
    world.os.fail_for(&config_file, Call::Rename, 1, refused);
    let error = workshop(&world).apply_recipe(next).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Config);
    assert_eq!((text(&world).as_str(), file.exists()), (BASE, false));

    // One that was there comes back.
    std::fs::write(&file, "echo old\n").unwrap();
    let next = plan(&world, &recipe, "ci").await.unwrap();
    world.os.fail_for(&config_file, Call::Rename, 1, refused);
    workshop(&world).apply_recipe(next).await.unwrap_err();
    assert_eq!(std::fs::read_to_string(&file).unwrap(), "echo old\n");

    // Or not, which is only logged.
    std::fs::remove_file(&file).unwrap();
    let next = plan(&world, &recipe, "ci").await.unwrap();
    world.os.fail_for(&config_file, Call::Rename, 1, refused);
    world.os.fail_for(&file, Call::RemoveFile, 1, refused);
    workshop(&world).apply_recipe(next).await.unwrap_err();
    assert_eq!(std::fs::read_to_string(&file).unwrap(), "echo new\n");
}

#[tokio::test]
async fn the_config_can_change_after_the_script_was_written() {
    let world = on_mac(BASE);
    let next = plan(&world, &docker(Some("echo new\n")), "ci").await.unwrap();
    let (file, script) = (world.file("config.yaml"), script_file(&world, "docker/ci.sh"));
    let changed = format!("{BASE}max_runners: 2\n");
    let text_after = changed.clone();
    world
        .os
        .before_for(&script, Call::Rename, 1, move || std::fs::write(file, changed).unwrap());
    let error = workshop(&world).apply_recipe(next).await.unwrap_err();
    assert!(error.to_string().starts_with("the config changed while"), "{error}");
    assert_eq!((text(&world), script.exists()), (text_after, false));
}

#[tokio::test]
async fn a_folder_in_the_place_of_the_script_stays() {
    let world = on_mac(BASE);
    let file = script_file(&world, "docker/ci.sh");
    std::fs::create_dir_all(&file).unwrap();
    let why = problem(&world, &docker(Some("echo hi\n")), "ci").await;
    assert!(why.contains("is not a plain file"), "{why}");
    assert!(file.is_dir());
}

#[cfg(unix)]
#[tokio::test]
async fn a_link_in_the_place_of_the_script_is_not_followed() {
    let world = on_mac(BASE);
    let victim = world.folder.path().join("victim");
    std::fs::write(&victim, "keep").unwrap();
    let file = script_file(&world, "docker/ci.sh");
    std::fs::create_dir_all(file.parent().unwrap()).unwrap();
    std::os::unix::fs::symlink(&victim, &file).unwrap();
    let why = problem(&world, &docker(Some("echo hi\n")), "ci").await;
    assert!(why.contains("is not a plain file"), "{why}");
    assert_eq!(std::fs::read_to_string(&victim).unwrap(), "keep");
}

/// In the token file of Linux.
#[cfg(unix)]
#[tokio::test]
async fn a_token_is_kept_for_each_server() {
    use kinhin_core::paths::Platform;
    use kinhin_domain::Secret;

    let mut world = World::empty();
    world.environment.clear();
    world.platform = Platform::Linux;
    let workshop = workshop(&world);
    let server = ProServer::new(ProServer::PUBLIC).unwrap();
    let other = ProServer::new("https://pro.example.test").unwrap();
    assert!(workshop.recipe_token(&server).await.unwrap().is_none());
    let token = Secret::new("site-token-1234567".to_owned());
    let place = workshop.store_recipe_token(&server, token).await.unwrap();
    assert!(place.starts_with("the token file"), "{place}");
    let stored = workshop.recipe_token(&server).await.unwrap().unwrap();
    assert_eq!(stored.expose(), "site-token-1234567");
    assert!(workshop.recipe_token(&other).await.unwrap().is_none());
    let removed = workshop.take_recipe_token(&server).await.unwrap().unwrap();
    assert_eq!(removed.expose(), "site-token-1234567");
    assert!(workshop.take_recipe_token(&server).await.unwrap().is_none());

    world.os.fail(Call::Rename, 1, ErrorKind::PermissionDenied);
    let error = workshop.store_recipe_token(&server, stored).await.unwrap_err();
    assert!(matches!(error, RecipeTrouble::Credentials(_)), "{error}");
    assert_eq!(error.category(), ErrorCategory::Other);
}

#[tokio::test]
async fn the_versions_that_were_seen_are_kept() {
    let world = World::empty();
    let workshop = workshop(&world);
    let place = RecipePlace {
        server: ProServer::new(ProServer::PUBLIC).unwrap(),
        workspace: "w".to_owned(),
        name: "ci".to_owned(),
    };
    assert_eq!(workshop.seen_recipe(place.clone()).await, 0);
    workshop.saw_recipe(place.clone(), 4).await;
    assert_eq!(workshop.seen_recipe(place.clone()).await, 4);
    workshop.forget_recipe(place.clone()).await;
    assert_eq!(workshop.seen_recipe(place).await, 0);
    let error = RecipeTrouble::from(RecipeError::NoWorkspace);
    assert_eq!(error.category(), ErrorCategory::Other);
}

#[tokio::test]
async fn an_image_moves_only_through_a_runtime_that_is_here() {
    let world = on_mac(BASE);
    let server = || ProServer::new(ProServer::PUBLIC).unwrap();
    let client = || RecipeClient::new(server(), "a-token", workshop(&world).redactor).unwrap();
    let why = async |runtime| {
        let carrier = workshop(&world).image_carrier(client(), runtime).await;
        carrier.map(drop).unwrap_err().to_string()
    };
    let tart = why(RecipeRuntime::Tart).await;
    assert!(tart.contains("can't be uploaded"), "{tart}");
    why(RecipeRuntime::Docker).await;
    world.configure("image: [");
    let broken = why(RecipeRuntime::Docker).await;
    assert!(broken.contains("YAML"), "{broken}");
}

#[tokio::test]
async fn a_recipe_and_a_config_have_to_be_readable() {
    let world = on_mac(BASE);
    let mut wrong = docker(None);
    wrong.base.reference = "a b".to_owned();
    problem(&world, &wrong, "ci").await;
    std::fs::write(world.file("config.yaml"), b"image: \xff").unwrap();
    problem(&world, &docker(None), "ci").await;
}

#[tokio::test]
async fn a_folder_that_took_the_place_of_the_script_stays() {
    let world = on_mac(BASE);
    let next = plan(&world, &docker(Some("echo hi\n")), "ci").await.unwrap();
    let file = script_file(&world, "docker/ci.sh");
    std::fs::create_dir_all(&file).unwrap();
    let error = workshop(&world).apply_recipe(next).await.unwrap_err();
    assert!(error.to_string().contains("is not a plain file"), "{error}");
    assert!(file.is_dir());
}

#[tokio::test]
async fn a_recipe_without_a_script_has_none_to_put_back() {
    let world = on_mac(BASE);
    let next = plan(&world, &docker(None), "ci").await.unwrap();
    world
        .os
        .fail_for(&world.file("config.yaml"), Call::Rename, 1, ErrorKind::PermissionDenied);
    workshop(&world).apply_recipe(next).await.unwrap_err();
    assert_eq!((text(&world).as_str(), has_scripts(&world)), (BASE, false));
}

#[tokio::test]
async fn a_pool_that_is_shared_with_another_is_changed_by_hand() {
    let pools = "{ci: &ci {image: kinhin-ci, base_image: 'ubuntu:22.04', labels: [a]}, other: {<<: *ci, labels: [b]}}";
    let world = on_mac(&format!("{BASE}container:\n  pools: {pools}\n"));
    let plan = plan(&world, &recipe(RecipeRuntime::Container, None), "ci")
        .await
        .unwrap();
    let EntryChange::ByHand(text) = &plan.config else {
        panic!("{plan:?}")
    };
    assert!(text.starts_with("container:\n  pools:\n    ci:"), "{text}");
}

#[tokio::test]
async fn a_list_that_another_section_shares_stays_as_it_is() {
    let yaml = format!(
        "{BASE}docker: {{image: kinhin-ci, base_image: 'ubuntu:22.04', toolchains: &tools {{specs: [go]}}}}\n\
         container: {{image: other, base_image: 'ubuntu:22.04', toolchains: *tools}}\n"
    );
    let plan = plan(&on_mac(&yaml), &docker(None), "ci").await.unwrap();
    assert!(matches!(plan.config, EntryChange::ByHand(_)), "{plan:?}");
}

/// What an alias stands for is written elsewhere, and may be used there.
#[tokio::test]
async fn an_entry_that_is_shared_with_another_is_changed_by_hand() {
    let shared = "&shared {image: kinhin-ci, base_image: 'ubuntu:22.04'}";
    for yaml in [
        format!("{BASE}container: {shared}\ndocker: *shared\n"),
        format!("{BASE}docker: {shared}\ncontainer: *shared\n"),
    ] {
        let world = on_mac(&yaml);
        for runtime in [RecipeRuntime::Docker, RecipeRuntime::Container] {
            let plan = plan(&world, &recipe(runtime, None), "ci").await.unwrap();
            assert!(matches!(plan.config, EntryChange::ByHand(_)), "{plan:?}");
        }
    }
}
