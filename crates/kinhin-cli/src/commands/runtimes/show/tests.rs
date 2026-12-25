use kinhin_config::{Config, Facts, Machine, load};
use kinhin_core::host;
use kinhin_domain::{HostFacts, HostOs, InstanceNaming};
use serde_json::json;

use super::*;

/// The config of a computer with `os`.
pub(in crate::commands) fn config(os: HostOs, text: &str) -> Config {
    let facts = Facts {
        host: HostFacts { os, ..host::facts() },
        naming: &InstanceNaming::default(),
        home: "/home/me",
        support_directory: "/home/me/kinhin",
        time_zone: "UTC",
        probe: &Machine,
    };
    load(text, &facts).unwrap().config
}

fn place(runtime: RuntimeId, cap: Option<i64>) -> RuntimePlace {
    RuntimePlace {
        runtime,
        labels: vec!["self-hosted".to_owned(), runtime.as_str().to_owned()],
        cap,
    }
}

fn mac() -> RuntimesOverview {
    let text = "\
accounts:
  - {name: tea, forge: gitea, scope: acme/tea, instance: 'https://git.example.com'}
  - {name: hub, forge: github, scope: acme/api}
docker: {image: b, cpus: 3, memory_gb: 4}
runtimes:
  default: tart
  budget: {docker: 0.27}
  routes:
    - {pattern: owner/repo, runtime: tart}
    - {pattern: owner/repo@Build, runtime: host, consent: true}
";
    let missing = RuntimeHealth::Missing {
        tool: "tart".to_owned(),
        fix: "brew install tart".to_owned(),
    };
    RuntimesOverview {
        config: config(HostOs::MacOs, text),
        places: vec![
            place(RuntimeId::Docker, Some(2)),
            place(RuntimeId::Host, None),
            place(RuntimeId::Tart, Some(1)),
        ],
        default: RuntimeId::Tart,
        health: BTreeMap::from([
            (RuntimeId::Docker, RuntimeHealth::Ready),
            (RuntimeId::AppleContainer, RuntimeHealth::Broken("it sleeps".to_owned())),
            (RuntimeId::Host, RuntimeHealth::Ready),
            (RuntimeId::Tart, missing),
        ]),
    }
}

/// `scripts/golden/expected/runtimes.txt`, for a Mac with more of it.
#[test]
fn every_runtime_has_its_share_and_its_health() {
    let expected = format!(
        "\
kinhin runtimes — scope: acme/api (routed fleet)

Pools & capacity
  {docker} — cap 2 · 27% of budget
    labels: self-hosted, docker
    health: ✓ ready
  {host} — cap n/a
    labels: self-hosted, host
    health: ✓ ready
  {tart} — cap 1 · default
    labels: self-hosted, tart
    health: ⚠︎ tart: not installed — brew install tart

Budget
  docker           █████░░░░░░░░░░░░░░░ 27%
  host             ░░░░░░░░░░░░░░░░░░░░ 0%
  tart             ██████████████░░░░░░ 73% (default, remainder)

Routes
  owner/repo                               → tart  [repo]
  owner/repo@Build                         → host  [workflow]

Unmatched jobs → tart",
        docker = title(RuntimeId::Docker),
        host = title(RuntimeId::Host),
        tart = title(RuntimeId::Tart),
    );
    assert_eq!(text(&mac()), expected);
}

#[test]
fn a_script_sees_what_is_there_and_what_is_not() {
    let found = serde_json::to_value(document(&mac())).unwrap();
    let expected = json!({
        "availability": {"appleContainer": "broken:it sleeps", "docker": "ready", "tart": "missing:tart"},
        "defaultRuntime": "tart",
        "pools": [
            {"budgetPercent": 27.0, "cap": 2, "health": "ready", "labels": ["self-hosted", "docker"],
             "runtime": "docker"},
            {"health": "ready", "labels": ["self-hosted", "host"], "runtime": "host"},
            {"cap": 1, "health": "missing:tart", "healthNote": "tart: not installed — brew install tart",
             "labels": ["self-hosted", "tart"], "runtime": "tart"},
        ],
        "repo": "acme/api",
        "routes": [
            {"isWorkflow": false, "pattern": "owner/repo", "runtime": "tart"},
            {"isWorkflow": true, "pattern": "owner/repo@Build", "runtime": "host"},
        ],
        "routingConfigured": true,
    });
    assert_eq!(found, expected);
}

#[test]
fn a_tart_that_did_not_answer_says_so() {
    let mut found = mac();
    let slow = RuntimeHealth::TimedOut("it is slow".to_owned());
    found.health.insert(RuntimeId::Tart, slow);
    let shown = text(&found);
    assert!(shown.contains("health: ⚠︎ it is slow"), "{shown}");
    let found = serde_json::to_value(document(&found)).unwrap();
    assert_eq!(found["availability"]["tart"], "broken:it is slow");
}

/// The first answers of `scripts/golden/expected/runtimes.txt`, word for word.
#[test]
fn a_single_pool_is_shown_as_swift_does() {
    let labels = ["self-hosted", "macos", "arm64"];
    let found = RuntimesOverview {
        config: config(HostOs::MacOs, "vm: {cpu: 1, memory_gb: 2}\n"),
        places: vec![RuntimePlace {
            runtime: RuntimeId::Tart,
            labels: labels.map(str::to_owned).to_vec(),
            cap: Some(1),
        }],
        default: RuntimeId::Tart,
        health: BTreeMap::new(),
    };
    let golden = include_str!("../../../../../../scripts/golden/expected/runtimes.txt").replace("\r\n", "\n");
    let mut answers = golden.split("--- stdout\n").skip(1);
    let mut answer = || answers.next().unwrap().split("\n\n$ ").next().unwrap();
    assert_eq!(text(&found), answer());
    let document = serde_json::to_string_pretty(&document(&found)).unwrap();
    assert_eq!(document, answer());
}

/// `RuntimesBudgetBarTests` and `RuntimesPoolTitleTests`
#[test]
fn a_share_is_a_bar_and_a_runtime_has_a_title() {
    let full = "█".repeat(20);
    let empty = "░".repeat(20);
    for (share, expected) in [
        (0.0, format!("{empty} 0%")),
        (-0.5, format!("{empty} 0%")),
        (1.7, format!("{full} 100%")),
        (0.05, format!("█{} 5%", "░".repeat(19))),
    ] {
        assert_eq!(bar(share), expected);
    }
    let titles: std::collections::BTreeSet<_> = RuntimeId::ALL.iter().copied().map(title).collect();
    assert_eq!(titles.len(), RuntimeId::ALL.len());
    assert!(title(RuntimeId::Host).contains(host::OS.noun()));
}

#[test]
fn a_runtime_that_is_not_ready_says_what_to_do() {
    let missing = RuntimeHealth::Missing {
        tool: "docker".to_owned(),
        fix: "install it".to_owned(),
    };
    assert_eq!(note(&missing).as_deref(), Some("docker: not installed — install it"));
    assert_eq!(state(&missing), "missing:docker");
    assert_eq!(note(&RuntimeHealth::Broken("why".to_owned())).as_deref(), Some("why"));
    assert_eq!(note(&RuntimeHealth::Ready), None);
}
