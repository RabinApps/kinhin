//! `kinhin workflow route`, on whatever system the tests run. What a Mac can do besides is tested beside the command, and
//! what an edit leaves alone in `kinhin-features`. `WorkflowRouteCommandTests.swift` and
//! `scripts/golden/expected/workflow-route.txt`

use std::fs;

use kinhin_core::host;
use kinhin_domain::HostOs;
use serde_json::json;

use crate::world::{Script, World};

const WORKFLOW: &str = "name: CI # mine
on: [push]
jobs:
  build:
    runs-on: ubuntu-latest # GitHub's
    steps: [{run: echo hi}]
  test:
    runs-on: [self-hosted, macos]
    steps: [{run: echo test}]
";

const CONFIG: &str = "\
# mine
labels: [self-hosted, big]
accounts: [{name: hub, forge: github, scope: acme/api}]
docker: {image: runner, cpus: 1, memory_gb: 1, max_slots: 1, platform: linux/amd64}
";

const SECTION: &str = "runtimes: {default: docker, tart: {enabled: false}}\n";

/// A machine with this config, and with the workflow in the current folder.
fn world(config: &str, workflow: &str) -> World {
    let world = World::new();
    world.write("config.yaml", config);
    fs::create_dir_all(world.folder.path().join(".github/workflows")).unwrap();
    // Not the folder itself: that has the config, which no workflow could be in.
    fs::write(world.folder.path().join(".github/workflows/ci.yml"), workflow).unwrap();
    world
}

fn workflow(world: &World) -> String {
    fs::read_to_string(world.folder.path().join(".github/workflows/ci.yml")).unwrap()
}

fn config(world: &World) -> String {
    fs::read_to_string(world.support().join("config.yaml")).unwrap()
}

/// `WORKFLOW` with jobs that ask for Docker.
fn routed() -> String {
    WORKFLOW
        .replace("ubuntu-latest", "[self-hosted, big, kinhin-docker, x64]")
        .replace("[self-hosted, macos]", "[self-hosted, kinhin-docker]")
}

const FILE: &str = ".github/workflows/ci.yml";

/// `testRouteToContainerEditsLabelsAndNeedsNoRoute`
#[tokio::test]
async fn the_labels_alone_lead_to_a_runtime_that_has_one() {
    let mut world = world(&format!("{CONFIG}{SECTION}"), WORKFLOW);
    let script = Script::new(&[]);
    world.daemon = Some(script.clone());
    let done = world.run(&["workflow", "route", FILE, "docker"]).await;
    assert_eq!((done.code, done.stderr.as_str()), (0, ""));
    let text = "routed ci.yml → docker\n\nedits:\n  job build: ubuntu-latest → self-hosted, big, kinhin-docker, x64\n  job \
                test: self-hosted, macos → self-hosted, kinhin-docker\n\nedited ci.yml; run `git diff -- ";
    assert!(done.stdout.starts_with(text), "{}", done.stdout);
    assert!(done.stdout.ends_with("` to review\n"), "{}", done.stdout);
    assert_eq!(workflow(&world), routed());
    assert_eq!(
        (config(&world), script.calls().len()),
        (format!("{CONFIG}{SECTION}"), 0)
    );
    // By its name, before or after the runtime. There is nothing left to do.
    let again = world.run(&["workflow", "route", "docker", "ci", "--json"]).await.json();
    let labels = json!(["self-hosted", "kinhin-docker"]);
    let unchanged = json!({"id": "test", "before": labels, "after": labels, "wrote": false});
    assert_eq!(
        (&again["jobs"][1], &again["route"]),
        (&unchanged, &json!({"action": "unchanged"}))
    );
    let quiet = world.run(&["workflow", "route", "CI", "docker", "--job", "test"]).await;
    let line = "\n  job test: self-hosted, kinhin-docker (unchanged) self-hosted, kinhin-docker\n";
    assert!(quiet.stdout.contains(line), "{}", quiet.stdout);
}

