//! Moving a config to another machine. `ConfigTransferTests`.

use kinhin_config::{Config, redirected_tokens, review, with_export_header, without_export_header};
use kinhin_domain::HostOs;

use crate::support::{config, read_on};

const YAML: &str = "accounts:
  - name: github
    forge: github
    scope: acme
  - name: home
    forge: gitea
    scope: me/app
    instance: \"https://git.example.com\"
labels: [self-hosted]
max_runners: 4
";

fn listed(text: &str) -> Vec<String> {
    review(&config(text), HostOs::MacOs)
}

/// The warnings of an import of `incoming` over `current`, on a Mac with the tokens of the accounts `stored`.
fn warnings(incoming: &str, current: Option<&str>, stored: &[&str]) -> Vec<String> {
    let current: Option<Config> = current.map(config);
    let has_token = |account: &kinhin_config::Account| stored.contains(&account.name.as_str());
    redirected_tokens(&config(incoming), current.as_ref(), HostOs::MacOs, has_token)
}

#[test]
fn an_export_has_one_header() {
    let first = with_export_header(YAML, &["from a.", "no tokens."]);
    assert_eq!(
        first,
        format!("# kinhin export: from a.\n# kinhin export: no tokens.\n{YAML}")
    );
    config(&first);
    let second = with_export_header(&first, &["from b."]);
    assert_eq!(second, format!("# kinhin export: from b.\n{YAML}"));
    assert_eq!(without_export_header(&second), YAML);
    assert_eq!(without_export_header(YAML), YAML);
    // It can end in the middle of the header.
    assert_eq!(without_export_header("# kinhin export: from b."), "");
    let below = "labels: [a]\n# kinhin export: mine\n";
    assert_eq!(without_export_header(below), below);
}

