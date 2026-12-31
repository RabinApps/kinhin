//! `SetupStatusComputerTests`, `DoctorReportTests` and `AuthStatusReportTests`, for what this doctor looks at.

use std::collections::BTreeMap;

use kinhin_config::{Facts, Machine, load};
use kinhin_domain::{HostFacts, InstanceNaming, LinuxPlatform, OsVersion, RuntimeHealth};
use kinhin_runtimes::{DockerVersions, NetworkOverlap};
use kinhin_schema::rpc::{DoctorReplyCapacity, SetupProblem};

use super::*;
use crate::ImageFound;
use crate::TartImage;

mod sections;
mod setup;

const ACCOUNT: &str = "{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
const DOCKER: &str = "docker: {image: runner, cpus: 2, memory_gb: 4, max_slots: 20, platform: linux/amd64}";
const PREPARE: &str = "kinhin image prepare --docker --target runner";

pub(crate) fn config_with(os: HostOs, accounts: &str, more: &str) -> Config {
    let facts = Facts {
        host: HostFacts {
            os,
            arch: HostArch::Arm64,
            memory_gb: 64,
            os_version: OsVersion {
                major: 26,
                minor: 0,
                patch: 0,
            },
        },
        naming: &InstanceNaming::default(),
        home: "/home/me",
        support_directory: "/home/me/kinhin",
        time_zone: "UTC",
        probe: &Machine,
    };
    let text = format!("accounts: [{accounts}]\n{more}\n");
    load(&text, &facts).unwrap().config
}

pub(super) fn config(more: &str) -> Config {
    config_with(HostOs::Linux, ACCOUNT, &format!("{DOCKER}\nmax_runners: 10\n{more}"))
}

fn tokens(state: TokenState) -> TokenFindings {
    TokenFindings {
        place: "the token file",
        item: "stored item",
        accounts: BTreeMap::from([("gitea".to_owned(), state)]),
        forges: BTreeMap::new(),
        alerts: BTreeMap::new(),
    }
}

/// A copy of kinhin with these warnings.
fn copy(warnings: &[&str]) -> DoctorReplyInstall {
    DoctorReplyInstall {
        missing_daemon_binary: None,
        path: "/usr/bin/kinhin".to_owned(),
        path_copies: None,
        source: "deb".to_owned(),
        version: "1.2.3".to_owned(),
        warnings: warnings.iter().copied().map(str::to_owned).collect(),
    }
}

/// A machine on which nothing is in the way.
pub(super) fn healthy() -> Exam {
    Exam {
        os: HostOs::Linux,
        host: HostResources {
            logical_cores: 16,
            memory_gb: 64,
            free_disk_gb: 500,
            arch: HostArch::X86_64,
        },
        path: "/config.yaml".to_owned(),
        config: ConfigFound::Good(Box::new(config(""))),
        no_fleet: None,
        file_problem: None,
        command_line_tools: None,
        scripts: Vec::new(),
        daemon_task: None,
        install: Some(copy(&[])),
        docker: DockerFindings {
            is_installed: true,
            health: Some(RuntimeHealth::Ready),
            image: Some(ImageFound::Yes("amd64".to_owned())),
            versions: None,
            has_sandbox: None,
        },
        container: None,
        hyperv: None,
        tart: None,
        toolchain_cache: None,
        toolchain_cache_path: "/cache".to_owned(),
        storage: Vec::new(),
        images: Some(ImageFindings {
            installed: BTreeMap::new(),
            is_complete: true,
        }),
        stuck: Vec::new(),
        container_budget: None,
        isolation: IsolationFindings::default(),
        tokens: tokens(TokenState::Stored),
        token_checks: None,
    }
}

/// A config of a Mac.
pub(crate) fn apple_config(more: &str) -> Config {
    config_with(HostOs::MacOs, ACCOUNT, more)
}

/// Apple's `container` with everything it needs.
pub(crate) fn container_found() -> ContainerFindings {
    ContainerFindings {
        program: Some("/opt/homebrew/bin/container".into()),
        health: RuntimeHealth::Ready,
        blocked: None,
        has_kernel: true,
        missing_images: Some(Ok(Vec::new())),
    }
}

/// Tart with everything it needs.
pub(crate) fn tart_found() -> TartFindings {
    TartFindings {
        program: Some("/opt/homebrew/bin/tart".into()),
        health: RuntimeHealth::Ready,
        blocked: None,
        has_softnet: true,
        image: Some(Ok(TartImage::Local)),
        base: None,
        named: BTreeMap::new(),
        overlaps: Vec::new(),
    }
}

fn row<'a>(reply: &'a DoctorReply, id: &str) -> (bool, &'a str, Option<&'a str>) {
    let row = reply.checks.iter().find(|check| check.id == id).unwrap();
    (row.ok, &row.detail, row.action.as_deref())
}