/// `testExpressionJobIsRefusedAndRouteCarriesIt`, for the machine itself, which every system can use.
#[tokio::test]
async fn a_route_carries_what_labels_do_not() {
    let hostile = WORKFLOW.replace("[self-hosted, macos]", "\"${{ a }}\\n  job fake: b\"");
    let mut world = world(CONFIG, &hostile);
    let script = Script::new(&[]);
    world.daemon = Some(script.clone());
    let words = ["workflow", "route", FILE, "host", "--consent"];
    let planned = world.run(&[&words[..], &["--dry-run", "--job", "test"]].concat()).await;
    let reason = "cannot edit job 'test': its runs-on: is '${{ a }}   job fake: b'; route it with `kinhin runtimes route \
                  add` or edit the workflow by hand";
    let text = format!(
        "[dry-run] would edit ci.yml → host\n  job test: SKIPPED — {reason}\n\n[dry-run] would add config route: \
         acme/api@CI → host\n  note: a route is about every job of the workflow\n\ndiff of planned runs-on: \
         edits:\n{hostile}\n"
    );
    assert_eq!(
        (planned.code, planned.stdout.as_str(), planned.stderr.as_str()),
        (0, text.as_str(), "")
    );
    let document = world.run(&[&words[..], &["--dry-run", "--json"]].concat()).await.json();
    let edited = hostile.replace("ubuntu-latest", "[self-hosted, big, kinhin-host]");
    let runs_on = "${{ a }}\n  job fake: b";
    let expected = json!({
        "dryRun": true,
        "file": "ci.yml",
        "workflow": "CI",
        "runtime": "host",
        "jobs": [
            {"id": "build", "before": ["ubuntu-latest"], "after": ["self-hosted", "big", "kinhin-host"], "wrote": false},
            {"id": "test", "before": runs_on, "after": runs_on, "wrote": false, "reason": "cannot edit"},
        ],
        "route": {"action": "added", "pattern": "acme/api@CI", "runtime": "host"},
        "diff": edited,
    });
    assert_eq!(document, expected);
    assert_eq!((workflow(&world), config(&world)), (hostile.clone(), CONFIG.to_owned()));
    assert_eq!(script.calls().len(), 0);

    let done = world.run(&words).await;
    assert_eq!((done.code, done.stderr.as_str()), (0, ""));
    assert!(
        done.stdout
            .contains("\n\nroute: added acme/api@CI → host\n\nedited ci.yml; "),
        "{}",
        done.stdout
    );
    assert!(
        done.stdout.ends_with("  daemon notified — routing reloaded\n"),
        "{}",
        done.stdout
    );
    assert_eq!(
        (workflow(&world), script.calls()),
        (edited, vec!["reload_config".to_owned()])
    );
    let config = config(&world);
    assert!(config.starts_with(CONFIG), "{config}");
    assert!(
        config.contains("acme/api@CI\"\n      runtime: host\n      consent: true\n"),
        "{config}"
    );
    // Only a Mac does without the section, and then the jobs of others stay where they are.
    assert_eq!(config.contains("default: docker"), host::OS == HostOs::MacOs);
    // It is there now.
    let again = world.run(&[&words[..], &["--json"]].concat()).await.json();
    assert_eq!(again["route"], json!({"action": "unchanged"}));
}

#[tokio::test]
async fn a_route_that_leads_elsewhere_is_replaced() {
    let routes = "runtimes:
  default: docker
  tart: {enabled: false}
  routes:
    - {pattern: acme/API@ci, runtime: host, consent: true, isolation: none} # old
";
    let mut world = world(&format!("{CONFIG}{routes}"), WORKFLOW);
    let refusal = Script::new(&[("reload_config", Err("no"))]);
    world.daemon = Some(refusal);
    let words = ["workflow", "route", FILE, "docker"];
    let planned = world.run(&[&words[..], &["--dry-run"]].concat()).await.stdout;
    assert!(
        planned.contains("\n[dry-run] would replace config route: acme/API@ci → docker\n"),
        "{planned}"
    );
    let done = world.run(&words).await;
    assert_eq!((done.code, done.stderr.as_str()), (0, ""));
    assert!(
        done.stdout.contains("\nroute: replaced acme/API@ci → docker\n"),
        "{}",
        done.stdout
    );
    let warning = "  warning: daemon did not accept the reload — no\n";
    assert!(done.stdout.ends_with(warning), "{}", done.stdout);
    let changed = config(&world);
    assert!(
        changed.contains("{pattern: acme/API@ci, runtime: docker} # old"),
        "{changed}"
    );
    // Standard output has only the document.
    let back = world
        .run(&["workflow", "route", FILE, "host", "--consent", "--json"])
        .await;
    assert_eq!(back.stderr, "warning: daemon did not accept the reload — no\n");
    let document: serde_json::Value = serde_json::from_str(&back.stdout).unwrap();
    let route = json!({"action": "replaced", "previous": "acme/API@ci", "runtime": "host"});
    assert_eq!(document["route"], route);
    world.daemon = Some(Script::new(&[]));
    assert_eq!(
        world.run(&[&words[..], &["--json"]].concat()).await.json()["runtime"],
        "docker"
    );
}