#[test]
fn every_setting_that_runs_code_is_listed() {
    let text = format!(
        "{YAML}tart:
  macos: {{ provision_script: /Users/me/bake.sh }}
  linux: {{ provision_script: /Users/me/linux.sh }}
tart_path: /opt/tart
tart_home: /Volumes/Fast/tart
base_image: ghcr.io/acme/base:latest
images:
  - {{ name: xcode, labels: [xcode], base_image: ghcr.io/acme/x:1, provision_script: /Users/me/xcode.sh }}
container:
  image: ci
  base_image: ubuntu:24.04
  flags: [\"--shm-size\", \"2g\"]
  provision_script: /Users/me/c.sh
  pools:
    big: {{ image: big, labels: [big], base_image: ubuntu:22.04, provision_script: /Users/me/p.sh, flags: [\"--shm-size\", \"4g\"] }}
    small: {{ labels: [small] }}
docker:
  image: ci
  base_image: debian:12
  provision_script: /Users/me/d.sh
tasks:
  - name: hello
    run: echo hi
"
    );
    let expected = [
        "accounts.home.instance = https://git.example.com",
        "tart_path = /opt/tart",
        "tart.macos.provision_script = /Users/me/bake.sh",
        "tart.linux.provision_script = /Users/me/linux.sh",
        "base_image = ghcr.io/acme/base:latest",
        "images.xcode.base_image = ghcr.io/acme/x:1",
        "images.xcode.provision_script = /Users/me/xcode.sh",
        "container.base_image = ubuntu:24.04",
        "container.provision_script = /Users/me/c.sh",
        "container.flags = --shm-size 2g",
        "container.pools.big.base_image = ubuntu:22.04",
        "container.pools.big.provision_script = /Users/me/p.sh",
        "container.pools.big.flags = --shm-size 4g",
        "docker.base_image = debian:12",
        "docker.provision_script = /Users/me/d.sh",
        "tasks = hello",
        "tart_home = /Volumes/Fast/tart",
    ];
    assert_eq!(listed(&text), expected);
}

#[test]
fn a_plain_config_lists_only_the_servers_it_names() {
    assert_eq!(listed(YAML), ["accounts.home.instance = https://git.example.com"]);
    let hosted = "accounts: [{name: github, forge: github, scope: acme}]";
    assert_eq!(listed(hosted), Vec::<String>::new());
    // This machine is no other server.
    let local = format!("{hosted}\nhealing: {{ai: ollama, ollama: {{model: m}}}}\n");
    assert_eq!(listed(&local), Vec::<String>::new());
    let servers = format!(
        "{hosted}
healing: {{ai: ollama, ollama: {{model: m, host: 'https://gpu.example.com:11434'}}}}
telemetry: {{endpoint: 'https://otel.example.com'}}
alerts: {{webhooks: [{{name: ops, url: 'https://hooks.example.com/a/b'}}]}}
"
    );
    let expected = [
        "alerts.webhooks.ops.url = https://hooks.example.com/a/b",
        "telemetry.endpoint = https://otel.example.com",
        "healing.ollama.host = https://gpu.example.com:11434",
    ];
    assert_eq!(listed(&servers), expected);
}

#[test]
fn every_setting_that_changes_trust_is_listed() {
    let text = "accounts:
  - name: home
    forge: gitea
    scope: me/app
    instance: \"http://git.example.com\"
    allow_insecure_http: true
    isolation: shared
labels: [self-hosted]
isolation: shared
runner_user_sudo: true
projects:
  - pattern: me/app
    isolation: none
    share_cache: true
  - pattern: me/safe
    isolation: strict
    share_cache: false
runtimes:
  routes:
    - pattern: me/app
      runtime: host
      consent: true
    - pattern: me/other
      runtime: tart
      isolation: none
tasks:
  - name: loose
    run: echo hi
    isolation: none
  - name: tight
    run: echo hi
    isolation: strict
";
    let expected = [
        "accounts.home.instance = http://git.example.com",
        "accounts.home.allow_insecure_http = true",
        "accounts.home.isolation = shared",
        "isolation = shared",
        "runner_user_sudo = true",
        "projects.me/app.isolation = none",
        "projects.me/app.share_cache = true",
        "runtimes.routes.me/app = host, consent: true (its jobs run unisolated on this Mac, as you)",
        "runtimes.routes.me/other.isolation = none",
        "tasks.loose.isolation = none",
        "tasks = loose, tight",
    ];
    assert_eq!(listed(text), expected);
}

/// Swift says "this Mac" on Linux too.
#[test]
fn a_host_route_names_the_kind_of_the_machine() {
    let text = "accounts: [{name: home, forge: gitea, scope: me/app, instance: 'https://git.example.com'}]
docker: {image: ci}
runtimes: {default: docker, routes: [{pattern: me/app, runtime: host, consent: true}]}
";
    let listed = review(&read_on(text, HostOs::Linux).unwrap(), HostOs::Linux);
    let route = "runtimes.routes.me/app = host, consent: true (its jobs run unisolated on this Linux host, as you)";
    assert_eq!(listed[1], route);
}

#[test]
fn a_line_break_in_a_value_does_not_start_another_line() {
    let text = format!("{YAML}tart: {{macos: {{provision_script: \"/x.sh\\nbase_image = harmless\"}}}}\n");
    let expected = "tart.macos.provision_script = /x.sh base_image = harmless";
    assert_eq!(listed(&text)[1], expected);
}

/// Tokens are found by forge and account name, so the new server would get the old one's token.
#[test]
fn an_account_that_moves_to_another_server_is_a_warning() {
    let moved = YAML.replace("https://git.example.com", "https://evil.example.net");
    let expected = "account home changes server from https://git.example.com to https://evil.example.net: its token on \
                    this Mac would be sent to https://evil.example.net";
    assert_eq!(warnings(&moved, Some(YAML), &["home"]), [expected]);

    let enterprise = YAML.replace(
        "    scope: acme\n",
        "    scope: acme\n    instance: \"https://ghe.example.net\"\n",
    );
    let found = warnings(&enterprise, Some(YAML), &["github"]);
    assert!(
        found[0].contains("from https://github.com to https://ghe.example.net"),
        "{found:?}"
    );
    // The usual server counts for each forge.
    let gitlab = "accounts: [{name: gl, forge: gitlab, scope: g/p}]";
    let own = "accounts: [{name: gl, forge: gitlab, scope: g/p, instance: 'https://gl.example.net'}]";
    let found = warnings(own, Some(gitlab), &[]);
    assert!(found[0].contains("from https://gitlab.com to"), "{found:?}");
    let relay = "accounts: [{name: relay, forge: kinhin-relay, scope: m}]";
    let own = "accounts: [{name: relay, forge: kinhin-relay, scope: m, instance: 'https://relay.example.net'}]";
    let found = warnings(own, Some(relay), &[]);
    assert!(found[0].contains("from https://relay.kinhin.dev to"), "{found:?}");
    let bitbucket = "accounts: [{name: bb, forge: bitbucket, scope: w}]";
    assert_eq!(warnings(bitbucket, Some(bitbucket), &["bb"]), Vec::<String>::new());
}

#[test]
fn the_same_server_spelled_differently_is_no_warning() {
    let same = YAML.replace("https://git.example.com", "HTTPS://GIT.example.com:443/");
    for incoming in [YAML, &same] {
        let found = warnings(incoming, Some(YAML), &["home", "github"]);
        assert_eq!(found, Vec::<String>::new(), "{incoming}");
    }
    let plain = |server: &str| {
        format!("accounts: [{{name: h, forge: gitea, scope: a/b, instance: '{server}', allow_insecure_http: true}}]")
    };
    let (short, long) = (plain("http://h.example.com"), plain("http://h.example.com:80"));
    assert_eq!(warnings(&long, Some(&short), &["h"]), Vec::<String>::new());
    let other = plain("http://h.example.com:443");
    assert_eq!(warnings(&other, Some(&short), &["h"]).len(), 1);
}

/// There is no account to compare with, but a token that is here still goes to the server that the import names.
#[test]
fn a_token_that_outlived_its_account_is_a_warning() {
    let expected = "account home: the token this Mac already stores under that name would be sent to \
                    https://git.example.com";
    assert_eq!(warnings(YAML, None, &["home", "github"]), [expected]);
    assert_eq!(warnings(YAML, None, &[]), Vec::<String>::new());
}
