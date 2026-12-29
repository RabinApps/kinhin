//! Edits of whole config files, and what stays as it was.

use std::collections::BTreeMap;

use kinhin_config::{AlertEventKind, Config, Edit, EntryList, NewSize, Setting, Values, edit, resize};
use kinhin_domain::{ReleaseSettings, RuntimeId, ToolchainsConfig};

use given::{flag, list, number, shares, text};

use super::corpus::files;
use super::support::{config, read, texts};

const FLEET: &str = r#"# kinhin configuration
accounts:
  - name: github   # the only one
    forge: github
    scope: "acme/ios-app"

labels: ["self-hosted", "macos"]
max_runners: 10   # fleet cap
vm:
  cpu: 4   # per VM
  memory_gb: 8
base_image: "ghcr.io/cirruslabs/macos-sequoia-xcode:latest"
# The Linux pool.
container: # apple
  # From our registry.
  image: kinhin-ci-linux
  cpus: 2
  memory_gb: 7
  labels:
    - linux # any
docker:
  image: 'kinhin-ci-linux'
alerts:
  enabled: true   # keep me
  webhooks:
    - name: ops
      url: https://hooks.example.com/ops
      format: slack
  cooldown_seconds: 900
telemetry:
  enabled: false
"#;

const MINIMAL: &str = "accounts:\n  - name: github\n    forge: github\n    scope: acme\nlabels: [self-hosted]\n";

const POOLS: &str = r#"accounts: [{ name: github, forge: github, scope: acme }]
labels: [self-hosted, arm64]
max_runners: 10
container:
  cpus: 2
  pools:
    linux: { image: i, labels: [linux], default: true }
    # Has a graphics card.
    gpu:
      image: g
      labels: [linux, gpu] # both
      flags: ["--shm-size", "2g"]
      fleet_labels: false
      docker: { cache: false }
      disk_gb: 40
"#;

/// Values for keys.
#[expect(
    clippy::unnecessary_wraps,
    reason = "a key without a value is removed, which the tests write as `None`"
)]
mod given {
    use kinhin_config::Setting;

    use super::texts;

    pub fn flag(is_on: bool) -> Option<Setting> {
        Some(Setting::Flag(is_on))
    }

    pub fn number(number: i64) -> Option<Setting> {
        Some(Setting::Number(number))
    }

    pub fn text(text: &str) -> Option<Setting> {
        Some(Setting::Text(text.to_owned()))
    }

    pub fn list(items: &[&str]) -> Option<Setting> {
        Some(Setting::List(texts(items)))
    }

    pub fn shares(shares: &[(&str, f64)]) -> Option<Setting> {
        let shares = shares.iter().map(|(name, share)| ((*name).to_owned(), *share));
        Some(Setting::Shares(shares.collect()))
    }
}

fn values(values: &[(&str, Option<Setting>)]) -> Values {
    values
        .iter()
        .map(|(key, value)| ((*key).to_owned(), value.clone()))
        .collect()
}

fn set(key: &str, value: Option<Setting>) -> Edit {
    Edit::Set(vec![(key.to_owned(), value)])
}

fn add(list: EntryList, name: &str, entry: &[(&str, Option<Setting>)]) -> Edit {
    Edit::Add {
        list,
        name: name.to_owned(),
        values: values(entry),
    }
}

fn update(list: EntryList, name: &str, entry: &[(&str, Option<Setting>)]) -> Edit {
    Edit::Update {
        list,
        name: name.to_owned(),
        new_name: None,
        values: values(entry),
    }
}

fn rename(list: EntryList, name: &str, new_name: &str) -> Edit {
    Edit::Update {
        list,
        name: name.to_owned(),
        new_name: Some(new_name.to_owned()),
        values: Values::new(),
    }
}

fn remove(list: EntryList, name: &str) -> Edit {
    let name = name.to_owned();
    Edit::Remove { list, name }
}

/// `text` after the edits, which also have to work with Windows line ends.
fn edited(text: &str, edits: &[Edit]) -> String {
    let result = edit(text, edits).unwrap_or_else(|error| panic!("{error}\n{text}"));
    let windows = edit(&text.replace('\n', "\r\n"), edits).unwrap();
    assert_eq!(windows, result.replace('\n', "\r\n"));
    result
}

/// Checks that an edit changes nothing but `old`, which becomes `new`, and that the result loads.
fn assert_swaps(text: &str, change: Edit, old: &str, new: &str) -> Config {
    assert_eq!(text.matches(old).count(), 1, "{old:?} is there once");
    let result = edited(text, &[change]);
    assert_eq!(result, text.replace(old, new));
    config(&result)
}

fn error(text: &str, change: Edit) -> String {
    edit(text, &[change]).unwrap_err().to_string()
}

