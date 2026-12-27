//! What keeps jobs and tasks apart: the doctor's sections about it, and `isolation_status`.

use std::path::PathBuf;

use kinhin_core::host;
use kinhin_core::paths::Platform;
use kinhin_daemon::Client;
use kinhin_domain::HostOs;
use kinhin_schema::rpc::{DoctorReply, IsolationStatusReply, RpcMethod};

use crate::world::{CONFIG, World, ask};

const PRIVATE: &str = "accounts: [{name: near, forge: gitea, scope: acme/api, instance: 'https://10.0.0.7'}]\n";

async fn doctor(client: &Client) -> DoctorReply {
    ask(client, RpcMethod::Doctor).await
}

/// The reason that `task` is blocked for, or nothing.
fn blocked(found: &DoctorReply, task: &str) -> String {
    let mut tasks = found.blocked_tasks.iter();
    let task = tasks.find(|blocked| blocked.name == task);
    task.map(|blocked| blocked.problem.clone()).unwrap_or_default()
}

/// `CONFIG` with `tasks`, and a Docker that is installed.
fn world_with(tasks: &str) -> World {
    let world = World::new();
    world.configure(&format!("{CONFIG}tasks: [{tasks}]\n"));
    world.outside.programs.lock().unwrap().docker = Some(PathBuf::from("/usr/bin/docker"));
    world
}

#[tokio::test]
async fn the_doctor_names_every_task_that_cannot_run() {
    let mut world = world_with(
        "{name: box, run: ls, isolation: shared, runtime: docker}, \
         {name: secret, run: ls, isolation: shared, runtime: docker, secrets: {TOKEN: {keychain: deploy}}}, \
         {name: near, run: ls, isolation: shared}",
    );
    let daemon = world.start().await;
    let found = doctor(&daemon.client).await;
    assert_eq!(blocked(&found, "box"), "");
    assert!(blocked(&found, "secret").contains("secrets not stored: TOKEN (deploy)"));
    // Nothing of the sandbox is on the search path of this daemon.
    assert!(blocked(&found, "near").contains("sandbox"));
    assert!(!found.ready);
    let sandbox = found.sandbox.unwrap();
    assert!(sandbox.required && !sandbox.ok);

    world.outside.programs.lock().unwrap().docker = None;
    assert!(blocked(&doctor(&daemon.client).await, "box").contains("Docker is not installed"));
    daemon.end().await.unwrap();

    world
        .environment
        .push(("KINHIN_TOKEN_TASK_DEPLOY", "a-value".to_owned()));
    let (workshop, _writer) = world.workshop();
    world.outside.programs.lock().unwrap().docker = Some(PathBuf::from("/usr/bin/docker"));
    assert_eq!(blocked(&workshop.doctor(false).await.unwrap(), "secret"), "");

    world.platform = Platform::MacOs;
    world.environment.clear();
    let (workshop, _writer) = world.workshop();
    let found = workshop.doctor(false).await.unwrap();
    // A store that cannot be opened is not an empty one.
    assert!(blocked(&found, "secret").contains("TOKEN (deploy): "));
}