#[test]
fn a_machine_with_everything_is_ready() {
    let reply = report(healthy());
    assert!(reply.ready);
    let ids: Vec<_> = reply.checks.iter().map(|check| check.id.as_str()).collect();
    assert_eq!(
        ids,
        [
            "arch",
            "config",
            "daemon",
            "account-token-gitea",
            "docker-cli",
            "docker-image"
        ]
    );
    assert!(reply.checks.iter().all(|check| check.ok));
    assert_eq!(row(&reply, "arch").1, "16 cores · 64 GB RAM · 500 GB free disk");
    let config = row(&reply, "config").1;
    assert!(
        config.starts_with("gitea: acme/api @ https://git.example.com · labels: "),
        "{config}"
    );
    assert_eq!(reply.checks[3].title, "Gitea token stored (gitea)");
    assert!(!reply.host.arm64);
    assert_eq!(
        (reply.host.logical_cores, reply.host.memory_gb, reply.host.free_disk_gb),
        (16, 64, 500)
    );
    assert_eq!((reply.disk_pressure, reply.token_checks), (None, None));
    assert_eq!((reply.alerts, reply.setup_problem), (None, None));
}

/// Of a fleet on a Mac the config's labels name the VM. Elsewhere nothing registers with those.
#[test]
fn the_labels_are_those_of_the_runners() {
    let labels = |os| {
        let more = format!("{DOCKER}\nlabels: [kinhin, macos, arm64]");
        let reply = report(Exam {
            os,
            config: ConfigFound::Good(Box::new(config_with(os, ACCOUNT, &more))),
            ..healthy()
        });
        row(&reply, "config").1.rsplit_once(": ").unwrap().1.to_owned()
    };
    assert_eq!(labels(HostOs::MacOs), "kinhin,macos,arm64");
    for os in [HostOs::Linux, HostOs::Windows] {
        let labels = labels(os);
        let labels: Vec<_> = labels.split(',').collect();
        assert!(labels.contains(&"kinhin"), "{labels:?}");
        assert!(!labels.contains(&"macos") && !labels.contains(&"arm64"), "{labels:?}");
    }
}

/// `DoctorReportTests`: a webhook that can tell nobody is in the way.
#[test]
fn a_webhook_without_its_token_is_not_ready() {
    let hook = "alerts: {enabled: true, webhooks: [{name: ops, url: 'https://hooks.example.com/x', \
                headers_keychain: ops}]}";
    for (state, ready) in [(TokenState::Stored, true), (TokenState::Missing, false)] {
        let mut exam = healthy();
        exam.config = ConfigFound::Good(Box::new(config(hook)));
        exam.tokens.alerts = BTreeMap::from([("ops".to_owned(), state)]);
        let reply = report(exam);
        assert_eq!((reply.ready, reply.alerts.unwrap().ok), (ready, ready));
    }
}

/// What nobody looked at is named, so that a client cannot take it for good.
#[test]
fn what_is_not_checked_is_named() {
    let names = |os| report(Exam { os, ..healthy() }).not_checked;
    let cache = &["toolchainCache"][..];
    assert_eq!(names(HostOs::Linux), cache);
    assert_eq!(names(HostOs::Windows), cache);
    assert_eq!(names(HostOs::MacOs), cache);

    // Without a config nobody knows which runtimes to ask, nor what a Mac should have.
    let blind = |os| {
        let exam = Exam {
            os,
            config: ConfigFound::Missing,
            images: None,
            ..healthy()
        };
        report(exam).not_checked
    };
    let usual = [
        "imagePrune",
        "imageTotalGB",
        "storage",
        "security",
        "hostRuntime",
        "toolchainCache",
    ];
    let all_there = [
        "imagePrune",
        "imageTotalGB",
        "storage",
        "container",
        "softnet",
        "tartBaseImage",
        "security",
        "hostRuntime",
        "toolchainCache",
    ];
    assert_eq!(blind(HostOs::Linux), usual);
    assert_eq!(blind(HostOs::MacOs), all_there);
}

/// How kinhin was installed is advice: a machine with an old copy too many can still run jobs.
#[test]
fn the_copy_of_kinhin_does_not_decide_whether_the_machine_is_ready() {
    let reply = report(Exam {
        install: Some(copy(&["more than one kinhin"])),
        ..healthy()
    });
    assert_eq!(reply.install.unwrap().warnings, ["more than one kinhin"]);
    assert!(reply.ready);
    let reply = report(Exam {
        install: None,
        ..healthy()
    });
    assert_eq!((reply.ready, reply.install), (true, None));
    assert!(reply.not_checked.iter().any(|name| name == "install"));
}

