//! The rows of Swift's checklist about what the machine needs besides a runtime. `SetupStatusComputerTests`.

use std::path::Path;

use kinhin_core::os::SystemOs;
use kinhin_domain::HostSandboxMode;
use kinhin_schema::rpc::DoctorReplyCheck;

use super::*;
use crate::CommandLineTools;
use crate::doctor::script_checks;

const MACOS: OsVersion = OsVersion {
    major: 26,
    minor: 1,
    patch: 2,
};

fn with_tools(found: CommandLineTools, health: RuntimeHealth) -> DoctorReply {
    report(Exam {
        os: HostOs::MacOs,
        config: ConfigFound::Good(Box::new(apple_config(""))),
        command_line_tools: Some(found),
        tart: Some(TartFindings { health, ..tart_found() }),
        ..healthy()
    })
}

fn installed(version: &str) -> CommandLineTools {
    CommandLineTools::Installed {
        version: version.to_owned(),
        system: MACOS,
    }
}

#[test]
fn command_line_tools_are_only_in_the_way_of_an_install() {
    let missing = || RuntimeHealth::Missing {
        tool: "tart".to_owned(),
        fix: "install it".to_owned(),
    };
    for version in ["26.1.0", "26.2", "27"] {
        let detail = format!("version {version} — up to date");
        let reply = with_tools(installed(version), missing());
        assert_eq!(row(&reply, "clt"), (true, detail.as_str(), None));
    }
    for (found, detail) in [
        (
            installed("26.0.9"),
            "version 26.0.9 is older than macOS 26.1.2 — Homebrew will refuse to build",
        ),
        (
            CommandLineTools::Missing,
            "not installed — Homebrew needs it to build from source",
        ),
        (
            CommandLineTools::Unselected,
            "xcode-select points nowhere — reinstall and re-select",
        ),
    ] {
        let reply = with_tools(found.clone(), missing());
        assert_eq!(row(&reply, "clt"), (false, detail, Some("fix_clt")));
        // Nothing has to be built once Tart works.
        let reply = with_tools(found, RuntimeHealth::Ready);
        assert_eq!(row(&reply, "clt"), (true, detail, Some("fix_clt")));
    }
}

fn scripts(os: HostOs, config: &Config, home: &Path) -> Vec<DoctorReplyCheck> {
    script_checks(os, config, &SystemOs, home)
}

/// `testProvisionScriptRow…`: each with what is wrong with it and the key to change.
#[test]
fn a_script_that_no_image_can_be_made_with_is_in_the_way() {
    let home = tempfile::tempdir().unwrap();
    let path = |name: &str| home.path().join(name).display().to_string();
    let config = config("");
    let with = |script: &str| {
        let mut config = config.clone();
        config.docker.as_mut().unwrap().provision_script = Some(script.to_owned());
        let checks = scripts(HostOs::Linux, &config, home.path());
        let reply = report(Exam {
            scripts: checks,
            ..healthy()
        });
        let (ok, detail, action) = row(&reply, "docker-provision-script");
        assert_eq!((ok, action.is_none()), (reply.ready, reply.ready));
        (detail.to_owned(), action.map(str::to_owned))
    };
    let action = || Some("repair_provision_script".to_owned());
    std::fs::write(path("good.sh"), "true\n").unwrap();
    std::fs::write(path("empty.sh"), " \n").unwrap();
    assert_eq!(with("~/good.sh"), (format!("script found: {}", path("good.sh")), None));
    let empty = format!(
        "{} is empty — add commands or remove docker.provision_script from config.yaml",
        path("empty.sh")
    );
    assert_eq!(with("~/empty.sh"), (empty, action()));
    let (detail, found) = with("~/none.sh");
    assert_eq!(found, action());
    assert!(detail.contains(&path("none.sh")), "{detail}");
    let end = " — fix docker.provision_script in config.yaml";
    assert!(detail.ends_with(end), "{detail}");
}

