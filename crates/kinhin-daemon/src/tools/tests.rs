//! `SetupStatusComputerTests`, `RuntimeInstallerTests` and `HostRequirementsTests`, for Docker and Apple's `container`.

use kinhin_domain::{HostArch, HostOs, LinuxPlatform, OsVersion};

use super::*;
use crate::ContainerFindings;
use crate::doctor::tests::{apple_config, container_found, tart_found};
use crate::{TartFindings, TartImage};

fn host(os: HostOs, major: u32, memory_gb: u32) -> HostFacts {
    HostFacts {
        os,
        arch: HostArch::Arm64,
        memory_gb,
        os_version: OsVersion {
            major,
            minor: 1,
            patch: 0,
        },
    }
}

fn found(health: Option<RuntimeHealth>, image: Option<ImageFound>) -> DockerFindings {
    DockerFindings {
        is_installed: true,
        health,
        image,
        versions: None,
        has_sandbox: None,
    }
}

fn missing() -> RuntimeHealth {
    RuntimeHealth::Missing {
        tool: "docker".to_owned(),
        fix: "install it".to_owned(),
    }
}

/// A Linux machine where everything works.
fn healthy() -> Survey {
    Survey {
        host: host(HostOs::Linux, 6, 8),
        programs: Programs {
            docker: Some("/usr/bin/docker".into()),
            ..Programs::default()
        },
        docker: Docker::new("runner".to_owned(), LinuxPlatform::Arm64),
        labels: vec!["docker".to_owned()],
        found: found(Some(RuntimeHealth::Ready), Some(ImageFound::Yes("arm64".to_owned()))),
        container: None,
        tart: None,
    }
}

/// The only tool of the wizard, and that of the page about the runtimes.
fn answers(survey: &Survey) -> (SetupToolStatus, RuntimeToolStatus) {
    let (mut setup, mut runtimes) = (survey.setup().tools, survey.runtimes().tools);
    assert_eq!((setup.len(), runtimes.len()), (1, 1));
    (setup.remove(0), runtimes.remove(0))
}

#[test]
fn a_docker_that_works_is_ready() {
    let (setup, runtime) = answers(&healthy());
    assert_eq!((setup.state, setup.problem), (SetupToolState::Installed, None));
    assert_eq!((runtime.health, runtime.problem), (RuntimeToolHealth::Ready, None));
    assert_eq!((setup.runtime, runtime.runtime), (RuntimeId::Docker, RuntimeId::Docker));
    assert_eq!(setup.image.state, RunnerImageState::Ready);
    assert_eq!(runtime.image, setup.image);
    assert_eq!(runtime.built_images, Some(vec!["runner".to_owned()]));
    assert_eq!(runtime.labels, ["docker"]);
    assert!(runtime.path.is_some_and(|path| path.contains("docker")));
    assert_eq!((runtime.app_path, runtime.source, runtime.blocked), (None, None, None));
}

#[test]
fn what_is_not_known_has_a_problem() {
    let broken = Some(RuntimeHealth::Broken("permission denied".to_owned()));
    for (health, state, tool, problem) in [
        (
            broken,
            SetupToolState::Stopped,
            RuntimeToolHealth::Broken,
            Some("permission denied"),
        ),
        (
            Some(RuntimeHealth::TimedOut("it is slow".to_owned())),
            SetupToolState::Stopped,
            RuntimeToolHealth::Broken,
            Some("it is slow"),
        ),
        (
            Some(missing()),
            SetupToolState::Missing,
            RuntimeToolHealth::Missing,
            None,
        ),
        (None, SetupToolState::Missing, RuntimeToolHealth::Missing, None),
    ] {
        let survey = Survey {
            found: found(health, None),
            ..healthy()
        };
        let (setup, runtime) = answers(&survey);
        assert_eq!((setup.state, setup.problem.as_deref()), (state, problem));
        assert_eq!((runtime.health, runtime.problem.as_deref()), (tool, problem));
        // Nobody could look for the image.
        assert_eq!(setup.image.state, RunnerImageState::Unclear);
        let why = "could not look for image 'runner': Docker does not answer";
        assert_eq!(setup.image.problem.as_deref(), Some(why));
        assert_eq!(runtime.built_images, None);
    }
}

