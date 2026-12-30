//! The `library_*` methods and the jobs that save an image and use one, against a service of their own. What `kinhin recipe`
//! does with the same parts has its tests in `kinhin-cli`.

use std::sync::Arc;
use std::time::Duration;

use kinhin_core::paths::Platform;
use kinhin_daemon::{Client, LibraryAddress};
use kinhin_domain::{HostArch, HostFacts, HostOs, Secret};
use kinhin_features::recipes::{ProServer, RecipeDocument};
use kinhin_schema::rpc::{
    JobStatusReply, LibraryChange, LibraryGuest, LibraryImageReply, LibraryPhase, LibraryRecipeState,
    LibraryRefusalReason, LibraryReply, LibrarySavePlanReply, LibrarySignInReply, LibrarySignInState,
    LibrarySignInStatusReply, LibrarySignOutReply, LibraryUsePlanReply, MachineJobState, RpcMethod,
};
use kinhin_testkit::command::{FakeRunner, Reply};
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use self::docker::{Docker, Image, Parts, layer};
use self::service::{Service, TOKEN, WORKSPACE};
use crate::calls::refusal;
use crate::images::with_docker;
use crate::jobs::{cancel, end_of, start, status};
use crate::world::{World, mac, read, until};

#[path = "../../../kinhin-features/tests/recipes/docker.rs"]
mod docker;
#[path = "../../../kinhin-features/tests/recipes/service.rs"]
mod service;

const DIGEST: &str = "sha256:a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1";
const START: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
                     isolation: shared\n";
/// The name of the image in [`docker_config`].
const NAME: &str = "kinhin-ci:latest";

fn docker_config(more: &str) -> String {
    format!("docker: {{image: kinhin-ci, base_image: 'ubuntu:24.04@{DIGEST}'{more}}}\n{ONLY_DOCKER}")
}

const ONLY_DOCKER: &str = "runtimes: {default: docker, tart: {enabled: false}}\n";

/// A machine that nobody signed in on.
fn machine(os: HostOs, service: &Service, config: &str) -> World {
    let mut world = World::empty();
    // The images of these tests are for this processor.
    let arch = if os == HostOs::MacOs {
        HostArch::Arm64
    } else {
        HostArch::X86_64
    };
    *world.machine.lock().unwrap() = HostFacts { os, arch, ..mac() };
    // Every system has this store of tokens, and only Linux has the token file.
    world.environment = vec![("KINHIN_TOKEN_STORE", "env".to_owned())];
    world.library = LibraryAddress {
        server: service.address(),
        relay: service.address(),
    };
    if !config.is_empty() {
        world.configure(&format!("{START}{config}"));
    }
    world
}

async fn sign_in(world: &World) {
    let server = ProServer::new(&world.library.server).unwrap();
    let token = Secret::new(TOKEN.to_owned());
    world.workshop().0.store_recipe_token(&server, token).await.unwrap();
}

/// A Linux machine that is signed in, with this config.
async fn linux(service: &Service, config: &str) -> World {
    let world = machine(HostOs::Linux, service, config);
    sign_in(&world).await;
    world
}

/// Its Docker, which has `image` under the name in the config.
fn docker(world: &World, image: Option<&Image>) -> (Docker, Arc<FakeRunner>) {
    let runner = with_docker(world);
    world.outside.images.lock().unwrap().as_mut().unwrap().facts.os = HostOs::Linux;
    let docker = Docker::default();
    if let Some(image) = image {
        docker.put(NAME, image);
    }
    runner.on("image", [docker.reply()]);
    (docker, runner)
}

fn image(files: &[(&str, &str)]) -> Image {
    Parts::of(vec![layer(files)]).image()
}

async fn ask<T: DeserializeOwned>(client: &Client, method: RpcMethod, asked: Value) -> T {
    read(client.command_with(method, &asked).await.unwrap())
}

async fn library(client: &Client) -> LibraryReply {
    ask(client, RpcMethod::Library, json!({})).await
}

/// The start of a job that saves the image of `docker:` as `ci`.
fn save(more: &Value) -> Value {
    let mut save = json!({
        "source": {"runtime": "docker"}, "name": "ci", "workspace": WORKSPACE, "withImage": false, "allowSecrets": false,
        "force": false,
    });
    save.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
    json!({"kind": "save_library_image", "save": save})
}

async fn done(client: &Client, job: Value) -> JobStatusReply {
    let id = start(client, job).await;
    end_of(client, &id).await
}

/// A recipe as somebody else would write it.
fn recipe(runtime: &str, guest: &str, more: &Value) -> String {
    let mut recipe = json!({
        "schema": 1, "runtime": runtime, "guest": guest, "base": {"reference": "ubuntu:24.04", "digest": DIGEST},
        "labels": [],
    });
    recipe
        .as_object_mut()
        .unwrap()
        .extend(more.as_object().unwrap().clone());
    recipe.to_string()
}

/// One that uses `ci` of the library, as `library_use_plan` said.
fn using(plan: &LibraryUsePlanReply, more: &Value) -> Value {
    let mut asked = json!({
        "name": "ci", "workspace": WORKSPACE, "version": plan.version.version, "download": false, "build": false,
        "confirmation": plan.confirmation,
    });
    asked.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
    json!({"kind": "use_library_image", "use": asked})
}