#[test]
fn only_a_mac_needs_a_certain_processor() {
    for (os, arch, title, ok) in [
        (HostOs::MacOs, HostArch::Arm64, "Apple Silicon Mac", true),
        (HostOs::MacOs, HostArch::X86_64, "Apple Silicon Mac", false),
        (HostOs::Linux, HostArch::X86_64, "Linux host", true),
        (HostOs::Windows, HostArch::Arm64, "Windows host", true),
    ] {
        let mut exam = healthy();
        exam.os = os;
        exam.host.arch = arch;
        let reply = report(exam);
        assert_eq!((reply.checks[0].title.as_str(), reply.checks[0].ok), (title, ok));
        assert_eq!(reply.host.arm64, arch == HostArch::Arm64);
    }
}

#[test]
fn without_a_config_nothing_else_is_asked_of_it() {
    for (config, detail, action) in [
        (ConfigFound::Missing, "not created yet", "create_config"),
        (
            ConfigFound::Invalid("bad indentation".to_owned()),
            "/config.yaml (invalid): bad indentation",
            "create_config",
        ),
        (
            ConfigFound::Template,
            "template created — add an account in /config.yaml",
            "edit_config",
        ),
    ] {
        let reply = report(Exam {
            config,
            no_fleet: Some(Gap {
                problem: SetupProblem::ConfigMissing,
                reason: "no config".to_owned(),
            }),
            ..healthy()
        });
        assert!(!reply.ready && !reply.auth.all_good);
        assert_eq!(reply.setup_problem, Some(SetupProblem::ConfigMissing));
        assert_eq!(row(&reply, "config"), (false, detail, Some(action)));
        assert_eq!(row(&reply, "daemon"), (false, "no config", None));
        assert_eq!(reply.checks.len(), 3);
        assert_eq!((reply.security, reply.host_runtime), (None, None));
        let unknown = ["hostRuntime", "security", "storage"].map(str::to_owned);
        assert!(unknown.iter().all(|name| reply.not_checked.contains(name)));
        assert_eq!(
            (reply.docker, reply.capacity, reply.auth.accounts),
            (None, None, vec![])
        );
    }
}

#[test]
fn an_account_needs_a_token() {
    for (state, detail, checked, action) in [
        (
            TokenState::Stored,
            "stored in the token file · scope: acme/api",
            (true, "stored in the token file"),
            Some("replace_account_token"),
        ),
        (
            TokenState::Missing,
            "no token stored — run: kinhin auth set --account gitea",
            (
                false,
                "a token for acme/api is required (kinhin auth set --account gitea)",
            ),
            Some("enter_account_token"),
        ),
        (
            TokenState::Unreadable("locked".to_owned()),
            "locked",
            (false, "locked"),
            None,
        ),
    ] {
        let is_stored = state == TokenState::Stored;
        let reply = report(Exam {
            tokens: tokens(state),
            ..healthy()
        });
        let account = &reply.auth.accounts[0];
        assert_eq!((account.detail.as_str(), account.stored), (detail, is_stored));
        assert_eq!((reply.ready, reply.auth.all_good), (is_stored, is_stored));
        assert_eq!(row(&reply, "account-token-gitea"), (checked.0, checked.1, action));
    }
    // One that was not looked for is not there.
    let mut exam = healthy();
    exam.tokens.accounts.clear();
    assert!(!report(exam).ready);
}

#[test]
fn each_forge_has_a_row() {
    let accounts = "{name: work, forge: gitea, scope: acme/web, instance: 'https://a.example.com'}, \
                    {name: gitea, forge: gitea, scope: acme/api, instance: 'https://b.example.com'}, \
                    {name: codeberg, forge: forgejo, scope: acme/app, instance: 'https://codeberg.org'}, \
                    {name: hub, forge: github, scope: acme/hub}";
    let mut exam = healthy();
    exam.config = ConfigFound::Good(Box::new(config_with(HostOs::Linux, accounts, DOCKER)));
    exam.tokens.accounts = BTreeMap::from([
        ("gitea".to_owned(), TokenState::Stored),
        ("codeberg".to_owned(), TokenState::Unreadable("locked".to_owned())),
        ("hub".to_owned(), TokenState::Stored),
    ]);
    let rows = report(exam).auth.forges;
    let rows = rows
        .iter()
        .map(|row| (row.id.as_str(), row.detail.as_str(), row.stored));
    // The account with the name of its forge comes before the first one.
    assert_eq!(
        rows.collect::<Vec<_>>(),
        [
            ("github", "stored in the token file · scope: acme/hub", true),
            (
                "gitlab",
                "no token stored — add a gitlab account to config.yaml, then run: kinhin auth set --account NAME",
                false
            ),
            (
                "gitea",
                "stored in the token file · scope: acme/api @ https://b.example.com",
                true
            ),
            ("forgejo", "locked", false),
            (
                "buildkite",
                "no token stored — add a buildkite account to config.yaml, then run: kinhin auth set --account NAME",
                false
            ),
            (
                "azuredevops",
                "no token stored — add an azuredevops account to config.yaml, then run: kinhin auth set --account NAME",
                false
            ),
            (
                "bitbucket",
                "no token stored — add a bitbucket account to config.yaml, then run: kinhin auth set --account NAME",
                false
            ),
            ("kinhin-relay", "not signed in — run: kinhin auth relay", false),
        ]
    );
}