#[test]
fn an_image_for_another_processor_is_of_no_use() {
    for (image, state, problem, built) in [
        (ImageFound::No, RunnerImageState::Missing, None, Some(0)),
        (
            ImageFound::Yes("amd64".to_owned()),
            RunnerImageState::Missing,
            Some("image is amd64 but docker.platform is linux/arm64"),
            Some(0),
        ),
        (
            ImageFound::Unknown("no space".to_owned()),
            RunnerImageState::Unclear,
            Some("could not look for image 'runner': no space"),
            None,
        ),
        (ImageFound::Yes(String::new()), RunnerImageState::Ready, None, Some(1)),
    ] {
        let survey = Survey {
            found: found(Some(RuntimeHealth::Ready), Some(image)),
            ..healthy()
        };
        let (setup, runtime) = answers(&survey);
        assert_eq!((setup.image.state, setup.image.problem.as_deref()), (state, problem));
        assert_eq!(runtime.built_images.map(|built| built.len()), built);
    }
}

#[test]
fn a_mac_shows_where_docker_came_from() {
    let survey = Survey {
        host: host(HostOs::MacOs, 26, 16),
        programs: Programs {
            docker: Some("/opt/homebrew/bin/docker".into()),
            docker_app: Some("/Applications/Docker.app".into()),
            homebrew: Some("/opt/homebrew/bin/brew".into()),
        },
        ..healthy()
    };
    assert!(survey.setup().homebrew && survey.runtimes().homebrew);
    let (_, runtime) = answers(&survey);
    assert_eq!(runtime.source.as_deref(), Some("Homebrew"));
    assert_eq!(runtime.app_path.as_deref(), Some("/Applications/Docker.app"));
    assert!(!healthy().setup().homebrew && !healthy().runtimes().homebrew);
}

/// Swift does not run on Windows, where Docker Desktop is the only Docker.
#[test]
fn a_small_pc_cannot_run_docker() {
    let survey = |memory_gb, health| Survey {
        host: host(HostOs::Windows, 10, memory_gb),
        programs: Programs::default(),
        found: found(health, None),
        ..healthy()
    };
    let (setup, runtime) = answers(&survey(2, Some(missing())));
    let why = "Docker Desktop needs at least 4 GB of RAM (this PC has 2 GB).";
    assert_eq!(
        (setup.state, setup.problem.as_deref()),
        (SetupToolState::Unsupported, Some(why))
    );
    assert_eq!(runtime.blocked.as_deref(), Some(why));
    assert_eq!((setup.options.len(), runtime.install_options.len()), (0, 0));
    // One that is there says how it is, whatever it should need.
    let (setup, _) = answers(&survey(2, Some(RuntimeHealth::Ready)));
    assert_eq!(setup.state, SetupToolState::Installed);

    let (setup, runtime) = answers(&survey(4, Some(missing())));
    assert_eq!((setup.state, runtime.blocked), (SetupToolState::Missing, None));
    let option = &setup.options[0];
    assert_eq!((option.method.as_str(), &option.command), ("desktop", &None));
    assert!(option.manual_url.is_some() && !option.needs_homebrew);
}