#[test]
fn a_setting_changes_its_own_line() {
    let swaps = |key: &str, value, old: &str, new: &str| assert_swaps(FLEET, set(key, value), old, new);
    swaps("vm.cpu", number(6), "cpu: 4   # per VM", "cpu: 6   # per VM");
    swaps("vm.ephemeral", flag(false), "vm:\n", "vm:\n  ephemeral: false\n");
    swaps("max_runners", number(3), "10   # fleet cap", "3   # fleet cap");
    swaps("labels", list(&["self-hosted", "a b"]), r#""macos"]"#, r#""a b"]"#);
    swaps("docker.cpus", number(3), "docker:\n", "docker:\n  cpus: 3\n");
    swaps("container.cpus", number(3), "cpus: 2", "cpus: 3");
    swaps(
        "container.labels",
        list(&["linux", "x"]),
        "- linux # any\n",
        "- linux # any\n    - \"x\"\n",
    );
    swaps(
        "container.base_image",
        text("debian:12"),
        "# apple\n",
        "# apple\n  base_image: \"debian:12\"\n",
    );
    swaps("alerts.enabled", flag(false), "enabled: true   #", "enabled: false   #");
    swaps(
        "telemetry.enabled",
        flag(true),
        "telemetry:\n  enabled: false",
        "telemetry:\n  enabled: true",
    );
    swaps(
        "base_image",
        None,
        "base_image: \"ghcr.io/cirruslabs/macos-sequoia-xcode:latest\"\n",
        "",
    );
    let config = swaps(
        "isolation",
        text("shared"),
        "telemetry:\n  enabled: false\n",
        "telemetry:\n  enabled: false\nisolation: shared\n",
    );
    assert_eq!(config.accounts.len(), 1);
}

#[test]
fn a_new_section_comes_last() {
    let edits = [
        set("reserve.cpu", number(2)),
        set("reserve.memory_gb", number(4)),
        set("telemetry.prometheus_listen", text(" 9464 ")),
        set("runtimes.borrow_idle", flag(true)),
        set("autostart", flag(false)),
        set("toolchains.specs", list(&["go@1.24"])),
        set("toolchains.brew", list(&["jq"])),
    ];
    let result = edited(MINIMAL, &edits);
    let added = "reserve:\n  cpu: 2\n  memory_gb: 4\ntelemetry:\n  prometheus_listen: \"9464\"\nruntimes:\n  \
                 borrow_idle: true\nautostart: false\ntoolchains:\n  specs: [\"go@1.24\"]\n  brew: [\"jq\"]\n";
    assert_eq!(result, format!("{MINIMAL}{added}"));
    config(&result);
    let edits = [set("toolchains.specs", None), set("toolchains.brew", None)];
    assert_eq!(
        edited(&result, &edits),
        result.replace("toolchains:\n  specs: [\"go@1.24\"]\n  brew: [\"jq\"]\n", "")
    );
}

#[test]
fn a_runtime_is_switched_on_with_the_usual_values() {
    let edits = [set("container.enabled", flag(true)), set("docker.enabled", flag(true))];
    let result = edited(MINIMAL, &edits);
    let added = "container:\n  image: \"kinhin-ci-linux\"\n  cpus: 4\n  memory_gb: 8\ndocker:\n  image: \
                 \"kinhin-ci-linux\"\n  cpus: 2\n  memory_gb: 4\n  max_slots: 8\n";
    assert_eq!(result, format!("{MINIMAL}{added}"));
    config(&result);
    // What is off already stays out of the file.
    for key in [
        "container.enabled",
        "docker.enabled",
        "telemetry.enabled",
        "alerts.enabled",
    ] {
        assert_eq!(edited(MINIMAL, &[set(key, flag(false))]), MINIMAL);
    }
    // A section that is there keeps its values.
    assert_swaps(
        FLEET,
        set("docker.enabled", flag(false)),
        "docker:\n",
        "docker:\n  enabled: false\n",
    );
    let without = edited(FLEET, &[set("container", None), set("docker", None)]);
    assert!(config(&without).container.is_none());
    assert!(without.contains("# The Linux pool.\nalerts:"), "{without}");
}

#[test]
fn a_runtime_that_is_off_has_no_settings() {
    let container = "Apple container isn't enabled in config.yaml";
    assert_eq!(error(MINIMAL, set("container.cpus", number(2))), container);
    assert_eq!(error(MINIMAL, set("container.labels", list(&["x"]))), container);
    assert_eq!(error(MINIMAL, add(EntryList::ContainerPools, "big", &[])), container);
    let docker = "Docker isn't enabled in config.yaml";
    assert_eq!(error(MINIMAL, set("docker.base_image", text("debian:12"))), docker);
}

#[test]
fn values_that_cannot_be_right_are_refused() {
    let list_of = |labels: &[&str]| list(labels);
    let listen = "telemetry.prometheus_listen must be a port or host:port, or removed";
    for (key, value, expected) in [
        (
            "labels",
            list_of(&[]),
            "labels must not be empty (the fleet's base label set)",
        ),
        ("labels", list_of(&["a", " "]), "labels must not contain blank entries"),
        (
            "container.labels",
            list_of(&[]),
            "container.labels must not be empty when present (remove the key instead)",
        ),
        ("telemetry.prometheus_listen", text("  "), listen),
        ("max_runners", text("4"), "max_runners must be a whole number"),
        ("autostart", number(1), "autostart must be true or false"),
        ("image", number(1), "image must be text"),
        ("runtimes.default", number(1), "runtimes.default must be text"),
        ("labels", text("a"), "labels must be a list"),
        ("runtimes.budget", list_of(&[]), "runtimes.budget must be shares"),
        (
            "runtimes.budget",
            shares(&[("tart", -1.0)]),
            "runtimes.budget must have shares of 0 or more",
        ),
        (
            "runtimes.budget",
            shares(&[("tart", f64::NAN)]),
            "runtimes.budget must have shares of 0 or more",
        ),
        ("docker", flag(true), "docker must be removed or changed key by key"),
        (
            "tart_path",
            text("x"),
            "'tart_path' is no setting that can be edited here",
        ),
    ] {
        assert_eq!(error(FLEET, set(key, value)), expected);
    }
    let events = update(EntryList::Webhooks, "ops", &[("events", text("disk"))]);
    assert_eq!(error(FLEET, events), "events must be a list");
}

#[test]
fn what_the_loader_refuses_is_for_the_caller() {
    let result = edited(FLEET, &[set("base_image", text("--privileged"))]);
    assert!(read(&result).is_err());
}

/// `MinIdleEditorRoundTripTests`
#[test]
fn each_number_has_its_own_key() {
    let keys = [
        "image_min_idle",
        "container.min_idle",
        "docker.min_idle",
        "docker.max_slots",
        "reserve.disk_gb",
        "warm_max_age_minutes",
        "min_runners",
        "runners_per_vm",
        "poll_interval",
    ];
    let numbers = [1, 2, 3, 9, 20, 90, 1, 2, 30];
    let edits: Vec<_> = keys
        .iter()
        .zip(numbers)
        .map(|(key, value)| set(key, number(value)))
        .collect();
    let result = edited(FLEET, &edits);
    let config = config(&result);
    assert_eq!(config.container.map(|container| container.section.min_idle), Some(2));
    assert_eq!(config.docker.map(|docker| docker.max_slots), Some(9));
    for comment in [
        "# kinhin configuration",
        "# the only one",
        "# per VM",
        "# apple",
        "# From our registry.",
        "# any",
    ] {
        assert!(result.contains(comment), "{comment}");
    }
}

#[test]
fn the_platform_of_docker_is_a_key_only_when_it_is_not_the_usual_one() {
    let swapped = "docker:\n  platform: \"linux/amd64\"\n";
    assert_swaps(FLEET, set("docker.platform", text("linux/amd64")), "docker:\n", swapped);
    let text_with = FLEET.replace("docker:\n", swapped);
    assert_eq!(edited(&text_with, &[set("docker.platform", text("native"))]), FLEET);
}

#[test]
fn the_shares_of_the_runtimes_are_written_short() {
    let edits = [
        set("runtimes.default", text("tart")),
        set(
            "runtimes.budget",
            shares(&[("docker", 1.0 / 3.0), ("appleContainer", 0.5), ("tart", 0.0)]),
        ),
    ];
    let result = edited(FLEET, &edits);
    let added = "runtimes:\n  default: tart\n  budget:\n    appleContainer: 0.5\n    docker: 0.333333\n";
    assert_eq!(result, format!("{FLEET}{added}"));
    config(&result);
    let commented = result.replace("0.5\n", "0.5 # most\n");
    let less = edited(
        &commented,
        &[set("runtimes.budget", shares(&[("appleContainer", 0.5)]))],
    );
    assert!(less.ends_with("  budget:\n    appleContainer: 0.5 # most\n"), "{less}");
    let none = edited(&result, &[set("runtimes.budget", shares(&[]))]);
    assert_eq!(none, format!("{FLEET}runtimes:\n  default: tart\n"));
}

#[test]
fn accounts_come_and_go() {
    let home = [
        ("forge", text("gitea")),
        ("scope", text("me")),
        ("instance", text("https://git.lan")),
        ("labels", list(&["macos:host", "say \"hi\""])),
    ];
    let result = edited(FLEET, &[add(EntryList::Accounts, "home", &home)]);
    let entry = "    scope: \"acme/ios-app\"\n  - name: \"home\"\n    forge: gitea\n    scope: \"me\"\n    instance: \
                 \"https://git.lan\"\n    labels: [\"macos:host\", \"say \\\"hi\\\"\"]\n";
    assert_eq!(result, FLEET.replace("    scope: \"acme/ios-app\"\n", entry));
    assert_eq!(config(&result).accounts.len(), 2);

    let moved = [("scope", text("you")), ("isolation", text("shared")), ("labels", None)];
    let updated = edited(&result, &[update(EntryList::Accounts, "home", &moved)]);
    assert!(
        updated.contains("scope: \"you\"\n    instance: \"https://git.lan\"\n    isolation: shared\n"),
        "{updated}"
    );
    let back = edited(&updated, &[remove(EntryList::Accounts, "home")]);
    assert_eq!(back, FLEET);

    let sets = [
        ("scale_set.name", text("kinhin")),
        ("scale_set.runner_group", text("builds")),
    ];
    let set = edited(FLEET, &[update(EntryList::Accounts, "github", &sets)]);
    assert!(
        set.contains("\n    scale_set:\n      name: \"kinhin\"\n      runner_group: \"builds\"\n"),
        "{set}"
    );
    config(&set);
    let sets = [("scale_set.name", None), ("scale_set.runner_group", None)];
    assert_eq!(edited(&set, &[update(EntryList::Accounts, "github", &sets)]), FLEET);
}

#[test]
fn the_first_account_makes_the_list_and_the_last_takes_it_away() {
    let empty = "# my fleet\nlabels: [self-hosted]\nmax_runners: 3   # keep small\n";
    let result = edited(
        empty,
        &[add(
            EntryList::Accounts,
            "work",
            &[("forge", text("github")), ("scope", text("bigco"))],
        )],
    );
    assert_eq!(
        result,
        format!("{empty}accounts:\n  - name: \"work\"\n    forge: github\n    scope: \"bigco\"\n")
    );
    config(&result);
    assert_eq!(edited(&result, &[remove(EntryList::Accounts, "work")]), empty);
}

#[test]
fn an_entry_has_to_be_there_and_a_new_one_must_not() {
    let missing = |list, expected: &str| {
        assert_eq!(error(FLEET, update(list, "nope", &[])), expected);
        assert_eq!(error(FLEET, remove(list, "nope")), expected);
        assert_eq!(error(FLEET, rename(list, "nope", "other")), expected);
    };
    missing(EntryList::Accounts, "no account named 'nope' in config.yaml");
    missing(EntryList::Images, "no image named 'nope' in config.yaml");
    missing(
        EntryList::ContainerPools,
        "no container pool named 'nope' in config.yaml",
    );
    missing(EntryList::Routes, "no route named 'nope' in config.yaml");
    missing(EntryList::Webhooks, "no webhook named 'nope' in config.yaml");
    let taken = add(EntryList::Accounts, "github", &[]);
    assert_eq!(error(FLEET, taken), "an account named 'github' already exists");
    let taken = add(EntryList::Webhooks, "ops", &[]);
    assert_eq!(error(FLEET, taken), "a webhook named 'ops' already exists");
    let unknown = update(EntryList::Accounts, "github", &[("token", text("x"))]);
    assert_eq!(error(FLEET, unknown), "'token' is no setting that can be edited here");
}

#[test]
fn images_and_routes_are_entries_too() {
    let image = [
        ("base_image", text("ghcr.io/cirruslabs/macos-tahoe-xcode:latest")),
        ("labels", list(&["xcode"])),
        ("min_idle", number(1)),
        ("update", text("notify")),
        ("toolchains.specs", list(&["node@22"])),
    ];
    let route = [("runtime", text("appleContainer")), ("isolation", text("shared"))];
    let edits = [
        add(EntryList::Images, "xcode", &image),
        add(EntryList::Routes, "acme/api", &route),
        add(
            EntryList::Routes,
            "acme/web",
            &[("runtime", text("host")), ("consent", flag(true))],
        ),
        update(
            EntryList::Routes,
            "acme/web",
            &[("runtime", text("docker")), ("consent", None)],
        ),
        rename(EntryList::Images, "xcode", "ios"),
    ];
    let result = edited(FLEET, &edits);
    let added = "images:\n  - name: \"ios\"\n    base_image: \"ghcr.io/cirruslabs/macos-tahoe-xcode:latest\"\n    \
                 labels: [\"xcode\"]\n    min_idle: 1\n    update: notify\n    toolchains:\n      specs: \
                 [\"node@22\"]\nruntimes:\n  routes:\n    - pattern: \"acme/api\"\n      runtime: appleContainer\n      \
                 isolation: shared\n    - pattern: \"acme/web\"\n      runtime: docker\n";
    assert_eq!(result, format!("{FLEET}{added}"));
    config(&result);
    let edits = [
        remove(EntryList::Images, "ios"),
        remove(EntryList::Routes, "acme/web"),
        update(EntryList::Routes, "acme/api", &[("runtime", text("docker"))]),
    ];
    let kept = "runtimes:\n  routes:\n    - pattern: \"acme/api\"\n      runtime: docker\n      isolation: shared\n";
    assert_eq!(edited(&result, &edits), format!("{FLEET}{kept}"));
}

#[test]
fn webhooks_keep_their_place() {
    let hook = [
        ("url", text("https://dev.example.com/hook")),
        ("format", text("generic")),
        ("events", list(&["disk", "queue"])),
        ("headers_keychain", text("dev")),
    ];
    let result = edited(FLEET, &[add(EntryList::Webhooks, "dev", &hook)]);
    let entry = "      format: slack\n    - name: \"dev\"\n      url: \"https://dev.example.com/hook\"\n      format: \
                 generic\n      events: [disk, queue]\n      headers_keychain: \"dev\"\n";
    assert_eq!(result, FLEET.replace("      format: slack\n", entry));
    let events = config(&result).alerts.webhooks[1].events.clone().unwrap();
    assert!(events.contains(&AlertEventKind::Disk) && events.contains(&AlertEventKind::Queue));
    let renamed = rename(EntryList::Webhooks, "ops", "first");
    assert_swaps(FLEET, renamed, "- name: ops", "- name: \"first\"");
    // Alerts that are on need one.
    assert!(read(&edited(FLEET, &[remove(EntryList::Webhooks, "ops")])).is_err());
    let edits = [set("alerts.enabled", flag(false)), remove(EntryList::Webhooks, "ops")];
    let none = edited(FLEET, &edits);
    assert!(
        none.contains("alerts:\n  enabled: false   # keep me\n  cooldown_seconds: 900\n"),
        "{none}"
    );
}

#[test]
fn the_old_webhook_joins_the_list_when_there_is_another() {
    let old = "alerts:\n  enabled: true\n  webhook:\n    url: https://ntfy.sh/x\n    name: x\n    format: 'ntfy'\n    \
               events: [disk]\n  min_severity: critical\n";
    let old = format!("{MINIMAL}{old}");
    // By itself it is changed where it is.
    let change = update(EntryList::Webhooks, "default", &[("format", text("slack"))]);
    assert_swaps(&old, change, "'ntfy'", "slack");
    let list = "alerts:\n  enabled: true\n  min_severity: critical\n  webhooks:\n    - name: \"default\"\n      url: \
                https://ntfy.sh/x\n      format: \"ntfy\"\n      events: [disk]\n";
    let second = add(EntryList::Webhooks, "second", &[("url", text("https://b.example.com"))]);
    let result = edited(&old, &[second]);
    let expected = format!("{MINIMAL}{list}    - name: \"second\"\n      url: \"https://b.example.com\"\n");
    assert_eq!(result, expected);
    config(&result);
    let renamed = edited(&old, &[rename(EntryList::Webhooks, "default", "ops")]);
    assert_eq!(renamed, format!("{MINIMAL}{}", list.replace("\"default\"", "\"ops\"")));
    let edits = [
        set("alerts.enabled", flag(false)),
        remove(EntryList::Webhooks, "default"),
    ];
    let gone = edited(&old, &edits);
    assert_eq!(
        gone,
        format!("{MINIMAL}alerts:\n  enabled: false\n  min_severity: critical\n")
    );

    // Its comments would not come along.
    let commented = old.replace("/x\n", "/x # ours\n");
    let second = add(EntryList::Webhooks, "second", &[]);
    assert!(error(&commented, second).starts_with("alerts.webhook is written in a way that cannot be edited here"));
    // Without a URL it is none.
    let none = format!("{MINIMAL}alerts:\n  webhook:\n    format: ntfy\n");
    let first = add(EntryList::Webhooks, "a", &[("url", text("https://a.example.com"))]);
    let result = edited(&none, &[first]);
    assert_eq!(
        result,
        format!("{MINIMAL}alerts:\n  webhooks:\n    - name: \"a\"\n      url: \"https://a.example.com\"\n")
    );
}

#[test]
fn new_settings_stand_in_the_order_they_came_in() {
    let old = format!("{MINIMAL}docker:\n  # ours\n  image: i\n");
    let edits = [
        set("docker.cpus", number(1)),
        set("docker.memory_gb", number(3)),
        set("max_runners", number(3)),
        set("docker.max_slots", number(2)),
    ];
    let new = "docker:\n  cpus: 1\n  memory_gb: 3\n  max_slots: 2\n  # ours\n  image: i\nmax_runners: 3\n";
    assert_eq!(edited(&old, &edits), format!("{MINIMAL}{new}"));
}

#[test]
fn the_last_route_takes_an_empty_section_with_it() {
    let last = [remove(EntryList::Routes, "acme/api")];
    let with = |rest: &str| {
        format!("{MINIMAL}runtimes:\n{rest}  routes:\n    - pattern: acme/api\n      runtime: docker\nmax_runners: 3\n")
    };
    assert_eq!(edited(&with(""), &last), format!("{MINIMAL}max_runners: 3\n"));
    // What somebody wrote there stays.
    let kept = edited(&with("  borrow_idle: true\n"), &last);
    assert_eq!(
        kept,
        format!("{MINIMAL}runtimes:\n  borrow_idle: true\nmax_runners: 3\n")
    );
    // No comment is lost.
    let kept = edited(&with("  # why\n"), &last);
    assert_eq!(kept, format!("{MINIMAL}  # why\nmax_runners: 3\n"));
    let kept = edited(&with("").replace("runtimes:", "runtimes: # why"), &last);
    assert_eq!(kept, format!("{MINIMAL}runtimes: {{}} # why\nmax_runners: 3\n"));
}

#[test]
fn a_pool_changes_alone() {
    let pool = |name, entry: &[(&str, Option<Setting>)]| update(EntryList::ContainerPools, name, entry);
    // Docker stays on with its options, and the default mark moves.
    let edits = [pool(
        "gpu",
        &[
            ("default", flag(true)),
            ("docker", flag(true)),
            ("cpus", number(4)),
            ("max", None),
        ],
    )];
    let result = edited(POOLS, &edits);
    let expected = POOLS
        .replace(", default: true", "")
        .replace("    gpu:\n", "    gpu:\n      default: true\n      cpus: 4\n");
    assert_eq!(result, expected);
    assert_eq!(
        config(&result).container.unwrap().default_pool().name.as_deref(),
        Some("gpu")
    );
    let off = pool("gpu", &[("docker", flag(false))]);
    assert_swaps(POOLS, off, "docker: { cache: false }", "docker: false");
    let unmarked = pool("linux", &[("default", None), ("docker", flag(true))]);
    assert_swaps(POOLS, unmarked, ", default: true", ", docker: true");
    let renamed = rename(EntryList::ContainerPools, "gpu", "large");
    assert_swaps(POOLS, renamed, "    gpu:", "    large:");
    let added = add(
        EntryList::ContainerPools,
        "x64",
        &[("image", text("x")), ("labels", list(&["x64"]))],
    );
    let result = edited(POOLS, &[added]);
    assert_eq!(
        result,
        POOLS.replace(
            "  pools:\n",
            "  pools:\n    x64:\n      image: \"x\"\n      labels: [\"x64\"]\n"
        )
    );
    assert_eq!(edited(&result, &[remove(EntryList::ContainerPools, "x64")]), POOLS);
}

#[test]
fn a_pool_takes_the_toolchains_of_its_section_along() {
    let digest = "a".repeat(64);
    let own = |pool: &str| Edit::OwnToolchains { pool: pool.to_owned() };
    let shared = format!(
        "container:\n  image: i\n  toolchains: # all\n    specs: [node@22, trimtest@v1.2.3]\n    releases:\n      trimtest:\n        \
         checksum: \"sha256:{digest}\"\n  pools:\n"
    );
    let shared =
        format!("{MINIMAL}{shared}    big:\n      labels: [big]\n    own: {{image: o, toolchains: {{specs: [go]}}}}\n");
    let specs = list(&["node@22", "trimtest@v1.2.3", "go"]);
    let more = update(EntryList::ContainerPools, "big", &[("toolchains.specs", specs)]);
    let result = edited(&shared, &[own("big"), more]);
    let pools = config(&result).container.unwrap().named_pools;
    let [big, other] = pools.as_slice() else {
        panic!("two pools")
    };
    let big = big.toolchains.as_ref().unwrap();
    assert_eq!(big.specs, Some(texts(&["node@22", "trimtest@v1.2.3", "go"])));
    let checksum = big.releases.as_ref().unwrap()["trimtest"].checksum.clone();
    assert_eq!(checksum, Some(format!("sha256:{digest}")));
    assert_eq!(other.toolchains.as_ref().unwrap().specs, Some(texts(&["go"])));
    // The section still says the same, with its comment.
    assert!(
        result.contains("  toolchains: # all\n    specs: [node@22, trimtest@v1.2.3]\n"),
        "{result}"
    );

    assert_eq!(edited(&shared, &[own("own")]), shared);
    assert_eq!(edited(POOLS, &[own("gpu")]), POOLS);
    assert_eq!(error(POOLS, own("no")), "no container pool named 'no' in config.yaml");
}

#[test]
fn the_name_of_a_pool_fits_in_a_label() {
    let long = "a".repeat(33);
    for name in ["Big", "-big", "big pool", "", &long] {
        let expected = format!(
            "pool name '{name}' must be lowercase letters, digits and inner '-', at most 32 characters (it becomes the \
             label kinhin-container-<name>)"
        );
        assert_eq!(error(POOLS, add(EntryList::ContainerPools, name, &[])), expected);
        assert_eq!(error(POOLS, rename(EntryList::ContainerPools, "gpu", name)), expected);
    }
    let taken = add(EntryList::ContainerPools, "gpu", &[]);
    assert_eq!(error(POOLS, taken), "a container pool named 'gpu' already exists");
}

#[test]
fn the_last_pool_leaves_its_image_to_the_section() {
    let last = |section: &str, pool: &str| {
        let pools = format!("{MINIMAL}container:\n  cpus: 2\n{section}  pools:\n    big: {pool}\n");
        let result = edited(&pools, &[remove(EntryList::ContainerPools, "big")]);
        config(&result);
        result.replace(&format!("{MINIMAL}container:\n"), "")
    };
    assert_eq!(
        last("", "{ image: big, base_image: 'debian:12', platform: linux/amd64 }"),
        "  image: \"big\"\n  base_image: \"debian:12\"\n  platform: \"linux/amd64\"\n  cpus: 2\n"
    );
    assert_eq!(last("", "{ cpus: 4 }"), "  image: \"kinhin-ci-linux\"\n  cpus: 2\n");
    assert_eq!(
        last("  image: own\n", "{ image: big, platform: linux/amd64 }"),
        "  cpus: 2\n  image: own\n"
    );
    assert_eq!(last("  image: own\n", ""), "  cpus: 2\n  image: own\n");
}

#[test]
fn all_edits_are_made_or_none() {
    let edits = [set("max_runners", number(3)), remove(EntryList::Images, "nope")];
    assert_eq!(
        edit(FLEET, &edits).unwrap_err().to_string(),
        "no image named 'nope' in config.yaml"
    );
    for text in ["", "a: 1\na: 2\n"] {
        assert!(error(text, set("max_runners", number(3))).starts_with("config is not valid YAML — "));
    }
    assert_eq!(edit("# nothing\r\na: 1", &[]).unwrap(), "# nothing\r\na: 1");
}

/// `SizingConfigEditorTests`
#[test]
fn a_runtime_gets_another_size() {
    let both = NewSize {
        cpus: Some(6),
        memory_gb: Some(12),
    };
    let cpus = NewSize {
        cpus: Some(3),
        memory_gb: None,
    };
    let sized = |text: &str, runtime, pool, size| resize(text, runtime, pool, size).map_err(|error| error.to_string());
    let vm = FLEET
        .replace("cpu: 4 ", "cpu: 6 ")
        .replace("  memory_gb: 8\n", "  memory_gb: 12\n");
    assert_eq!(sized(FLEET, RuntimeId::Tart, None, both), Ok(vm));
    let container = FLEET.replace("  cpus: 2\n", "  cpus: 3\n");
    assert_eq!(sized(FLEET, RuntimeId::AppleContainer, None, cpus), Ok(container));
    let docker = FLEET.replace("docker:\n", "docker:\n  cpus: 3\n");
    assert_eq!(sized(FLEET, RuntimeId::Docker, None, cpus), Ok(docker));
    let pool = POOLS.replace("    gpu:\n", "    gpu:\n      cpus: 3\n");
    assert_eq!(sized(POOLS, RuntimeId::AppleContainer, Some("gpu"), cpus), Ok(pool));

    let tiny = |cpus, memory_gb| NewSize { cpus, memory_gb };
    for (runtime, pool, size, expected) in [
        (
            RuntimeId::Docker,
            None,
            NewSize::default(),
            "give the CPUs, the memory, or both",
        ),
        (RuntimeId::Docker, None, tiny(Some(0), None), "CPUs must be at least 1"),
        (
            RuntimeId::Docker,
            None,
            tiny(None, Some(0)),
            "memory must be at least 1 GB",
        ),
        (
            RuntimeId::Tart,
            None,
            tiny(None, Some(1)),
            "memory must be at least 2 GB",
        ),
        (
            RuntimeId::Docker,
            Some("x"),
            cpus,
            "only Apple container has named pools",
        ),
        (
            RuntimeId::Host,
            None,
            cpus,
            "host jobs run on this machine itself and have no size",
        ),
        (
            RuntimeId::AppleContainer,
            None,
            cpus,
            "Apple container has named pools (linux, gpu); choose one with --pool",
        ),
        (
            RuntimeId::AppleContainer,
            Some("x"),
            cpus,
            "no container pool named 'x' in config.yaml",
        ),
    ] {
        assert_eq!(sized(POOLS, runtime, pool, size), Err(expected.to_owned()));
    }
    assert!(sized("", RuntimeId::AppleContainer, None, cpus).is_err());
    let empty = BTreeMap::<String, f64>::new();
    assert_eq!(
        edited(FLEET, &[set("runtimes.budget", Some(Setting::Shares(empty)))]),
        FLEET
    );
}

/// Each kind of edit in every valid file: what loads after it differs only where the edit is, whatever the style of the
/// file. An edit that cannot be made says so.
#[test]
fn any_file_can_be_edited() {
    let edits = [
        set("max_runners", number(17)),
        set("autostart", flag(true)),
        set("reserve.cpu", number(3)),
        set("labels", list(&["edited", "self-hosted"])),
        add(
            EntryList::Accounts,
            "edited",
            &[("forge", text("github")), ("scope", text("edited"))],
        ),
        add(EntryList::Images, "edited", &[("min_idle", number(0))]),
        add(EntryList::Routes, "edited/edited", &[("runtime", text("tart"))]),
        add(
            EntryList::Webhooks,
            "edited",
            &[("url", text("https://edited.example.com"))],
        ),
    ];
    let mut refused = Vec::new();
    for (name, original) in files("valid") {
        let comments = |text: &str| text.lines().filter(|line| line.trim_start().starts_with('#')).count();
        // Its one webhook is written again when another one joins it.
        let is_old = |index| original.contains("webhook:") && index == edits.len() - 1;
        for (index, change) in edits.iter().enumerate().filter(|(index, _)| !is_old(*index)) {
            let Ok(result) = edit(&original, std::slice::from_ref(change)) else {
                refused.push((name.clone(), index));
                continue;
            };
            assert_eq!(comments(&result), comments(&original), "{name} {index}");
            let lost = original.lines().filter(|line| !result.contains(line.trim()));
            assert!(lost.count() <= 1, "{name} {index}\n{result}");
            if let Edit::Add { list, name: entry, .. } = change {
                let back = edit(&result, &[remove(*list, entry)]).unwrap();
                // A section that was made for the list stays, empty.
                let is_as_before = back.trim_end().starts_with(original.trim_end());
                assert!(is_as_before, "{name} {index}\n{back}");
            }
        }
    }
    assert_eq!(refused, []);
}

#[test]
fn an_edit_that_would_change_something_else_is_refused() {
    let ended = format!("{MINIMAL}...\n");
    let shared = |part: &str, rest: &str| format!("x: &x {part}\n{rest}");
    let default = [("default", flag(true))];
    let format = [("format", text("slack"))];
    for (file, change, place) in [
        (ended.clone(), set("docker.enabled", flag(true)), "docker"),
        (ended, add(EntryList::Images, "a", &[]), "images"),
        (
            shared("{image: i}", "container: *x\n"),
            add(EntryList::ContainerPools, "a", &[]),
            "container.pools.a",
        ),
        (
            shared("{a: }", "container: {pools: *x}\n"),
            rename(EntryList::ContainerPools, "a", "b"),
            "container.pools.a",
        ),
        (
            shared("{pools: {a: }}", "container: *x\n"),
            remove(EntryList::ContainerPools, "a"),
            "container.image",
        ),
        (
            shared("{default: true}", "container: {pools: {a: *x, b: }}\n"),
            update(EntryList::ContainerPools, "b", &default),
            "container.pools.a.default",
        ),
        (
            "container: {cpus: &x 2, memory_gb: *x}\n".to_owned(),
            set("container.cpus", None),
            "container.cpus",
        ),
        (
            shared("{webhook: {url: u}}", "alerts: *x\n"),
            add(EntryList::Webhooks, "a", &format),
            "alerts.webhooks",
        ),
        (
            shared("{url: u}", "alerts: {webhook: *x}\n"),
            update(EntryList::Webhooks, "default", &format),
            "alerts.webhook.format",
        ),
        (
            "alerts:\n  webhook:\n    url: u # ours\n".to_owned(),
            rename(EntryList::Webhooks, "default", "a"),
            "alerts.webhook",
        ),
        (
            shared("{name: a}", "images: [*x]\n"),
            rename(EntryList::Images, "a", "b"),
            "images[0].name",
        ),
    ] {
        let expected = " is written in a way that cannot be edited here without changing something else; edit config.yaml \
                        directly";
        assert_eq!(error(&file, change), format!("{place}{expected}"), "{file}");
    }
}

#[test]
fn toolchains_are_written_whole() {
    let release = |checksum: Option<&str>| ReleaseSettings {
        checksum: checksum.map(str::to_owned),
        repository: Some("acme/trimtest".to_owned()),
        base_url: None,
    };
    let checksum = format!("sha256:{}", "a".repeat(64));
    let tools = ToolchainsConfig {
        specs: Some(texts(&["node@22", "trimtest@v1.2.3"])),
        brew: Some(texts(&["swiftlint"])),
        stacks: None,
        releases: Some(BTreeMap::from([("trimtest".to_owned(), release(Some(&checksum)))])),
    };
    let whole = |tools: &ToolchainsConfig| Some(Setting::Toolchains(tools.clone()));
    let result = edited(
        MINIMAL,
        &[Edit::Set(values(&[
            ("toolchains", whole(&tools)),
            ("docker.enabled", flag(true)),
            ("docker.image", text("i")),
            ("docker.toolchains", whole(&tools)),
            ("docker.provision_script", text("/s.sh")),
        ]))],
    );
    let read = config(&result);
    let docker = read.docker.unwrap();
    assert_eq!(docker.toolchains.as_ref(), Some(&tools));
    assert_eq!(docker.provision_script.as_deref(), Some("/s.sh"));
    // A pool without any does not take those of its section.
    let none = update(
        EntryList::ContainerPools,
        "gpu",
        &[("toolchains", whole(&ToolchainsConfig::default()))],
    );
    let result = edited(POOLS, &[none]);
    let pools = config(&result).container.unwrap().named_pools;
    let gpu = pools.iter().find(|pool| pool.name.as_deref() == Some("gpu")).unwrap();
    assert_eq!(gpu.toolchains, Some(ToolchainsConfig::default()));
    let wrong = set("toolchains", text("node"));
    assert_eq!(error(MINIMAL, wrong), "toolchains must be toolchains");
}

#[test]
fn docker_in_the_section_keeps_its_options() {
    let section = "container:\n  image: i\n  docker: {cache: false} # mine\n";
    let config = format!("{MINIMAL}{section}");
    assert_eq!(edited(&config, &[set("container.docker", flag(true))]), config);
    let off = edited(&config, &[set("container.docker", flag(false))]);
    assert!(off.contains("  docker: false # mine\n"), "{off}");
}
