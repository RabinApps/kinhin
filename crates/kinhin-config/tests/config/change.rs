//! Which changes of a file may be saved while something is wrong with it.

use kinhin_config::{Config, ConfigError, Facts, check_change, outline};
use kinhin_domain::{HostOs, InstanceNaming};

use crate::support::{Disk, host};

fn with_facts<T>(os: HostOs, check: impl FnOnce(&Facts) -> T) -> T {
    check(&Facts {
        host: host(os),
        naming: &InstanceNaming::default(),
        home: "/home/me",
        support_directory: "/home/me/.local/share/kinhin",
        time_zone: "UTC",
        probe: &Disk::default(),
    })
}

fn change_on(os: HostOs, old: &str, new: &str) -> Result<(), String> {
    with_facts(os, |facts| check_change(old, new, facts)).map_err(|error: ConfigError| error.to_string())
}

fn change(old: &str, new: &str) -> Result<(), String> {
    change_on(HostOs::MacOs, old, new)
}

const GITHUB: &str = "{name: github, forge: github, scope: acme/api}";

#[test]
fn a_setup_goes_on_one_step_at_a_time() {
    let steps = [
        "accounts: []\n".to_owned(),
        format!("accounts: [{GITHUB}]\n"),
        format!("accounts: [{GITHUB}]\nmax_runners: 4\n"),
        format!("accounts: [{GITHUB}]\nmax_runners: 4\ndocker: {{image: i}}\n"),
    ];
    for pair in steps.windows(2) {
        assert_eq!(change_on(HostOs::Linux, &pair[0], &pair[1]), Ok(()), "{}", pair[1]);
    }
    // Once it loads, it stays that way.
    let back = change_on(HostOs::Linux, &steps[3], &steps[2]).unwrap_err();
    assert!(back.contains("add a docker: section"), "{back}");
}

/// `(the file, what it becomes, what is said about it)`
#[test]
fn a_new_problem_is_refused_and_is_the_one_that_is_told() {
    for (old, new, expected) in [
        // A file that loads, or that nobody can read, has no known problems.
        ("max_runners: 2", "max_runners: 0", "max_runners must be"),
        ("a: [", "max_runners: 0", "max_runners must be"),
        ("max_runners: x", "nope: 1", "unknown key"),
        // What cannot be read never gets in.
        ("nope: 1", "nope: [", "not valid YAML"),
        ("nope: 1", "nope: 1\nmax_runners: x", "max_runners"),
        ("nope: 1", "", "Mapping"),
        // The new one is told, not the old one.
        ("repo: a/b", "repo: a/b\nmax_runners: 0", "max_runners must be"),
        ("nope: 1", "nope: 1\nmoar: 1", "moar"),
        ("version: 0", "version: 0\nreserve: {cpu: -1}", "reserve"),
        (
            "accounts: [{name: a, forge: x}]",
            "accounts: [{name: a, forge: x}, {name: b, forge: y}]",
            "account 'b'",
        ),
        // A section that changed can have more than one thing wrong with it.
        (
            "docker: {image: ''}",
            "docker: {image: '', cpus: 0}",
            "docker.image must not be empty",
        ),
        (
            "docker: {image: i, enabled: false}\nruntimes: {default: nope}",
            "runtimes: {default: nope}",
            "unknown runtime",
        ),
    ] {
        let why = change(old, new).unwrap_err();
        assert!(why.contains(expected), "{new}: {why}");
    }
}

#[test]
fn what_was_wrong_before_can_stay() {
    let gitlab = |name: &str| format!("{{name: {name}, forge: gitlab, scope: a/b}}");
    let kept = format!("vm: {{ephemeral: false}}\naccounts: [{}]\n", gitlab("a"));
    let host = "runtimes: {routes: [{pattern: a/b, runtime: host, consent: true}]}\n\
                accounts: [{name: a, forge: github, scope: acme}]\n";
    for old in [
        "repo: a/b\ngitea: {}\nprovision_script: x\nstrict_runners_per_vm: 1\n",
        "version: 0\n",
        "nope: 1\nmoar: 2\n",
        "accounts: [{name: a, forge: x}, {forge: y}]\n",
        "docker: {image: ''}\n",
        "warm_pool: 2\nimage_min_idle: 1\nmax_runners: 2\n",
        "tasks: [{name: a, schedule: {cron: x}}]\n",
        "tart_home: x\n",
        &kept,
        host,
    ] {
        assert!(change("{}", old).is_err(), "{old}");
        assert_eq!(change(old, &format!("{old}poll_interval: 30\n")), Ok(()), "{old}");
    }
    // Each account counts by itself.
    let second = kept.replace("]\n", &format!(", {}]\n", gitlab("b")));
    assert!(change(&kept, &second).unwrap_err().contains("account 'b'"));
    let second = host.replace("}]\n", "}, {name: b, forge: github, scope: other}]\n");
    let why = change(
        host,
        &second.replace("true}, {name: b, forge: github, scope: other}]", "true}]"),
    );
    assert!(why.unwrap_err().contains("account 'b'"));
}

#[test]
fn one_of_several_problems_can_be_solved() {
    let old = "nope: 1\nmoar: 2\nrepo: a/b\nmax_runners: 0\ndocker: {image: ''}\n";
    let lines: Vec<&str> = old.lines().collect();
    for gone in &lines {
        assert_eq!(change(old, &old.replace(&format!("{gone}\n"), "")), Ok(()), "{gone}");
    }
}

#[test]
fn what_is_good_in_a_wrong_file_is_known() {
    let outline = |text: &str| -> Option<Config> { with_facts(HostOs::Linux, |facts| outline(text, facts)) };
    let text =
        format!("accounts: [{GITHUB}, {{name: b, forge: x}}]\ndocker: {{image: mine, cpus: 0}}\nmax_runners: 5\n");
    let config = outline(&text).unwrap();
    assert_eq!(config.accounts.len(), 1);
    assert_eq!((config.docker, config.fleet.max_runners), (None, 5));
    assert_eq!(outline("accounts: ["), None);
}