#[test]
fn each_system_has_its_ways_to_install_docker() {
    let ids = |host: &HostFacts| {
        let options = options::docker(host);
        options.into_iter().map(|option| option.id).collect::<Vec<_>>()
    };
    let all = ["docker-desktop", "docker-orbstack", "docker-colima"];
    assert_eq!(ids(&host(HostOs::MacOs, 26, 16)), all);
    assert_eq!(ids(&host(HostOs::MacOs, 26, 2)), all[1..]);
    assert_eq!(ids(&host(HostOs::Linux, 6, 1)), ["docker-engine"]);

    let new = options::docker(&host(HostOs::MacOs, 15, 16));
    assert!(
        new.iter()
            .all(|option| option.needs_homebrew && option.command.is_some())
    );
    let methods: Vec<_> = new.iter().map(|option| option.method.as_str()).collect();
    assert_eq!(methods, ["desktop", "orbstack", "colima"]);
    let warning = "Docker Desktop supports macOS 15 or later (this Mac runs 14.1";
    assert!(!new[0].detail.contains("may fail"));
    let old = options::docker(&host(HostOs::MacOs, 14, 16));
    assert!(old[0].detail.contains(warning));
    let linux = &options::docker(&host(HostOs::Linux, 6, 8))[0];
    assert!(linux.needs_terminal && !linux.needs_homebrew && linux.command.is_none());
}

/// Apple's `container` is a tool of a Mac, beside Docker.
#[test]
fn a_mac_also_has_apple_containers() {
    let missing = RuntimeHealth::Missing {
        tool: "container".to_owned(),
        fix: "install it".to_owned(),
    };
    let config = apple_config("container: {pools: {big: {image: big, labels: [b]}, small: {image: small}}}");
    let look = |found: ContainerFindings| {
        let section = config.container.as_ref().unwrap();
        let survey = Survey {
            container: Some(ContainerSurvey::new(section, vec!["fast".to_owned()], found)),
            ..healthy()
        };
        let (mut setup, mut runtimes) = (survey.setup().tools, survey.runtimes().tools);
        assert_eq!((setup.len(), runtimes.len()), (2, 2));
        (setup.remove(1), runtimes.remove(1))
    };
    let (setup, runtime) = look(container_found());
    assert_eq!((setup.state, setup.problem), (SetupToolState::Installed, None));
    assert_eq!((runtime.health, runtime.problem), (RuntimeToolHealth::Ready, None));
    assert_eq!(
        (setup.runtime, runtime.runtime),
        (RuntimeId::AppleContainer, RuntimeId::AppleContainer)
    );
    assert_eq!(
        (runtime.image.name.as_str(), &runtime.image.state),
        ("big, small", &RunnerImageState::Ready)
    );
    assert_eq!(runtime.built_images, Some(vec!["big".to_owned(), "small".to_owned()]));
    assert_eq!(
        (runtime.labels, runtime.source),
        (vec!["fast".to_owned()], Some("Homebrew".to_owned()))
    );
    let command = "brew install container && container system start --enable-kernel-install";
    assert_eq!(setup.options[0].command.as_deref(), Some(command));
    assert_eq!(setup.options, runtime.install_options);

    let (setup, runtime) = look(ContainerFindings {
        has_kernel: false,
        missing_images: Some(Ok(vec!["big".to_owned()])),
        ..container_found()
    });
    assert!(setup.problem.unwrap().starts_with("no Linux kernel is installed"));
    assert!(runtime.problem.unwrap().starts_with("no Linux kernel is installed"));
    assert_eq!(
        (setup.image.state, setup.image.problem),
        (RunnerImageState::Missing, None)
    );
    assert_eq!(runtime.built_images, Some(vec!["small".to_owned()]));

    for (missing_images, why) in [
        (None, "Apple container does not answer"),
        (Some(Err("no".to_owned())), "no"),
    ] {
        let found = ContainerFindings {
            program: None,
            health: missing.clone(),
            blocked: Some("too old".to_owned()),
            has_kernel: false,
            missing_images,
        };
        let (setup, runtime) = look(found);
        assert_eq!(
            (setup.state, setup.problem.as_deref()),
            (SetupToolState::Unsupported, Some("too old"))
        );
        assert_eq!(
            (runtime.health, runtime.blocked.as_deref()),
            (RuntimeToolHealth::Missing, Some("too old"))
        );
        assert_eq!((runtime.path, runtime.source, runtime.built_images), (None, None, None));
        let problem = format!("could not look for image 'big, small': {why}");
        assert_eq!(
            (setup.image.state, setup.image.problem),
            (RunnerImageState::Unclear, Some(problem))
        );
    }
}