#[test]
fn a_forge_without_an_account_says_what_to_add() {
    let mut exam = healthy();
    exam.config = ConfigFound::Missing;
    exam.tokens.forges = BTreeMap::from([("forgejo", TokenState::Stored)]);
    let rows = report(exam).auth.forges;
    let details: Vec<_> = rows.iter().map(|row| row.detail.as_str()).collect();
    assert_eq!(
        details,
        [
            "no token stored — add a github account to config.yaml, then run: kinhin auth set",
            "no token stored — add a gitlab account to config.yaml, then run: kinhin auth set --account NAME",
            "no token stored — add a gitea account to config.yaml, then run: kinhin auth set --account NAME",
            "stored in the token file — add a forgejo account to config.yaml to use it",
            "no token stored — add a buildkite account to config.yaml, then run: kinhin auth set --account NAME",
            "no token stored — add an azuredevops account to config.yaml, then run: kinhin auth set --account NAME",
            "no token stored — add a bitbucket account to config.yaml, then run: kinhin auth set --account NAME",
            "not signed in — run: kinhin auth relay",
        ]
    );
    assert!(rows.iter().all(|row| !row.configured && row.scope.is_none()));

    let missing = report(Exam {
        tokens: tokens(TokenState::Missing),
        ..healthy()
    });
    let gitea = &missing.auth.forges[2];
    assert_eq!(gitea.detail, "no token stored — run: kinhin auth set --account gitea");
    assert_eq!(
        (gitea.scope.as_deref(), gitea.instance.as_deref(), gitea.configured),
        (Some("acme/api"), Some("https://git.example.com"), true)
    );
}

#[test]
fn a_machine_of_a_relay_signs_in_again() {
    let accounts = "{name: relay, forge: kinhin-relay, scope: m-1}";
    let mut exam = healthy();
    exam.config = ConfigFound::Good(Box::new(config_with(HostOs::Linux, accounts, DOCKER)));
    exam.tokens.accounts.clear();
    let auth = report(exam).auth;
    let hint = "no token stored — run: kinhin auth relay --account relay";
    assert_eq!(auth.accounts[0].detail, hint);
    assert_eq!(auth.forges.last().unwrap().detail, hint);
}

#[test]
fn a_refused_token_is_in_the_way() {
    let config = config("");
    let account = &config.accounts[0];
    let good = probed(account, Ok(()));
    assert_eq!(
        (good.message.as_str(), good.fix.as_deref(), good.ok),
        ("Token works against acme/api @ https://git.example.com", None, true)
    );
    let bad = probed(account, Err("401".to_owned()));
    assert_eq!(
        (bad.message.as_str(), bad.fix.as_deref(), bad.ok),
        (
            "Token check failed: 401",
            Some("kinhin auth set --account gitea"),
            false
        )
    );
    for (checks, ready) in [(vec![good.clone()], true), (vec![good, bad], false)] {
        let reply = report(Exam {
            token_checks: Some(checks.clone()),
            ..healthy()
        });
        assert_eq!((reply.ready, reply.token_checks), (ready, Some(checks)));
    }
}

#[test]
fn docker_has_to_work() {
    let missing = || RuntimeHealth::Missing {
        tool: "docker".to_owned(),
        fix: "install it".to_owned(),
    };
    let broken = RuntimeHealth::Broken("start it".to_owned());
    let slow = RuntimeHealth::TimedOut("it is slow".to_owned());
    for (os, health, state, fix, detail, action) in [
        (
            HostOs::Linux,
            missing(),
            "missing",
            "install it",
            "jobs on this Linux host run in Docker, which is not installed",
            Some("install_docker"),
        ),
        (
            HostOs::Windows,
            missing(),
            "missing",
            "install it",
            "jobs on this Windows PC run in Docker, which is not installed",
            Some("install_docker"),
        ),
        (
            HostOs::MacOs,
            missing(),
            "missing",
            "install it",
            "the docker CLI is required for Linux container runners (Docker Desktop, OrbStack, or colima)",
            Some("install_docker"),
        ),
        (HostOs::Linux, broken, "broken", "start it", "start it", None),
        (HostOs::Linux, slow, "broken", "it is slow", "it is slow", None),
    ] {
        let mut exam = healthy();
        exam.os = os;
        exam.docker.health = Some(health);
        exam.docker.image = None;
        let reply = report(exam);
        assert!(!reply.ready);
        assert_eq!(row(&reply, "docker-cli"), (false, detail, action));
        assert_eq!(
            row(&reply, "docker-image"),
            (
                false,
                "run after the Docker daemon is reachable",
                Some("prepare_docker_image")
            )
        );
        let docker = reply.docker.unwrap();
        assert_eq!(
            (
                docker.ok,
                docker.state.as_str(),
                docker.fix.as_deref(),
                docker.image_found
            ),
            (false, state, Some(fix), false)
        );
    }
}

