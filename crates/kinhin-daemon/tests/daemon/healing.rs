//! Healing over the RPC, and the setup checks it looks at. `Tests/Contract/healing.test.mjs` and the setup checks of
//! `FleetEngineHealingTests`.

use kinhin_daemon::{ImageFound, host_agents};
use kinhin_domain::RuntimeHealth;
use kinhin_fleet::healing::Signal;
use kinhin_runtimes::HostAgent;
use kinhin_schema::rpc::{HealingEvent, HealingEventOutcome, HealingEventRequest, RpcMethod};

use crate::calls::refusal;
use crate::world::{CONFIG, Running, World, until};

const HOST_ROUTE: &str = "runtimes: {routes: [{pattern: acme/api, runtime: host, consent: true, isolation: none}], ";

/// Some jobs run on the machine itself.
fn with_host() -> World {
    let world = World::empty();
    world.configure(&CONFIG.replace("runtimes: {", HOST_ROUTE));
    world
}

/// What healing finds wrong with the setup.
async fn problems(world: &World) -> Vec<Signal> {
    let (workshop, _writer) = world.workshop();
    let built = workshop.engine().await.unwrap();
    built.parts.healing.repairs.setup_problems().await
}

async fn event(daemon: &Running, outcome: HealingEventOutcome) -> HealingEvent {
    let events = async || daemon.client.healing_status().await.unwrap().events;
    let is_it = |event: &HealingEvent| event.outcome == outcome;
    until(outcome.as_str(), async || events().await.iter().any(is_it)).await;
    events().await.into_iter().find(is_it).unwrap()
}