/// So is Tart.
#[test]
fn a_mac_also_has_vms() {
    let look = |found: TartFindings| {
        let survey = Survey {
            tart: Some(TartSurvey {
                image: "base".to_owned(),
                labels: vec!["macos".to_owned()],
                found,
            }),
            ..healthy()
        };
        let (mut setup, mut runtimes) = (survey.setup().tools, survey.runtimes().tools);
        assert_eq!((setup.len(), runtimes.len()), (2, 2));
        (setup.remove(1), runtimes.remove(1))
    };
    let (setup, runtime) = look(tart_found());
    assert_eq!((setup.state, setup.problem), (SetupToolState::Installed, None));
    assert_eq!((runtime.health, runtime.problem), (RuntimeToolHealth::Ready, None));
    assert_eq!((setup.runtime, runtime.runtime), (RuntimeId::Tart, RuntimeId::Tart));
    assert_eq!(
        (runtime.labels, runtime.source.as_deref()),
        (vec!["macos".to_owned()], Some("Homebrew"))
    );
    let option = &setup.options[0];
    assert!(
        option
            .command
            .as_ref()
            .is_some_and(|command| command.ends_with("openai/tools/softnet"))
    );
    assert!(
        option.detail.contains("sudo chown root") && option.needs_homebrew,
        "{}",
        option.detail
    );
    assert_eq!(setup.options, runtime.install_options);

    let unknown = |why: &str| Some(format!("could not look for image 'base': {why}"));
    let missing = crate::doctor::missing_tart_image("base");
    for (image, state, problem, built) in [
        (Some(Ok(TartImage::Local)), RunnerImageState::Ready, None, Some(1)),
        (Some(Ok(TartImage::Registry)), RunnerImageState::Ready, None, Some(0)),
        (
            Some(Ok(TartImage::Missing)),
            RunnerImageState::Missing,
            Some(missing),
            Some(0),
        ),
        (
            Some(Err("no".to_owned())),
            RunnerImageState::Unclear,
            unknown("no"),
            None,
        ),
        (None, RunnerImageState::Unclear, unknown("Tart does not answer"), None),
    ] {
        let (setup, runtime) = look(TartFindings { image, ..tart_found() });
        assert_eq!((setup.image.state, setup.image.problem), (state, problem));
        assert_eq!(runtime.built_images.map(|built| built.len()), built);
    }
}

/// `HostRequirementsTests`
#[test]
fn apple_containers_need_a_new_mac() {
    let blocked = |arch, major| {
        container_blocked(&HostFacts {
            arch,
            ..host(HostOs::MacOs, major, 16)
        })
    };
    assert_eq!(blocked(HostArch::Arm64, 26), None);
    let old = "Apple container needs macOS 26 or later (this Mac runs 15.1).";
    assert_eq!(blocked(HostArch::Arm64, 15).as_deref(), Some(old));
    let intel = "Apple container needs a Mac with Apple silicon.";
    assert_eq!(blocked(HostArch::X86_64, 26).as_deref(), Some(intel));
}

#[test]
fn vms_need_a_new_mac() {
    let blocked = |arch, major| {
        tart_blocked(&HostFacts {
            arch,
            ..host(HostOs::MacOs, major, 16)
        })
    };
    assert_eq!(blocked(HostArch::Arm64, 26), None);
    let old = "Tart needs macOS 26 or later — its Softnet dependency requires it (this Mac runs 15.1).";
    assert_eq!(blocked(HostArch::Arm64, 15).as_deref(), Some(old));
    let intel = "Tart needs a Mac with Apple silicon.";
    assert_eq!(blocked(HostArch::X86_64, 26).as_deref(), Some(intel));
}