#[test]
fn the_image_has_to_be_there_and_to_fit() {
    let mismatch = format!("image is arm64 but docker.platform is linux/amd64: {PREPARE}");
    for (image, ok, fix, detail) in [
        (ImageFound::Yes("amd64".to_owned()), true, None, "image 'runner' found"),
        // Docker does not say what it is for.
        (ImageFound::Yes(String::new()), true, None, "image 'runner' found"),
        (
            ImageFound::Yes("arm64".to_owned()),
            false,
            Some(mismatch.as_str()),
            "image 'runner' is arm64 but docker.platform is linux/amd64 — run image prepare",
        ),
        (ImageFound::No, false, Some(PREPARE), "image 'runner' not local yet"),
        (
            ImageFound::Unknown("timed out".to_owned()),
            false,
            Some("could not look for image 'runner': timed out"),
            "could not look for image 'runner': timed out",
        ),
    ] {
        let mut exam = healthy();
        exam.docker.image = Some(image.clone());
        let reply = report(exam);
        assert_eq!(reply.ready, ok);
        let action = (!ok).then_some("prepare_docker_image");
        assert_eq!(row(&reply, "docker-image"), (ok, detail, action));
        let docker = reply.docker.unwrap();
        assert_eq!((docker.ok, docker.state.as_str()), (true, "ready"));
        assert_eq!(docker.fix.as_deref(), fix);
        let architecture = match image {
            ImageFound::Yes(name) => (true, Some(name).filter(|name| !name.is_empty())),
            ImageFound::No | ImageFound::Unknown(_) => (false, None),
        };
        assert_eq!((docker.image_found, docker.image_architecture), architecture);
    }
}

#[test]
fn emulation_and_known_escapes_are_noted() {
    let mut exam = healthy();
    exam.host.arch = HostArch::Arm64;
    exam.docker.versions = Some(DockerVersions {
        desktop: None,
        runc: Some("1.1.12".to_owned()),
    });
    exam.config = ConfigFound::Good(Box::new(config_with(
        HostOs::Linux,
        ACCOUNT,
        &DOCKER.replace("max_slots", "runtime_sandbox: gvisor, max_slots"),
    )));
    exam.docker.has_sandbox = Some(false);
    let reply = report(exam);
    let image = row(&reply, "docker-image").1;
    assert_eq!(
        image,
        format!("image 'runner' found · {}", LinuxPlatform::EMULATION_NOTICE)
    );
    let docker = reply.docker.unwrap();
    assert_eq!(docker.note.as_deref(), Some(LinuxPlatform::EMULATION_NOTICE));
    let security = reply.security.unwrap();
    assert!(
        security.ok
            && security
                .warnings
                .concat()
                .starts_with("runc 1.1.12 has known container escapes")
    );
    assert_eq!(docker.versions.unwrap().runc.as_deref(), Some("1.1.12"));
    assert_eq!(
        (docker.runtime_sandbox.as_deref(), docker.sandbox_found),
        (Some("gvisor"), Some(false))
    );
}

/// kinhin makes images for Windows too, but not those of Microsoft.
#[test]
fn an_image_of_microsoft_has_to_be_pulled() {
    const NAME: &str = "mcr.microsoft.com/windows/servercore:ltsc2022";
    let pull = format!("docker pull {NAME}");
    let mismatch = format!("image is arm64 but docker.platform is windows/amd64: {pull}");
    let other = format!("image '{NAME}' is arm64 but docker.platform is windows/amd64 — pull the right one");
    let (found, missing) = (format!("image '{NAME}' found"), format!("image '{NAME}' not local yet"));
    for (image, ok, fix, detail) in [
        (ImageFound::Yes("amd64".to_owned()), true, None, &*found),
        (
            ImageFound::Yes("arm64".to_owned()),
            false,
            Some(mismatch.as_str()),
            &*other,
        ),
        (ImageFound::No, false, Some(&*pull), &*missing),
    ] {
        let mut exam = healthy();
        exam.os = HostOs::Windows;
        // Windows on ARM runs them too, and the note about emulation is one for Linux.
        exam.host.arch = HostArch::Arm64;
        exam.docker.image = Some(image);
        exam.config = ConfigFound::Good(Box::new(config_with(
            HostOs::Windows,
            "{name: main, forge: github, scope: acme/api}",
            &DOCKER.replace("linux/amd64", "windows/amd64").replace("runner", NAME),
        )));
        let reply = report(exam);
        assert_eq!(row(&reply, "docker-image"), (ok, detail, None));
        let docker = reply.docker.unwrap();
        assert_eq!((docker.fix.as_deref(), docker.note), (fix, None));
    }
}