/// Only the scripts of what is used here count, and each once.
#[test]
fn every_key_with_a_script_has_a_row() {
    let home = tempfile::tempdir().unwrap();
    let more = "runtimes: {default: tart}\n\
                tart: {macos: {provision_script: /a}, linux: {provision_script: /b}}\n\
                images: [{name: web, provision_script: /c}, {name: plain}]\n\
                docker: {image: runner, provision_script: /d}\n\
                container: {image: base, provision_script: /e, pools: {same: {}, own: {labels: [own], image: other, \
                provision_script: /f}, off: {labels: [off], image: third, enabled: false, provision_script: /g}}}";
    let mut config = apple_config(more);
    let ids = |os, config: &Config| -> Vec<(String, String)> {
        let rows = scripts(os, config, home.path()).into_iter();
        rows.map(|row| (row.id, row.title)).collect()
    };
    let named = |rows: &[(&str, &str)]| -> Vec<(String, String)> {
        let rows = rows.iter();
        rows.map(|(id, title)| ((*id).to_owned(), format!("{title} provision script")))
            .collect()
    };
    let docker = ("docker-provision-script", "Docker");
    let containers = [
        ("container-provision-script", "Container"),
        ("container-provision-script-own", "Container pool own"),
    ];
    let vms = [
        ("tart-macos-provision-script", "macOS VM"),
        ("tart-linux-provision-script", "Linux VM"),
        ("image-provision-script-web", "Image web"),
    ];
    let all = [&vms[..], &[docker], &containers].concat();
    assert_eq!(ids(HostOs::MacOs, &config), named(&all));
    assert_eq!(ids(HostOs::Linux, &config), named(&[docker]));
    config.tart_enabled = false;
    config.docker.as_mut().unwrap().enabled = false;
    assert_eq!(ids(HostOs::MacOs, &config), named(&containers));

    let rows = scripts(HostOs::MacOs, &config, home.path());
    let keys: Vec<_> = rows
        .iter()
        .filter_map(|row| row.detail.split(" — fix ").nth(1))
        .collect();
    assert_eq!(
        keys,
        [
            "container.provision_script in config.yaml",
            "container.pools.own.provision_script in config.yaml"
        ]
    );
}

#[test]
fn a_key_that_names_no_script_has_no_row() {
    let home = tempfile::tempdir().unwrap();
    let more = "runtimes: {default: tart}\ntart: {linux: {provision_script: /b}}\ncontainer: {image: base}";
    let rows = scripts(HostOs::MacOs, &apple_config(more), home.path());
    let ids: Vec<_> = rows.iter().map(|row| row.id.as_str()).collect();
    assert_eq!(ids, ["tart-linux-provision-script"]);
}

/// `testHostAgentRow…`
#[test]
fn a_missing_host_agent_can_be_installed() {
    let route = "runtimes: {routes: [{pattern: a/b, runtime: host, consent: true, isolation: none}]}";
    let with = |refusal: Option<&str>, has_agents| {
        report(Exam {
            config: ConfigFound::Good(Box::new(config(route))),
            isolation: IsolationFindings {
                host: Some(HostFindings {
                    mode: HostSandboxMode::Unisolated,
                    refusal: refusal.map(str::to_owned),
                    has_agents,
                }),
                ..IsolationFindings::default()
            },
            ..healthy()
        })
    };
    let ready = "installed — host routes run repo code directly on this machine";
    assert_eq!(row(&with(None, Ok(true)), "host-agent"), (true, ready, None));
    let missing = "not all runner agents that the host routes need are installed";
    let action = Some("install_host_agent");
    assert_eq!(row(&with(None, Ok(false)), "host-agent"), (false, missing, action));
    let refused = with(Some("no user for it"), Ok(true));
    assert_eq!(row(&refused, "host-agent"), (false, "no user for it", None));
    assert!(report(healthy()).checks.iter().all(|check| check.id != "host-agent"));
}