/// `testParseRejectsBadCommandLines` and `testHostRequiresConsentAndConsentIsHostOnly`
#[tokio::test]
async fn a_command_line_that_makes_no_sense_is_refused_first() {
    let mut world = World::new();
    let runtimes = "expected one of: tart, appleContainer, docker, hyperV, host";
    let risk = format!(
        "host routes run repo code directly on your {}, unisolated",
        host::OS.noun()
    );
    for (words, why) in [
        ("", format!("missing target runtime — {runtimes}")),
        ("ci.yml", format!("missing target runtime after 'ci.yml' — {runtimes}")),
        (
            "docker host x",
            format!("missing target runtime after 'x' — {runtimes}"),
        ),
        ("ci.yml docker extra", "unexpected: extra".to_owned()),
        ("ci.yml a b docker", "unexpected: a, b".to_owned()),
        (
            "docker",
            "no workflow file given — pass a path or a workflow name; run `kinhin workflow test --list` to see names"
                .to_owned(),
        ),
        (
            "ci.yml host",
            format!("{risk}. Review the risk, then re-run with --consent"),
        ),
        (
            "ci.yml docker --consent",
            "--consent applies to host routes only".to_owned(),
        ),
        (
            "ci.yml docker --pool x",
            "--pool names a container.pools: entry: it applies to appleContainer only".to_owned(),
        ),
    ] {
        let words: Vec<_> = ["workflow", "route"]
            .into_iter()
            .chain(words.split_whitespace())
            .collect();
        let refused = world.run(&words).await;
        assert_eq!((refused.code, refused.stdout.as_str()), (2, ""));
        assert_eq!(refused.stderr, format!("kinhin: {why}\n"));
    }
    let json = world.run(&["workflow", "route", "--json"]).await.json();
    assert_eq!(json["code"], 2);
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    assert_ne!(world.run(&["workflow", "route", "CI", "docker"]).await.code, 0);
}

#[tokio::test]
async fn a_route_to_vms_that_are_not_there_says_how_to_get_them() {
    let world = world(CONFIG, WORKFLOW);
    let why = match host::OS {
        HostOs::Windows => "add a hyperv: section with an image",
        HostOs::Linux | HostOs::MacOs => "it needs a Windows PC",
    };
    let refused = world.run(&["workflow", "route", "CI", "hyperV"]).await;
    let begin = format!("kinhin: target runtime 'hyperV' has no configured pool — {why}");
    assert!(refused.code == 2 && refused.stderr.starts_with(&begin), "{refused:?}");
}

/// `testMissingConfigExitsWithTheSetupCommand`, `testUnconfiguredPoolIsRefusedWithSetupHint` and
/// `testLabelTargetingIncompatibleForgeIsRefused`
#[tokio::test]
async fn what_cannot_be_routed_is_refused_and_nothing_changes() {
    let world = world(CONFIG, WORKFLOW);
    let at = |path: &str| {
        path.split('/')
            .fold(world.folder.path().to_owned(), |folder, part| folder.join(part))
    };
    let accounts = "accounts: [{name: hub, forge: github, scope: acme/api}]\n";
    let gitlab = CONFIG.replace("forge: github, scope: acme/api", "forge: gitlab, scope: acme/api");
    let hint = match host::OS {
        HostOs::MacOs => "add a container: section and prepare it: kinhin image prepare --container",
        HostOs::Linux | HostOs::Windows => "it needs a Mac. Here jobs run in docker",
    };
    let hint = format!("{hint}; see docs/runtimes.md#choosing-a-linux-runtime");
    for (config, words, code, why) in [
        (
            CONFIG,
            "CI appleContainer",
            2,
            format!("target runtime 'appleContainer' has no configured pool — {hint}"),
        ),
        (
            CONFIG,
            "nosuch docker",
            2,
            format!("no workflow named 'nosuch' in {}", at(".github/workflows").display()),
        ),
        (CONFIG, "no.yml docker", 2, format!("no workflow file at {}", at("no.yml").display())),
        (
            CONFIG,
            "CI docker --job x",
            2,
            "no job named 'x'; known jobs: build (build), test (test)".to_owned(),
        ),
        (
            &CONFIG.replace(accounts, ""),
            "CI docker",
            2,
            "no forge scope configured — add an account first: kinhin auth add NAME --github --scope owner/repo"
                .to_owned(),
        ),
        (
            &gitlab,
            "CI docker",
            2,
            "GitLab targets jobs by tags/queues/demands, not runs-on: — write a config route: kinhin runtimes route add \
             owner/repo@workflow tart"
                .to_owned(),
        ),
    ] {
        world.write("config.yaml", config);
        let words: Vec<_> = ["workflow", "route"].into_iter().chain(words.split(' ')).collect();
        let refused = world.run(&words).await;
        assert_eq!((refused.code, refused.stdout.as_str()), (code, ""));
        assert_eq!(refused.stderr, format!("kinhin: {why}\n"));
    }
    world.write("config.yaml", &format!("{CONFIG}{SECTION}"));
    let no_vms = world.run(&["workflow", "route", "CI", "tart"]).await;
    let why = match host::OS {
        HostOs::MacOs => "set runtimes.tart.enabled: true in the config",
        HostOs::Linux | HostOs::Windows => "it needs a Mac. ",
    };
    let begin = format!("kinhin: target runtime 'tart' has no configured pool — {why}");
    assert!(no_vms.code == 2 && no_vms.stderr.starts_with(&begin), "{no_vms:?}");
    let broken = |config: &str| {
        world.write("config.yaml", config);
        world.run(&["workflow", "route", "CI", "docker"])
    };
    let refused = broken("nonsense: 1\n").await;
    assert_eq!(refused.code, 3);
    assert!(
        refused.stderr.starts_with("kinhin: config.yaml can't be used — "),
        "{}",
        refused.stderr
    );
    // It loads, but no fleet can come of it.
    let refused = broken(&format!("{CONFIG}warm_pool: 2\n")).await;
    assert!(refused.code == 3 && refused.stderr.contains("warm_pool"), "{refused:?}");
    world.write("config.yaml", CONFIG);
    fs::write(at("bad.yml"), "x").unwrap();
    let refused = world.run(&["workflow", "route", "bad.yml", "docker"]).await;
    assert_eq!(
        (refused.code, refused.stderr.as_str()),
        (3, "kinhin: bad.yml defines no jobs\n")
    );
    let shared = "jobs:\n  a: &a\n    runs-on: x\n  b: *a\n";
    fs::write(at("bad.yml"), shared).unwrap();
    let refused = world.run(&["workflow", "route", "bad.yml", "docker"]).await;
    assert!(
        refused.code == 2 && refused.stderr.contains("its jobs share parts"),
        "{refused:?}"
    );
    assert_eq!(workflow(&world), WORKFLOW);
    fs::remove_file(world.support().join("config.yaml")).unwrap();
    let missing = world.run(&["workflow", "route", "CI", "docker"]).await;
    let path = world.support().join("config.yaml");
    let why = format!(
        "kinhin: no kinhin config at {} — run: kinhin config init\n",
        path.display()
    );
    assert_eq!((missing.code, missing.stderr), (3, why));
}