#[test]
fn docker_desktop_needs_memory() {
    for (os, memory_gb, reason) in [
        (HostOs::Windows, 4, None),
        (
            HostOs::Windows,
            3,
            Some("Docker Desktop needs at least 4 GB of RAM (this PC has 3 GB)."),
        ),
        (HostOs::Linux, 3, None),
    ] {
        let mut exam = healthy();
        exam.os = os;
        exam.host.memory_gb = memory_gb;
        let found = report(exam).docker_availability;
        assert_eq!(
            (found.supported, found.reason.as_deref(), found.installed),
            (reason.is_none(), reason, true)
        );
    }
}

fn capacity(cores: u32, memory_gb: u32, free_disk_gb: u32, more: &str) -> DoctorReplyCapacity {
    let mut exam = healthy();
    exam.host.logical_cores = cores;
    exam.host.memory_gb = memory_gb;
    exam.host.free_disk_gb = free_disk_gb;
    exam.config = ConfigFound::Good(Box::new(config(more)));
    report(exam).capacity.unwrap()
}

/// `CapacityTests`. 2 cores and 4 GB of memory are kept for the machine.
#[test]
fn the_scarcest_resource_limits_the_containers() {
    for ((cores, memory, disk), instances, limit, fits) in [
        ((8, 64, 500), 3, "cpu (need 2 cores per instance, 6 usable)", true),
        ((64, 16, 500), 3, "memory (need 4 GB per instance, 12 GB usable)", true),
        ((64, 128, 17), 2, "free disk (8 GB per instance, 17 GB free)", true),
        ((3, 64, 500), 0, "cpu (need 2 cores per instance, 1 usable)", false),
        ((1, 2, 500), 0, "cpu (need 2 cores per instance, 0 usable)", false),
        // max_runners
        ((64, 128, 500), 10, "cpu (need 2 cores per instance, 62 usable)", true),
    ] {
        let found = capacity(cores, memory, disk, "");
        assert_eq!((found.max_concurrent, found.fits), (instances, fits), "{limit}");
        assert_eq!(found.binding_constraint, limit);
    }
    // A container without a size needs no disk.
    let found = capacity(8, 64, 0, "disk_gb: 0");
    assert_eq!(found.max_concurrent, 3);
}

#[test]
fn a_strict_account_gets_one_runner_per_container() {
    let slots = |more| {
        let found = capacity(8, 64, 500, more);
        (found.job_slots, found.runners_per_vm_ignored)
    };
    assert_eq!(slots("runners_per_vm: 2\nisolation: shared"), (6, false));
    assert_eq!(slots("runners_per_vm: 2\nisolation: strict"), (3, true));
    assert_eq!(slots("runners_per_vm: 1"), (3, false));
}

/// `testDoctorReportsTheRunnersTheJobSlotsAndWhatHoldsThemDown`, `testDoctorHoldsALinuxTartFleetAtOne`
#[test]
fn strict_runners_share_a_macos_vm_only() {
    let linux = "\nbase_image: 'ghcr.io/cirruslabs/ubuntu:latest'\nmax_runners: 2";
    for (more, slots, is_ignored) in [("", 4, false), (linux, 2, true)] {
        let mut exam = healthy();
        exam.os = HostOs::MacOs;
        let more = format!("runners_per_vm: 2{more}");
        exam.config = ConfigFound::Good(Box::new(config_with(HostOs::MacOs, ACCOUNT, &more)));
        let found = report(exam).capacity.unwrap();
        assert_eq!((found.job_slots, found.runners_per_vm_ignored), (slots, is_ignored));
    }
}

/// What `kinhin status` shows without a daemon.
#[test]
fn only_a_vm_says_how_much_memory_it_has() {
    let host = healthy().host;
    let mac = config_with(HostOs::MacOs, ACCOUNT, "runners_per_vm: 3");
    let found = room(HostOs::MacOs, &mac, &host).unwrap();
    assert_eq!((found.runners_each, found.vm_memory_gb), (3, Some(mac.vm.memory_gb)));
    let found = room(HostOs::Linux, &config(""), &host).unwrap();
    assert_eq!((found.runners_each, found.vm_memory_gb), (1, None));
}

const HYPERV: &str = "hyperv: {image: 'C:\\base.vhdx', max_slots: 1}";