#[tokio::test]
async fn the_doctor_looks_at_the_runners_on_this_machine() {
    let world = World::new();
    let route = "routes: [{pattern: acme/api, runtime: host, consent: true}], tart: {enabled: false}";
    world.configure(&CONFIG.replace("tart: {enabled: false}", route));
    let daemon = world.start().await;
    let found = doctor(&daemon.client).await;
    assert_eq!(found.host_runtime.unwrap().state, "missing");
    let sandbox = found.sandbox.unwrap();
    assert_eq!((sandbox.required, sandbox.host_would_block.len()), (false, 5));
    *world.outside.agent.lock().unwrap() = Ok(true);
    assert!(doctor(&daemon.client).await.host_runtime.unwrap().ok);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_account_that_strict_refuses_is_named() {
    let world = World::new();
    let rest = CONFIG.split_once('\n').unwrap().1;
    world.configure(&format!(
        "{PRIVATE}{}",
        rest.replace("isolation: shared", "isolation: strict")
    ));
    let daemon = world.start().await;
    let security = doctor(&daemon.client).await.security.unwrap();
    assert!(!security.ok);
    assert_eq!(security.refused_accounts, ["near"]);
    let status: IsolationStatusReply = ask(&daemon.client, RpcMethod::IsolationStatus).await;
    assert_eq!(status.refused_accounts, ["near"]);
    let refusals = status.account_refusals.unwrap();
    assert_eq!(refusals[0].name, "near");
    // Without Linux it is no matter where the server is: every account shares one virtual machine.
    assert!(!refusals[0].reason.is_empty());
    daemon.end().await.unwrap();
}

/// What the jobs of several runners share, as the app shows it.
#[tokio::test]
async fn the_doctor_says_what_runners_share() {
    let world = World::new();
    let rest = CONFIG.split_once('\n').unwrap().1;
    let accounts = "accounts: [{name: team, forge: bitbucket, scope: acme/api}]";
    let shared = async |more: &str| {
        world.configure(&format!("{accounts}\n{rest}{more}"));
        let security = world.workshop().0.doctor(false).await.unwrap().security.unwrap();
        let is_writable = security.shared_cache_writable.unwrap();
        let exposed = security.isolation.shared_guests_without_runner_users.unwrap();
        (is_writable, exposed, security.warnings.len())
    };
    let (is_writable, exposed, usual) = shared("").await;
    assert_eq!((is_writable, exposed), (false, Vec::new()));
    let more = "runners_per_vm: 2\nprojects: [{pattern: acme/api, share_cache: true, isolation: none}]\n";
    let (is_writable, exposed, warnings) = shared(more).await;
    assert_eq!((is_writable, exposed), (true, vec!["team".to_owned()]));
    // The third is that this project has no isolation.
    assert_eq!(warnings, usual + 3);
}

/// Only looks, also on a Mac that has them.
#[cfg(unix)]
#[tokio::test]
async fn only_a_mac_has_users_for_tasks() {
    let (workshop, _writer) = World::empty().workshop();
    assert_eq!(workshop.users_status(HostOs::Linux, true).await, None);
    assert_eq!(workshop.users_problem(HostOs::Linux).await, None);
    let users = workshop.users_status(HostOs::MacOs, false).await.unwrap();
    assert_eq!(users.per_task_users, None);
    assert!(users.ok || workshop.users_problem(HostOs::MacOs).await.is_some());
}

/// It is about the machine, so it needs no config.
#[tokio::test]
async fn the_sandbox_is_described_without_a_config() {
    let world = World::empty();
    let daemon = world.start().await;
    let status: IsolationStatusReply = ask(&daemon.client, RpcMethod::IsolationStatus).await;
    assert_eq!(status.refused_accounts, [""; 0]);
    assert_eq!(status.users.is_some(), host::OS == HostOs::MacOs);
    assert_eq!(status.account_refusals, None, "nobody knows which accounts there are");
    let engine = status.engine.unwrap();
    assert!(engine.iter().any(|check| !check.ok));
    let programs = ["node", "ripgrep", "srt", "bubblewrap", "socat", "seccomp"];
    let lacks_a_program = engine
        .iter()
        .any(|check| !check.ok && programs.contains(&check.name.as_str()));
    assert_eq!(status.engine_install_command.is_some(), lacks_a_program, "{engine:?}");
    assert_eq!(status.profiles.is_some(), host::OS != HostOs::Windows);
    let profiles = status.profiles.unwrap_or_default();
    let names: Vec<_> = profiles.iter().map(|profile| profile.name.as_str()).collect();
    let (profiles, has_gvisor): (&[&str], _) = match host::OS {
        HostOs::MacOs => (&["generic", "node", "xcode"], None),
        HostOs::Linux => (&["generic", "node"], Some(true)),
        HostOs::Windows => (&[], None),
    };
    assert_eq!((names.as_slice(), status.gvisor_installed), (profiles, has_gvisor));
    daemon.end().await.unwrap();
}