#[tokio::test]
async fn a_repair_waits_for_approval_and_is_carried_out() {
    let world = with_host();
    *world.outside.agent_problem.lock().unwrap() = Some("no network");
    let daemon = world.start().await;
    let pending = event(&daemon, HealingEventOutcome::Pending).await;
    assert_eq!(pending.signal.subject.as_deref(), Some("host-agent"));
    let alert = |status: &kinhin_schema::rpc::FleetStatus| {
        let alerts = status.alerts.iter().flatten();
        let texts: Vec<_> = alerts
            .filter(|alert| alert.source == "healing")
            .map(|alert| alert.message.clone())
            .collect();
        texts
    };
    let status = daemon
        .until_status("an alert", |status| !alert(status).is_empty())
        .await;
    assert_eq!(alert(&status), ["1 fix(es) need approval — run `kinhin heal`"]);
    assert_eq!(status.healing.unwrap().events[0].id, pending.id);

    daemon.client.healing_decide(&pending.id, true).await.unwrap();
    let failed = event(&daemon, HealingEventOutcome::Failed).await;
    assert_eq!(failed.detail, "no network");

    let pending = event(&daemon, HealingEventOutcome::Pending).await;
    daemon.client.healing_decide(&pending.id, true).await.unwrap();
    let done = event(&daemon, HealingEventOutcome::Succeeded).await;
    assert_eq!(done.detail, "installed gitea-runner 9.9.9");
    daemon.until_status("no alert", |status| alert(status).is_empty()).await;

    for method in [RpcMethod::HealingApprove, RpcMethod::HealingDismiss] {
        let request = HealingEventRequest { id: done.id.clone() };
        let expected = format!("healing event {} is succeeded, not waiting on you", done.id);
        assert_eq!(refusal(&daemon.client, method, &request).await, expected);
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_event_is_dismissed_once() {
    let world = with_host();
    let daemon = world.start().await;
    let pending = event(&daemon, HealingEventOutcome::Pending).await;
    daemon.client.healing_decide(&pending.id, false).await.unwrap();
    let dismissed = event(&daemon, HealingEventOutcome::Dismissed).await;
    assert_eq!(dismissed.id, pending.id);
    assert!(daemon.client.healing_decide(&pending.id, false).await.is_err());
    assert_eq!(*world.outside.agent.lock().unwrap(), Ok(false));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn there_is_no_healing_without_a_fleet() {
    let world = World::empty();
    let daemon = world.start().await;
    let nobody = HealingEventRequest { id: "h-1".to_owned() };
    for method in [
        RpcMethod::HealingStatus,
        RpcMethod::HealingApprove,
        RpcMethod::HealingDismiss,
    ] {
        let why = refusal(&daemon.client, method, &nobody).await;
        assert!(why.starts_with("the daemon has no fleet yet: "), "{why}");
    }
    daemon.end().await.unwrap();
}

/// `FleetEngine.setupSignals`: only what the fleet uses and what has a fix.
#[tokio::test]
async fn the_setup_is_checked_as_far_as_the_fleet_needs_it() {
    let world = World::new();
    assert_eq!(problems(&world).await, []);

    let missing = RuntimeHealth::Missing {
        tool: "docker".to_owned(),
        fix: "install it".to_owned(),
    };
    for (health, image, expected) in [
        (missing, None, Some(("docker-cli", "install_docker", "Docker: "))),
        // Only its user can start it.
        (RuntimeHealth::Broken("not running".to_owned()), None, None),
        (
            RuntimeHealth::Ready,
            Some(ImageFound::No),
            Some(("docker-image", "prepare_docker_image", "Docker image prepared: ")),
        ),
    ] {
        {
            let mut docker = world.outside.docker.lock().unwrap();
            (docker.health, docker.image) = (Some(health), image);
        }
        let found = problems(&world).await;
        assert_eq!(found.len(), usize::from(expected.is_some()), "{found:?}");
        for (signal, (check, action, detail)) in found.iter().zip(expected) {
            assert_eq!(signal.subject.as_deref(), Some(check));
            assert_eq!(signal.setup_action.as_deref(), Some(action));
            assert!(signal.detail.starts_with(detail), "{}", signal.detail);
        }
    }

    let world = with_host();
    let found = problems(&world).await;
    let detail = "Host runner agent: the runner agent isn't installed (host routes run directly on this machine)";
    assert_eq!(found[0].detail, detail);
    for agent in [Ok(true), Err("the disk is broken".to_owned())] {
        *world.outside.agent.lock().unwrap() = agent;
        assert_eq!(problems(&world).await, []);
    }
}

/// Only those that jobs of this machine can need.
#[test]
fn each_forge_has_its_own_agent() {
    assert_eq!(host_agents(None), [HostAgent::Gitea]);
    let world = World::empty();
    let (workshop, _writer) = world.workshop();
    let account = |name: &str, forge: &str| format!("{{name: {name}, forge: {forge}, scope: acme/web}}");
    let (hub, second, lab) = (
        account("hub", "github"),
        account("two", "github"),
        account("lab", "gitlab"),
    );
    let kite = "{name: kite, forge: buildkite, scope: acme/ci}";
    for (accounts, expected) in [
        (
            format!("{hub}, {second}, {lab}"),
            vec![HostAgent::GitHub, HostAgent::GitLab],
        ),
        (lab.clone(), vec![HostAgent::GitLab]),
        (kite.to_owned(), vec![HostAgent::Gitea]),
        (
            "{name: bucket, forge: bitbucket, scope: acme/web}".to_owned(),
            vec![HostAgent::Bitbucket],
        ),
        (
            format!("{hub}, {{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}}"),
            vec![HostAgent::Gitea, HostAgent::GitHub],
        ),
    ] {
        let rest = CONFIG.split_once('\n').unwrap().1;
        world.configure(&format!("accounts: [{accounts}]\n{rest}"));
        assert_eq!(host_agents(workshop.outline().as_ref()), expected, "{accounts}");
    }
}

/// Jobs may run on the one that is there.
#[tokio::test]
async fn an_agent_is_never_replaced() {
    let world = with_host();
    let (workshop, _writer) = world.workshop();
    let repairs = workshop.engine().await.unwrap().parts.healing.repairs;
    *world.outside.agent.lock().unwrap() = Ok(true);
    let answer = repairs.install_host_agent().await.unwrap();
    assert_eq!(
        answer,
        "the host runner agent is installed already; nothing was changed"
    );
    *world.outside.agent.lock().unwrap() = Err("the disk is broken".to_owned());
    assert_eq!(repairs.install_host_agent().await.unwrap_err(), "the disk is broken");
}

#[tokio::test]
async fn a_model_is_asked_when_the_config_names_one() {
    let ollama = "ai: ollama, ollama: {model: small}";
    for (healing, expected) in [
        ("{}".to_owned(), None),
        ("{ai: 'off'}".to_owned(), None),
        (format!("{{{ollama}}}"), Some("ollama:small")),
        (format!("{{enabled: false, {ollama}}}"), None),
    ] {
        let world = World::empty();
        world.configure(&format!("{CONFIG}healing: {healing}\n"));
        let (workshop, _writer) = world.workshop();
        let advisor = workshop.engine().await.unwrap().parts.healing.advisor;
        assert_eq!(advisor.as_ref().map(|advisor| advisor.name()), expected, "{healing}");
    }
}