#[test]
fn hyper_v_vms_count_with_their_size() {
    let host = healthy().host;
    let windows = config_with(HostOs::Windows, ACCOUNT, HYPERV);
    let found = room(HostOs::Windows, &windows, &host).unwrap();
    assert_eq!(found.capacity.max_concurrent, 1);
    // The file is from another machine.
    assert_eq!(room(HostOs::Linux, &windows, &host), None);
}

#[test]
fn hyper_v_and_its_password_have_a_row_each() {
    let rows = |health, password| {
        let mut exam = healthy();
        exam.hyperv = Some(HyperVFindings { health, password });
        let rows = report(exam).checks.into_iter();
        let rows = rows.filter(|row| row.id.starts_with("hyperv"));
        rows.map(|row| (row.ok, row.detail)).collect::<Vec<_>>()
    };
    let good = rows(RuntimeHealth::Ready, TokenState::Stored);
    assert_eq!(good.iter().map(|row| row.0).collect::<Vec<_>>(), [true, true]);
    let missing = RuntimeHealth::Missing {
        tool: "Hyper-V".to_owned(),
        fix: "turn it on".to_owned(),
    };
    let command = "not stored — run: kinhin auth set --hyperv";
    assert_eq!(
        rows(missing, TokenState::Missing),
        [(false, "turn it on".to_owned()), (false, command.to_owned())]
    );
    for bad in [RuntimeHealth::Broken, RuntimeHealth::TimedOut] {
        assert_eq!(
            rows(bad("no switch".to_owned()), TokenState::Unreadable("locked".to_owned())),
            [(false, "no switch".to_owned()), (false, "locked".to_owned())]
        );
    }
}

#[test]
fn a_full_disk_is_reported() {
    let pressure = |free| {
        let mut exam = healthy();
        exam.host.free_disk_gb = free;
        report(exam).disk_pressure
    };
    assert_eq!(pressure(18), None);
    let found = pressure(17).unwrap();
    assert_eq!(
        (
            found.free_gb,
            found.instance_disk_gb,
            found.reserve_gb,
            found.runtime.as_str()
        ),
        (17, 8, 10, "docker")
    );
}

#[test]
fn a_config_without_docker_has_no_docker_in_it() {
    for more in ["", "docker: {enabled: false, image: runner}"] {
        let mut exam = healthy();
        exam.os = HostOs::MacOs;
        exam.config = ConfigFound::Good(Box::new(config_with(HostOs::MacOs, ACCOUNT, more)));
        let reply = report(exam);
        assert_eq!((reply.docker, reply.disk_pressure), (None, None));
        // A Mac then has VMs.
        assert_eq!(reply.capacity.unwrap().max_concurrent, 2);
        assert!(reply.checks.iter().all(|check| !check.id.starts_with("docker")));
    }
}

/// A Mac whose jobs run in Apple containers has rows and a size of its own for them, and none for Docker.
#[test]
fn apple_containers_are_looked_at_on_a_mac() {
    let exam = |os, more: &str| Exam {
        os,
        config: ConfigFound::Good(Box::new(apple_config(more))),
        container: Some(container_found()),
        ..healthy()
    };
    let one = "container: {image: runner, cpus: 4, memory_gb: 8, disk_gb: 100}\nmax_runners: 50";
    let reply = report(exam(HostOs::MacOs, one));
    let ids = reply.checks.iter().map(|check| check.id.as_str());
    let ids: Vec<_> = ids.filter(|id| id.contains("cli") || id.contains("image")).collect();
    assert_eq!(ids, ["container-cli", "container-image"]);
    let capacity = reply.capacity.unwrap();
    assert_eq!(
        capacity.binding_constraint,
        "cpu (need 4 cores per instance, 14 usable)"
    );
    assert_eq!((capacity.max_concurrent, capacity.fits), (3, true));

    let mut full = exam(HostOs::MacOs, one);
    full.host.free_disk_gb = 90;
    let pressure = report(full).disk_pressure.unwrap();
    assert_eq!(
        (pressure.runtime.as_str(), pressure.instance_disk_gb),
        ("appleContainer", 100)
    );

    // The default runtime is the one that `runtimes:` names.
    let both = format!("{one}\n{DOCKER}");
    for (os, more, slots) in [
        (HostOs::MacOs, "", 3),
        (
            HostOs::MacOs,
            "runtimes: {default: appleContainer, tart: {enabled: false}}",
            3,
        ),
        (HostOs::MacOs, "runtimes: {default: docker, tart: {enabled: false}}", 7),
        // Elsewhere there are none.
        (HostOs::Linux, "", 7),
    ] {
        let reply = report(exam(os, &format!("{both}\n{more}")));
        assert_eq!(reply.capacity.unwrap().max_concurrent, slots, "{os:?} {more}");
    }
}