async fn plan(client: &Client, more: &Value) -> LibraryUsePlanReply {
    let mut asked = json!({"name": "ci", "workspace": WORKSPACE, "download": false});
    asked.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
    ask(client, RpcMethod::LibraryUsePlan, asked).await
}

#[tokio::test]
async fn the_images_of_this_machine_are_there_without_a_sign_in() {
    let service = Service::start().await;
    let world = machine(HostOs::Linux, &service, &docker_config(""));
    let daemon = world.start().await;
    let found = library(&daemon.client).await;
    assert_eq!((found.signed_in, found.problem, found.workspace), (false, None, None));
    assert_eq!((found.server, found.recipes.len()), (service.address(), 0));
    let [ci] = &found.images[..] else {
        panic!("{:?}", found.images)
    };
    assert_eq!(
        (ci.name.as_str(), &ci.state),
        ("kinhin-ci", &LibraryRecipeState::Absent)
    );
    assert_eq!(
        (ci.source.runtime.as_str(), &ci.guest),
        ("docker", &Some(LibraryGuest::Linux))
    );
    assert!(service.take_asked().is_empty());

    for (method, asked) in [
        (RpcMethod::LibraryImage, json!({"name": "ci", "workspace": WORKSPACE})),
        (RpcMethod::LibraryDelete, json!({"name": "ci", "workspace": WORKSPACE})),
        (
            RpcMethod::LibraryUsePlan,
            json!({"name": "ci", "workspace": WORKSPACE, "download": true}),
        ),
        (RpcMethod::JobStart, save(&json!({}))),
        (
            RpcMethod::JobStart,
            json!({"kind": "use_library_image", "use": {
                "name": "ci", "workspace": WORKSPACE, "version": 1, "download": true, "build": false, "confirmation": "",
            }}),
        ),
    ] {
        let why = refusal(&daemon.client, method, &asked).await;
        assert_eq!(why, "you are not signed in: sign in to Kinhin Pro first");
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_config_that_is_missing_or_wrong_has_no_images() {
    let service = Service::start().await;
    let world = linux(&service, "").await;
    let daemon = world.start().await;
    let found = library(&daemon.client).await;
    assert_eq!((found.images.len(), found.problem, found.signed_in), (0, None, true));
    world.configure("accounts: 7\n");
    let found = library(&daemon.client).await;
    assert_eq!((found.images.len(), found.signed_in), (0, true));
    assert!(found.problem.unwrap().contains("accounts"));
    daemon.end().await.unwrap();
}

/// Each kind of image that a config can have, on a Mac.
#[tokio::test]
async fn every_image_in_the_config_is_listed() {
    let service = Service::start().await;
    let config = format!(
        "image: main\nbase_image: 'ghcr.io/cirruslabs/macos-tahoe-xcode:latest@{DIGEST}'\nimages: [{{name: odd, base_image: \
         'ghcr.io/acme/thing:1', labels: [odd]}}]\ncontainer: {{image: kinhin-box, toolchains: {{specs: ['node@24']}}}}\n\
         runtimes: {{default: tart}}\n"
    );
    let world = machine(HostOs::MacOs, &service, &config);
    let daemon = world.start().await;
    let names = |found: LibraryReply| -> Vec<_> {
        let image = |image: kinhin_schema::rpc::LibraryLocalImage| {
            let runtime = image.source.runtime.as_str().to_owned();
            (image.name, runtime, image.source.name, image.tools)
        };
        found.images.into_iter().map(image).collect()
    };
    let found = library(&daemon.client).await;
    let odd = found.images[1].problem.clone().unwrap();
    assert!(odd.contains("can't tell which system"), "{odd}");
    assert_eq!(found.images[0].guest, Some(LibraryGuest::Macos));
    let expected = [("main", "tart", None, 0), ("odd", "tart", Some("odd"), 0)];
    let expected: Vec<_> = expected
        .into_iter()
        .chain([("kinhin-box", "appleContainer", None, 1)])
        .map(|(name, runtime, own, tools)| (name.to_owned(), runtime.to_owned(), own.map(str::to_owned), tools))
        .collect();
    assert_eq!(names(found), expected);

    world.configure(&format!(
        "{START}container: {{image: kinhin-box, pools: {{small: {{image: kinhin-small, labels: [small]}}}}}}\nruntimes: \
         {{default: appleContainer, tart: {{enabled: false}}}}\n"
    ));
    let found = library(&daemon.client).await;
    assert_eq!(found.problem, None);
    let found = names(found);
    let pool = found.iter().find(|(name, ..)| name == "kinhin-small").unwrap();
    assert_eq!(pool.2.as_deref(), Some("small"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_image_is_compared_with_the_library() {
    let service = Service::start().await;
    let world = linux(&service, &docker_config("")).await;
    let daemon = world.start().await;
    let client = &daemon.client;
    let saved = done(client, save(&json!({}))).await;
    assert_eq!((saved.state, saved.problem), (MachineJobState::Succeeded, None));
    assert_eq!(saved.library.unwrap().version, Some(1));
    assert_eq!(saved.lines, ["saved as version 1"]);

    let state = async || {
        let found = library(client).await;
        let (image, recipe) = (&found.images[0], &found.recipes[0]);
        assert_eq!((image.recipe.as_deref(), &image.state), (Some("ci"), &recipe.state));
        assert_eq!(image.version, recipe.local_version);
        (recipe.state.clone(), recipe.version, recipe.local_version)
    };
    assert_eq!(state().await, (LibraryRecipeState::Current, 1, Some(1)));
    service.put(
        "ci",
        &recipe("docker", "linux", &json!({"provisionScript": "echo new\n"})),
    );
    assert_eq!(state().await, (LibraryRecipeState::Outdated, 2, Some(1)));
    // Now it is like no version. This machine has seen the first one.
    world.configure(&format!(
        "{START}{}",
        docker_config(", toolchains: {specs: ['node@24']}")
    ));
    assert_eq!(state().await, (LibraryRecipeState::Changed, 2, Some(1)));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn two_recipes_that_say_the_same_are_both_here() {
    let service = Service::start().await;
    let world = linux(&service, &docker_config("")).await;
    let daemon = world.start().await;
    let client = &daemon.client;
    assert_eq!(done(client, save(&json!({}))).await.state, MachineJobState::Succeeded);
    // Somebody else has the same recipe, under a name that is listed first.
    service.put("a-copy", &service.document("ci"));

    let found = library(client).await;
    let recipes = found.recipes.iter();
    let recipes: Vec<_> = recipes
        .map(|recipe| (recipe.name.as_str(), &recipe.state, recipe.local_version))
        .collect();
    let current = &LibraryRecipeState::Current;
    assert_eq!(recipes, [("a-copy", current, Some(1)), ("ci", current, Some(1))]);
    // The image is the one that this machine saved.
    assert_eq!(found.images[0].recipe.as_deref(), Some("ci"));

    let gone = json!({"name": "ci", "workspace": WORKSPACE});
    client.command_with(RpcMethod::LibraryDelete, &gone).await.unwrap();
    let image = &library(client).await.images[0];
    assert_eq!((image.recipe.as_deref(), &image.state), (Some("a-copy"), current));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_library_says_who_and_what_is_in_it() {
    let service = Service::start().await;
    let other = "11111111-8a55-4c6e-9d0a-0d8f5b1f2a11";
    service.set_workspaces(vec![
        json!({"id": other, "role": "member"}),
        json!({"id": WORKSPACE, "role": "owner", "name": "Acme"}),
    ]);
    service.put("xcode", &recipe("tart", "macos", &json!({})));
    service.put("future", &recipe("quantum", "linux", &json!({})));
    service.put("strange", &recipe("docker", "plan9", &json!({})));
    service.put("ci", &recipe("docker", "linux", &json!({})));
    let world = linux(&service, &docker_config("")).await;
    let daemon = world.start().await;
    let client = &daemon.client;
    let found = library(client).await;
    assert_eq!(found.workspace.as_deref(), Some(other));
    let found: LibraryReply = ask(client, RpcMethod::Library, json!({"workspace": WORKSPACE})).await;
    assert_eq!(found.workspace.as_deref(), Some(WORKSPACE));
    let account = found.account.unwrap();
    assert_eq!((account.name.as_str(), account.workspaces.len()), ("Sam", 2));
    assert_eq!(account.workspaces[0].name, None);
    assert_eq!(account.workspaces[1].name.as_deref(), Some("Acme"));
    let usage = found.usage.unwrap();
    assert_eq!((usage.used_bytes, usage.limit_bytes), (0, 20 << 30));
    let of = |name: &str| found.recipes.iter().find(|recipe| recipe.name == name).unwrap();
    assert_eq!((of("ci").problem.clone(), of("ci").saved_by.as_str()), (None, "Sam"));
    assert!(of("ci").saved_at.is_some());
    let mac = of("xcode").problem.clone().unwrap();
    assert!(mac.contains("which only a Mac can build and run"), "{mac}");
    assert_eq!(of("future").runtime.as_str(), "quantum");
    for unknown in ["future", "strange"] {
        let why = of(unknown).problem.clone().unwrap();
        assert!(why.contains("Update kinhin"), "{why}");
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_service_that_does_not_help_is_no_reason_to_show_nothing() {
    let service = Service::start().await;
    let world = linux(&service, &docker_config("")).await;
    let daemon = world.start().await;
    let client = &daemon.client;
    service.put("ci", &recipe("docker", "linux", &json!({"provisionScript": "true\n"})));
    // The account is there, and the rest is not.
    service.twist(1, 500, &json!({}));
    let found = library(client).await;
    assert_eq!((found.images.len(), found.signed_in), (1, true));
    assert!(found.account.is_some());

    service.set_workspaces(Vec::new());
    let found = library(client).await;
    assert!(found.problem.unwrap().contains("belongs to no workspace"));
    assert_eq!((found.signed_in, found.workspace), (true, None));

    service.twist(
        0,
        401,
        &json!({"error": {"code": "UNAUTHENTICATED", "message": "Your sign-in ran out."}}),
    );
    let found = library(client).await;
    assert_eq!((found.signed_in, found.images.len()), (false, 1));
    assert!(found.problem.unwrap().starts_with("Your sign-in ran out."));
    daemon.end().await.unwrap();
}

/// A Relay that answers `route` with these, one after the other.
async fn answers(relay: &MockServer, route: &str, answers: &[(u16, Value)]) {
    for (status, body) in answers {
        let answer = ResponseTemplate::new(*status).set_body_json(body);
        let route = Mock::given(path(format!("/api/auth/{route}"))).respond_with(answer);
        route.up_to_n_times(1).mount(relay).await;
    }
}

fn code(relay: &MockServer, code: &str) -> (u16, Value) {
    let page = format!("{}/device?user_code={code}", relay.uri());
    let answer = json!({
        "device_code": format!("device-secret-{code}"), "user_code": code, "verification_uri": page,
        "verification_uri_complete": page, "expires_in": 600, "interval": 1,
    });
    (200, answer)
}

async fn sign_in_state(client: &Client) -> LibrarySignInStatusReply {
    ask(client, RpcMethod::LibrarySignInStatus, json!({})).await
}

#[tokio::test]
async fn a_browser_signs_the_daemon_in_and_a_client_out() {
    let service = Service::start().await;
    let relay = MockServer::start().await;
    let codes = [
        code(&relay, "ABCD-1234"),
        code(&relay, "EFGH-5678"),
        code(&relay, "WXYZ-9999"),
    ];
    answers(&relay, "device/code", &codes).await;
    let mut world = machine(HostOs::Linux, &service, &docker_config(""));
    world.library.relay = relay.uri();
    let daemon = world.start().await;
    let client = &daemon.client;
    assert_eq!(sign_in_state(client).await.state, LibrarySignInState::Idle);

    // The second takes the place of the first, and is cancelled.
    let first: LibrarySignInReply = ask(client, RpcMethod::LibrarySignIn, json!({})).await;
    assert_eq!((first.code.as_str(), first.seconds), ("ABCD-1234", 600));
    assert_eq!(first.page, format!("{}/device?user_code=ABCD-1234", relay.uri()));
    let second: LibrarySignInReply = ask(client, RpcMethod::LibrarySignIn, json!({})).await;
    assert_eq!(second.code, "EFGH-5678");
    assert_eq!(sign_in_state(client).await.state, LibrarySignInState::Waiting);
    client.command(RpcMethod::LibrarySignInCancel, None).await.unwrap();
    assert_eq!(sign_in_state(client).await.state, LibrarySignInState::Idle);

    let token = json!({"access_token": TOKEN, "token_type": "Bearer", "expires_in": 604_800});
    let pending = json!({"error": "authorization_pending"});
    answers(&relay, "device/token", &[(400, pending), (200, token)]).await;
    let _: LibrarySignInReply = ask(client, RpcMethod::LibrarySignIn, json!({})).await;
    until("the browser approves it", async || {
        sign_in_state(client).await.state == LibrarySignInState::SignedIn
    })
    .await;
    assert!(library(client).await.signed_in);
    let told = daemon.log.recent(5_000);
    assert!(!told.iter().any(|entry| entry.message.contains(TOKEN)));

    // The Relay is gone, so the sign-in stays valid there.
    let out: LibrarySignOutReply = ask(client, RpcMethod::LibrarySignOut, json!({})).await;
    assert!(out.warning.unwrap().contains("until it runs out"));
    let found = library(client).await;
    assert_eq!((found.signed_in, found.account, found.problem), (false, None, None));
    let out: LibrarySignOutReply = ask(client, RpcMethod::LibrarySignOut, json!({})).await;
    assert_eq!(out.warning, None);
    assert_eq!(sign_in_state(client).await.state, LibrarySignInState::Idle);

    sign_in(&world).await;
    answers(&relay, "site/sign-out", &[(200, json!({}))]).await;
    let out: LibrarySignOutReply = ask(client, RpcMethod::LibrarySignOut, json!({})).await;
    assert_eq!(out.warning, None);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_sign_in_that_fails_says_why() {
    let service = Service::start().await;
    let relay = MockServer::start().await;
    let codes = [code(&relay, "ABCD-1234"), code(&relay, "EFGH-5678")];
    answers(&relay, "device/code", &codes).await;
    let refused = json!({"error": "access_denied"});
    let useless = json!({"access_token": "another-token-1234567", "token_type": "Bearer"});
    answers(&relay, "device/token", &[(400, refused), (200, useless)]).await;
    let mut world = machine(HostOs::Linux, &service, "");
    world.library.relay = relay.uri();
    let daemon = world.start().await;
    let client = &daemon.client;
    let failed = async || {
        let _: LibrarySignInReply = ask(client, RpcMethod::LibrarySignIn, json!({})).await;
        until("it fails", async || {
            sign_in_state(client).await.state == LibrarySignInState::Failed
        })
        .await;
        sign_in_state(client).await.problem.unwrap()
    };
    assert_eq!(
        failed().await,
        "you are not signed in: the sign-in was refused in the browser"
    );
    // A token that the service does not know is not stored.
    let why = failed().await;
    assert!(!why.contains("another-token"), "{why}");
    assert!(!library(client).await.signed_in);
    let why = refusal(client, RpcMethod::LibrarySignIn, &json!({})).await;
    assert!(why.contains("answered with status 404"), "{why}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_address_that_is_none_is_refused() {
    let service = Service::start().await;
    let mut world = machine(HostOs::Linux, &service, "");
    world.library.relay = "ftp://relay".to_owned();
    let daemon = world.start().await;
    for method in [RpcMethod::LibrarySignIn, RpcMethod::LibrarySignOut] {
        let why = refusal(&daemon.client, method, &json!({})).await;
        assert!(why.contains("the server address can't be used"), "{why}");
    }
    daemon.end().await.unwrap();
    world.library.server = "ftp://pro".to_owned();
    let daemon = world.start().await;
    for method in [RpcMethod::Library, RpcMethod::LibrarySignIn, RpcMethod::LibrarySignOut] {
        let why = refusal(&daemon.client, method, &json!({})).await;
        assert!(why.contains("the server address can't be used"), "{why}");
    }
    let why = refusal(&daemon.client, RpcMethod::JobStart, &save(&json!({}))).await;
    assert!(why.contains("the server address can't be used"), "{why}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn one_recipe_is_shown_and_deleted() {
    let service = Service::start().await;
    let script = "echo \u{202e}hello\n";
    let more = json!({
        "provisionScript": script, "labels": ["big"], "toolchains": {"specs": ["node@24"]}, "platform": "linux/amd64",
    });
    service.put("ci", &recipe("docker", "linux", &json!({})));
    service.put("ci", &recipe("docker", "linux", &more));
    service.put("other", &recipe("docker", "linux", &json!({})));
    let world = linux(&service, "").await;
    let daemon = world.start().await;
    let client = &daemon.client;
    let asked = json!({"name": "ci", "workspace": WORKSPACE});
    let ci: LibraryImageReply = ask(client, RpcMethod::LibraryImage, asked.clone()).await;
    assert_eq!((ci.version.version, ci.versions.len()), (2, 2));
    let content = ci.content;
    assert_eq!((content.base.as_str(), content.is_pinned), ("ubuntu:24.04", true));
    assert_eq!(
        (content.tools, content.labels),
        (vec!["node@24".to_owned()], vec!["big".to_owned()])
    );
    assert_eq!(content.platform.as_deref(), Some("linux/amd64"));
    // What a terminal or a window would hide is shown.
    assert!(!content.script.unwrap().contains('\u{202e}'));
    let events = ci.activity.unwrap();
    assert_eq!(
        (events.len(), events[0].action.as_str(), events[0].version),
        (1, "saved", Some(2))
    );
    let first = json!({"name": "ci", "workspace": WORKSPACE, "version": 1});
    let first: LibraryImageReply = ask(client, RpcMethod::LibraryImage, first).await;
    assert_eq!((first.version.version, first.content.script), (1, None));
    service.set_workspaces(vec![json!({"id": WORKSPACE, "role": "member"})]);
    let ci: LibraryImageReply = ask(client, RpcMethod::LibraryImage, asked.clone()).await;
    assert_eq!(ci.activity, None);
    let missing = json!({"name": "ci", "workspace": WORKSPACE, "version": -1});
    refusal(client, RpcMethod::LibraryImage, &missing).await;

    let no_image = json!({"name": "no name", "workspace": WORKSPACE, "imageOfVersion": 1});
    refusal(client, RpcMethod::LibraryDelete, &no_image).await;
    client.command_with(RpcMethod::LibraryDelete, &asked).await.unwrap();
    let gone = refusal(client, RpcMethod::LibraryDelete, &asked).await;
    assert!(gone.contains("Check the name"), "{gone}");
    assert_eq!(library(client).await.recipes.len(), 1);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_image_is_saved_downloaded_and_deleted() {
    let service = Service::start().await;
    let first = linux(&service, &docker_config("")).await;
    docker(&first, Some(&image(&[("opt/tool", "hello")])));
    let daemon = first.start().await;
    let client = &daemon.client;
    let source = json!({"source": {"runtime": "docker"}, "guest": "linux"});
    let planned: LibrarySavePlanReply = ask(client, RpcMethod::LibrarySavePlan, source).await;
    assert_eq!(
        (planned.can_upload, planned.image.as_str(), planned.secrets.len()),
        (true, "kinhin-ci", 0)
    );
    assert_eq!(planned.content.base, "ubuntu:24.04");
    let saved = done(client, save(&json!({"withImage": true}))).await;
    assert_eq!((&saved.state, &saved.problem), (&MachineJobState::Succeeded, &None));
    let expected = [
        "reading the image kinhin-ci",
        "checking what is in its 1 layer(s)",
        "saved as version 1",
        "uploading",
    ];
    assert_eq!(saved.lines, expected);
    let told = saved.library.unwrap();
    assert_eq!((told.phase, told.version), (Some(LibraryPhase::Uploading), Some(1)));
    assert_eq!(told.done_bytes, told.total_bytes);
    assert!(told.total_bytes.unwrap() > 0);
    daemon.end().await.unwrap();

    let second = linux(&service, NO_IMAGE).await;
    let (images, _) = docker(&second, None);
    let daemon = second.start().await;
    let client = &daemon.client;
    let found = library(client).await;
    assert_eq!(found.recipes[0].image.as_ref().unwrap().platform, "linux/amd64");
    let download = json!({"download": true});
    let plan = plan(client, &download).await;
    assert_eq!(
        (&plan.config, &plan.image_change),
        (&LibraryChange::Replace, &Some(LibraryChange::Add))
    );
    assert_eq!((plan.script.as_ref(), plan.config_text.as_ref()), (None, None));
    assert!(plan.config_file.ends_with("config.yaml"));
    let used = done(client, using(&plan, &download)).await;
    assert_eq!((&used.state, &used.problem), (&MachineJobState::Succeeded, &None));
    assert_eq!(used.library.unwrap().phase, Some(LibraryPhase::Loading));
    assert!(images.image(NAME).is_some());
    let found = library(client).await;
    assert_eq!(found.images[0].state, LibraryRecipeState::Current);
    let again = self::plan(client, &download).await;
    assert_eq!(
        (again.config, again.image_change),
        (LibraryChange::Keep, Some(LibraryChange::Keep))
    );
    images.put(NAME, &image(&[("opt/tool", "mine")]));
    let again = self::plan(client, &download).await;
    assert_eq!(again.image_change, Some(LibraryChange::Replace));

    let asked = json!({"name": "ci", "workspace": WORKSPACE, "imageOfVersion": 1});
    client.command_with(RpcMethod::LibraryDelete, &asked).await.unwrap();
    assert_eq!(service.content("ci"), None);
    let asked = json!({"name": "ci", "workspace": WORKSPACE, "download": true});
    let why = refusal(client, RpcMethod::LibraryUsePlan, &asked).await;
    assert_eq!(
        why,
        "version 1 of 'ci' has no finished image. Build it on this machine instead"
    );
    service.twist(1, 503, &json!({}));
    let why = refusal(client, RpcMethod::LibraryUsePlan, &asked).await;
    assert!(why.contains("503"), "{why}");
    daemon.end().await.unwrap();
}

/// The config of a machine whose image is not from the library yet.
const NO_IMAGE: &str = "docker:\n  image: kinhin-ci\n";

#[tokio::test]
async fn what_must_not_be_saved_is_told_in_parts() {
    let service = Service::start().await;
    let config = docker_config(", provision_script: ~/setup.sh");
    let world = linux(&service, &config).await;
    let home = world.folder.path().join("home");
    std::fs::create_dir_all(&home).unwrap();
    std::fs::write(
        home.join("setup.sh"),
        "export GITHUB_TOKEN=ghp_a8Fk2LmQ9zXc4VbN7wErT1yUi5Op3SdGh6Jk\n",
    )
    .unwrap();
    let (images, _) = docker(&world, None);
    let daemon = world.start().await;
    let client = &daemon.client;
    let source = json!({"source": {"runtime": "docker"}});
    let planned: LibrarySavePlanReply = ask(client, RpcMethod::LibrarySavePlan, source).await;
    assert_eq!(planned.secrets.len(), 1);
    let refused = async |more: Value| {
        let ended = done(client, save(&more)).await;
        assert_eq!(ended.state, MachineJobState::Failed);
        (ended.library.and_then(|told| told.refusal), ended.problem.unwrap())
    };
    let (told, _) = refused(json!({})).await;
    let told = told.unwrap();
    assert_eq!(
        (told.reason, told.findings),
        (LibraryRefusalReason::Secrets, planned.secrets)
    );

    std::fs::write(home.join("setup.sh"), "echo hello\n").unwrap();
    let (told, why) = refused(json!({"withImage": true})).await;
    assert_eq!(told, None);
    assert!(why.contains("there is no image kinhin-ci on this machine"), "{why}");
    images.put(NAME, &image(&[("root/dist.p12", "x")]));
    let (told, _) = refused(json!({"withImage": true})).await;
    let told = told.unwrap();
    assert_eq!(
        (told.reason, &told.findings[..]),
        (
            LibraryRefusalReason::Secrets,
            &["/root/dist.p12: a signing key or certificate (layer 1)".to_owned()][..]
        )
    );
    images.put(NAME, &image(&[("root/MacOSX15.sdk/SDKSettings.json", "{}")]));
    let (told, _) = refused(json!({"withImage": true, "allowSecrets": true})).await;
    assert_eq!(told.unwrap().reason, LibraryRefusalReason::AppleSoftware);
    assert!(!service.take_asked().iter().any(|asked| asked.starts_with("PUT")));

    // The recipe is there after that, and its image is not.
    images.put(NAME, &image(&[("opt/tool", "hello")]));
    service.limit(10);
    let ended = done(client, save(&json!({"withImage": true}))).await;
    let told = ended.library.unwrap();
    assert_eq!(
        (told.version, told.refusal.unwrap().reason),
        (Some(1), LibraryRefusalReason::StorageFull)
    );

    // Somebody else saves, and this machine has not seen it.
    service.put("ci", &recipe("docker", "linux", &json!({})));
    let (told, _) = refused(json!({})).await;
    let told = told.unwrap();
    assert_eq!(
        (told.reason, told.latest_version),
        (LibraryRefusalReason::Conflict, Some(2))
    );
    service.twist(0, 503, &json!({}));
    let (told, _) = refused(json!({"force": true})).await;
    assert_eq!(told, None);
    let forced = done(client, save(&json!({"force": true}))).await;
    assert_eq!(forced.library.unwrap().version, Some(3));
    let new = done(client, save(&json!({"force": true, "name": "new"}))).await;
    assert_eq!(new.library.unwrap().version, Some(1));

    let missing = json!({"source": {"runtime": "tart"}});
    let why = refusal(client, RpcMethod::LibrarySavePlan, &missing).await;
    assert!(why.contains("no Tart image"), "{why}");
    let ended = done(client, save(&json!({"source": {"runtime": "tart"}}))).await;
    assert!(ended.problem.unwrap().contains("no Tart image"));
    // Without a Docker nothing can be read out of it.
    *world.outside.images.lock().unwrap() = None;
    let (_, why) = refused(json!({"withImage": true})).await;
    assert!(!why.is_empty());
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_recipe_is_built_when_it_is_still_the_same() {
    let service = Service::start().await;
    service.put(
        "ci",
        &recipe("docker", "linux", &json!({"provisionScript": "echo hello\n"})),
    );
    let mut world = linux(&service, NO_IMAGE).await;
    // An image gets the runners of the forges that have a token.
    world
        .environment
        .push(("KINHIN_TOKEN_GITEA", "a-stored-token".to_owned()));
    let (_, runner) = docker(&world, None);
    let daemon = world.start().await;
    let client = &daemon.client;
    let named = json!({"localName": "ci"});
    let first = plan(client, &named).await;
    assert_eq!(
        (first.image.as_str(), &first.script),
        ("kinhin-ci", &Some(LibraryChange::Add))
    );
    assert!(first.script_file.as_ref().unwrap().ends_with("ci.sh"));
    // The config changes before the person agrees.
    world.configure(&format!("{START}{NO_IMAGE}# mine\n"));
    let ended = done(client, using(&first, &named)).await;
    assert_eq!(
        ended.library.unwrap().refusal.unwrap().reason,
        LibraryRefusalReason::Changed
    );
    assert!(
        !std::fs::read_to_string(world.file("config.yaml"))
            .unwrap()
            .contains("ci.sh")
    );

    let now = plan(client, &named).await;
    assert_ne!(now.confirmation, first.confirmation);
    let build = json!({"localName": "ci", "build": true});
    let ended = done(client, using(&now, &build)).await;
    assert_eq!((&ended.state, &ended.problem), (&MachineJobState::Succeeded, &None));
    assert_eq!(ended.library.unwrap().phase, Some(LibraryPhase::Building));
    assert_eq!(ended.lines.last().unwrap(), "the image is ready");
    assert!(
        std::fs::read_to_string(world.file("config.yaml"))
            .unwrap()
            .contains("ci.sh")
    );

    // The recipe is there already, and only the image is made again.
    let now = plan(client, &named).await;
    assert_eq!(now.config, LibraryChange::Keep);
    runner.on("commit", [Reply::Hangs]);
    let id = start(client, using(&now, &build)).await;
    until("it builds", async || {
        status(client, json!({"id": id}))
            .await
            .library
            .and_then(|told| told.phase)
            == Some(LibraryPhase::Building)
    })
    .await;
    cancel(client, &id).await;
    assert_eq!(end_of(client, &id).await.state, MachineJobState::Cancelled);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_config_that_is_changed_by_hand_gets_the_text() {
    let service = Service::start().await;
    service.put("ci", &recipe("docker", "linux", &json!({})));
    let config = "docker: {image: ghcr.io/acme/runner}\nruntimes: {default: docker, tart: {enabled: false}}\n";
    let world = linux(&service, config).await;
    let daemon = world.start().await;
    let client = &daemon.client;
    let download = json!({"download": true, "build": true});
    let by_hand = plan(client, &json!({"download": true})).await;
    assert_eq!(
        (&by_hand.config, by_hand.image_change.as_ref()),
        (&LibraryChange::ByHand, None)
    );
    assert!(by_hand.config_text.as_ref().unwrap().contains("kinhin-ci"));
    let ended = done(client, using(&by_hand, &download)).await;
    assert_eq!((ended.state, ended.problem), (MachineJobState::Succeeded, None));
    assert_eq!(ended.lines, ["this machine is ready for the image"]);
    daemon.end().await.unwrap();
}

/// On a Mac, whose recipes make an entry of their own.
#[tokio::test]
async fn a_recipe_for_tart_adds_an_image() {
    let service = Service::start().await;
    service.put("ci", &recipe("tart", "macos", &json!({"labels": ["xcode"]})));
    let world = machine(HostOs::MacOs, &service, "runtimes: {default: tart}\n");
    // Its images are made by a machine that is no Mac, also when this test runs on one.
    docker(&world, None);
    sign_in(&world).await;
    let daemon = world.start().await;
    let client = &daemon.client;
    let now = plan(client, &json!({})).await;
    assert_eq!((&now.config, now.image.as_str()), (&LibraryChange::Add, "ci"));
    // It is set up, and there is no Tart to make the image with.
    let ended = done(client, using(&now, &json!({"build": true}))).await;
    assert_eq!(ended.library.unwrap().phase, Some(LibraryPhase::Building));
    let why = ended.problem.unwrap();
    assert!(why.contains("makes no images for tart"), "{why}");
    let found = library(client).await;
    assert!(found.images.iter().any(|image| image.name == "ci"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_recipe_that_cannot_be_used_says_why() {
    let service = Service::start().await;
    let script = json!({"provisionScript": "echo hello\n"});
    service.put("ci", &recipe("docker", "linux", &script));
    let world = linux(&service, "").await;
    let daemon = world.start().await;
    let client = &daemon.client;
    let asked = |more: &Value| {
        let mut asked = json!({"name": "ci", "workspace": WORKSPACE, "download": false});
        asked.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
        asked
    };
    let missing = asked(&json!({"name": "none"}));
    let why = refusal(client, RpcMethod::LibraryUsePlan, &missing).await;
    assert!(why.contains("Check the name"), "{why}");
    let no_config = refusal(client, RpcMethod::LibraryUsePlan, &asked(&json!({}))).await;
    assert!(no_config.contains("config"), "{no_config}");

    world.configure(&format!("{START}{NO_IMAGE}"));
    let now = plan(client, &json!({})).await;
    *world.outside.images.lock().unwrap() = None;
    let why = refusal(client, RpcMethod::LibraryUsePlan, &asked(&json!({"download": true}))).await;
    assert!(!why.is_empty());

    // The script goes to a folder that cannot be there.
    let recipes = world.file("state/recipes");
    std::fs::create_dir_all(recipes.parent().unwrap()).unwrap();
    std::fs::write(&recipes, "").unwrap();
    let ended = done(client, using(&now, &json!({}))).await;
    assert_eq!((&ended.state, &ended.library), (&MachineJobState::Failed, &None));
    let why = ended.problem.unwrap();
    assert!(why.starts_with("the setup script could not be written"), "{why}");
    std::fs::remove_file(&recipes).unwrap();

    client
        .command_with(RpcMethod::LibraryDelete, &json!({"name": "ci", "workspace": WORKSPACE}))
        .await
        .unwrap();
    let ended = done(client, using(&now, &json!({}))).await;
    assert!(ended.problem.unwrap().contains("Check the name"));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_token_that_cannot_be_read_is_a_problem() {
    let service = Service::start().await;
    let mut world = linux(&service, "").await;
    let daemon = world.start().await;
    let server = ProServer::new(&world.library.server).unwrap();
    let odd = Secret::new("two\nlines".to_owned());
    world.workshop().0.store_recipe_token(&server, odd).await.unwrap();
    assert!(library(&daemon.client).await.problem.is_some());
    daemon.end().await.unwrap();

    // A debug build opens no Keychain, and no other system has one.
    world.environment.clear();
    world.platform = Platform::MacOs;
    let daemon = world.start().await;
    let found = library(&daemon.client).await;
    assert!(found.problem.unwrap().contains("cannot keep tokens"));
    let why = refusal(&daemon.client, RpcMethod::LibrarySignOut, &json!({})).await;
    assert!(why.contains("cannot keep tokens"), "{why}");
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_download_that_stops_changes_nothing() {
    let service = Service::start().await;
    let first = linux(&service, &docker_config("")).await;
    docker(&first, Some(&image(&[("opt/tool", "hello")])));
    let daemon = first.start().await;
    let saved = done(&daemon.client, save(&json!({"withImage": true}))).await;
    assert_eq!(saved.state, MachineJobState::Succeeded);
    daemon.end().await.unwrap();

    let second = linux(&service, NO_IMAGE).await;
    docker(&second, None);
    let daemon = second.start().await;
    let client = &daemon.client;
    let before = std::fs::read_to_string(second.file("config.yaml")).unwrap();
    let download = json!({"download": true});
    let now = plan(client, &download).await;
    // Its layers are gone. What is left of it is JSON.
    let all = service.chunks(|chunks| {
        let all = chunks.clone();
        chunks.retain(|_, bytes| bytes.starts_with(b"{"));
        all
    });
    let ended = done(client, using(&now, &download)).await;
    assert_eq!(ended.state, MachineJobState::Failed);
    assert_eq!(ended.library.unwrap().phase, Some(LibraryPhase::Downloading));
    service.chunks(|chunks| *chunks = all);
    daemon.end().await.unwrap();

    with_docker(&second).on("image", [Reply::Hangs]);
    let daemon = second.start().await;
    let client = &daemon.client;
    let id = start(client, using(&now, &download)).await;
    tokio::time::sleep(Duration::from_millis(50)).await;
    cancel(client, &id).await;
    assert_eq!(end_of(client, &id).await.state, MachineJobState::Cancelled);
    assert_eq!(std::fs::read_to_string(second.file("config.yaml")).unwrap(), before);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn work_with_the_library_can_be_cancelled() {
    let service = Service::start().await;
    let world = linux(&service, &docker_config("")).await;
    with_docker(&world).on("image", [Reply::Hangs]);
    world.outside.images.lock().unwrap().as_mut().unwrap().facts.os = HostOs::Linux;
    let daemon = world.start().await;
    let client = &daemon.client;
    let id = start(client, save(&json!({"withImage": true}))).await;
    tokio::time::sleep(Duration::from_millis(50)).await;
    cancel(client, &id).await;
    assert_eq!(end_of(client, &id).await.state, MachineJobState::Cancelled);
    daemon.end().await.unwrap();
}

/// What the tests say somebody else wrote is what this version reads.
#[test]
fn the_recipes_of_these_tests_are_real() {
    let text = recipe("docker", "linux", &json!({}));
    let read = RecipeDocument::read(&text, &service::hash(text.as_bytes()));
    assert!(read.is_ok(), "{read:?}");
}