/// A route of a scope with many repositories cannot be written, and nothing else is then.
#[tokio::test]
async fn an_organization_needs_a_route_by_hand() {
    let organization = CONFIG.replace("acme/api", "acme");
    let world = world(&organization, &WORKFLOW.replace("CI # mine", "\"it's $(x)\""));
    let refused = world.run(&["workflow", "route", FILE, "host", "--consent"]).await;
    let route = r"kinhin runtimes route add '<owner/repo>@it'\''s $(x)' host, then re-run";
    assert_eq!(refused.code, 2);
    assert!(refused.stderr.contains(route), "{}", refused.stderr);
    assert_eq!(config(&world), organization);
    assert!(workflow(&world).contains("ubuntu-latest"));
}

/// The config would not load with the route, so the workflow stays too.
#[tokio::test]
async fn a_route_that_cannot_be_written_leaves_the_workflow_alone() {
    let two = CONFIG.replace(
        "scope: acme/api}",
        "scope: acme/api}, {name: org, forge: gitea, scope: acme, instance: 'https://git.example.com'}",
    );
    let world = world(&two, WORKFLOW);
    let refused = world.run(&["workflow", "route", FILE, "host", "--consent"]).await;
    assert_eq!((refused.code, refused.stdout.as_str()), (3, ""));
    assert!(refused.stderr.contains("org"), "{}", refused.stderr);
    assert_eq!((workflow(&world), config(&world)), (WORKFLOW.to_owned(), two));
}

/// The new file has a longer name for a moment, and no disk takes one of more than 255 letters.
#[tokio::test]
async fn a_workflow_that_cannot_be_written_is_told() {
    let world = world(&format!("{CONFIG}{SECTION}"), WORKFLOW);
    let name = format!("{}.yml", "x".repeat(245));
    fs::write(world.folder.path().join(&name), WORKFLOW).unwrap();
    let end = |stderr: &str| stderr.trim_end().ends_with(". The route is in the config already");
    let labels = world.run(&["workflow", "route", &name, "docker"]).await;
    assert_eq!((labels.code, labels.stdout.as_str()), (1, ""));
    assert!(
        labels.stderr.contains("cannot write ") && !end(&labels.stderr),
        "{}",
        labels.stderr
    );
    let both = world.run(&["workflow", "route", &name, "host", "--consent"]).await;
    assert!(both.code == 1 && end(&both.stderr), "{both:?}");
    assert!(config(&world).contains("acme/api@CI"));
    assert_eq!(fs::read_to_string(world.folder.path().join(&name)).unwrap(), WORKFLOW);
}