/// The same for VMs, of which a Mac runs two with macOS.
#[test]
fn vms_are_looked_at_on_a_mac() {
    let exam = |os, more: &str| {
        let mut exam = healthy();
        exam.host.arch = HostArch::Arm64;
        Exam {
            os,
            config: ConfigFound::Good(Box::new(apple_config(&format!("max_runners: 50\n{more}")))),
            tart: Some(tart_found()),
            ..exam
        }
    };
    let reply = report(exam(HostOs::MacOs, "vm: {cpu: 1, memory_gb: 2}"));
    assert!(row(&reply, "tart").0 && row(&reply, "image").0 && reply.ready);
    assert_eq!(reply.not_checked, [""; 0]);
    assert_eq!(reply.capacity.unwrap().max_concurrent, 2);
    let linux = "vm: {cpu: 2, memory_gb: 4}\nbase_image: 'ghcr.io/cirruslabs/ubuntu:latest'";
    assert_eq!(report(exam(HostOs::MacOs, linux)).capacity.unwrap().max_concurrent, 7);
    assert_eq!(report(exam(HostOs::Linux, "")).capacity, None);

    let mut full = exam(HostOs::MacOs, "");
    full.host.free_disk_gb = 40;
    let pressure = report(full).disk_pressure.unwrap();
    assert_eq!((pressure.runtime.as_str(), pressure.instance_disk_gb), ("tart", 50));
    // Worth a warning, and nothing that keeps jobs from running.
    let mut shared = exam(HostOs::MacOs, "isolation: shared\nvm: {cpu: 1, memory_gb: 2}");
    let overlap = NetworkOverlap {
        vms: "192.168.68.0/24 (bridge100)".to_owned(),
        other: "192.168.68.0/24 (en0)".to_owned(),
    };
    shared.tart.as_mut().unwrap().overlaps.push(overlap);
    let reply = report(shared);
    let warnings = reply.security.unwrap().warnings.join("\n");
    assert!(reply.ready && warnings.contains("set tart_softnet: true"), "{warnings}");
    // The default runtime comes first, and then the others in the order of the fleet.
    let both = format!("{DOCKER}\nruntimes: {{default: tart}}\nvm: {{cpu: 7}}");
    let capacity = report(exam(HostOs::MacOs, &both)).capacity.unwrap();
    assert_eq!(
        capacity.binding_constraint,
        "cpu (need 7 cores per instance, 14 usable)"
    );
}

#[test]
fn a_config_file_that_the_fleet_does_not_use_is_in_the_way() {
    let exam = Exam {
        file_problem: Some("unknown key 'x'".to_owned()),
        ..healthy()
    };
    assert_eq!(row(&report(exam), "daemon"), (false, "unknown key 'x'", None));
}

#[test]
fn host_mode_that_nobody_could_look_at_is_named() {
    let route = "runtimes: {routes: [{pattern: a/b, runtime: host, consent: true, isolation: none}]}";
    let exam = |more| Exam {
        config: ConfigFound::Good(Box::new(config(more))),
        ..healthy()
    };
    let is_named = |more| report(exam(more)).not_checked.contains(&"hostRuntime".to_owned());
    assert_eq!([is_named(route), is_named("")], [true, false]);
}

/// `ToolchainCacheSection`, for the machine and the config that can have one.
#[test]
fn the_toolchain_cache_is_shown_where_vms_can_share_it() {
    let cached = "projects: [{pattern: acme/api, share_cache: true}]";
    let section = |more: &str, toolchain_cache| {
        let reply = report(Exam {
            os: HostOs::MacOs,
            config: ConfigFound::Good(Box::new(apple_config(more))),
            toolchain_cache,
            ..healthy()
        });
        let is_unknown = reply.not_checked.iter().any(|name| name == "toolchainCache");
        assert_eq!(is_unknown, reply.toolchain_cache.is_none());
        let row = reply.checks.iter().find(|check| check.id == "toolchain-cache");
        assert_eq!(row.is_none(), is_unknown);
        assert!(row.is_none_or(|row| row.ok && row.action.is_none()));
        let detail = row.map(|row| row.detail.clone()).unwrap_or_default();
        let found = reply.toolchain_cache;
        let begin = detail.split(" — ").next().unwrap_or_default().to_owned();
        found.map(|cache| (cache.root, cache.shared_with_runners, cache.total_bytes, begin))
    };
    let shown = |is_shared, bytes, begin: &str| Some(("/cache".to_owned(), is_shared, bytes, begin.to_owned()));
    assert_eq!(section("image: base", None), shown(false, 0, "not needed"));
    assert_eq!(section("image: base", Some(7)), shown(false, 7, "host cache ready"));
    assert_eq!(section(cached, None), shown(true, 0, "not created yet"));
    assert_eq!(
        section(cached, Some(u64::MAX)),
        shown(true, i64::MAX, "host cache ready")
    );
    assert_eq!(section("docker: {image: runner}", Some(7)), None);
}
