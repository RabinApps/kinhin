//! The ways to install Docker, Apple's `container` and Tart. `RuntimeInstaller.options` and `HostRequirements`.

use kinhin_domain::{HostArch, HostFacts, HostOs};
use kinhin_runtimes::TART_INSTALL_COMMAND;
use kinhin_schema::rpc::InstallChoice;

/// Docker Desktop supports the current macOS and the two before it, so this moves yearly. Below it, it may still work.
const DESKTOP_MACOS: u32 = 15;
/// Docker Desktop does not start with less.
const DESKTOP_MEMORY_GB: u32 = 4;
const DESKTOP_URL: &str = "https://www.docker.com/products/docker-desktop/";

/// The makers of Apple's `container` do not support older ones.
const CONTAINER_MACOS: u32 = 26;
/// Softnet, which Tart is installed with, needs it.
const TART_MACOS: u32 = 26;
/// Softnet runs as root, which Tart cannot arrange without a password.
const SOFTNET_ROOT: &str = "sudo chown root \"$(readlink -f \"$(which softnet)\")\" && sudo chmod u+s \"$(readlink -f \
                            \"$(which softnet)\")\"";

/// Why a Mac with these facts cannot run Apple's `container`, if it cannot.
pub(crate) fn container_blocked(host: &HostFacts) -> Option<String> {
    let version = host.os_version;
    if host.arch != HostArch::Arm64 {
        Some("Apple container needs a Mac with Apple silicon.".to_owned())
    } else if version.major < CONTAINER_MACOS {
        Some(format!(
            "Apple container needs macOS {CONTAINER_MACOS} or later (this Mac runs {version})."
        ))
    } else {
        None
    }
}

/// Why a Mac with these facts cannot run Tart, if it cannot.
pub(crate) fn tart_blocked(host: &HostFacts) -> Option<String> {
    let version = host.os_version;
    if host.arch != HostArch::Arm64 {
        Some("Tart needs a Mac with Apple silicon.".to_owned())
    } else if version.major < TART_MACOS {
        Some(format!(
            "Tart needs macOS {TART_MACOS} or later — its Softnet dependency requires it (this Mac runs {version})."
        ))
    } else {
        None
    }
}

/// The ways to install Tart.
pub(super) fn tart() -> Vec<InstallChoice> {
    let detail = "Runs macOS jobs in virtual machines. Adds the openai/tools tap, then installs tart and Softnet (the \
                  default isolation: strict boots every VM behind Softnet, so VMs won't start without it). One more \
                  one-time step, which needs sudo, lets Tart run Softnet as root: SOFTNET_ROOT. This version runs VMs \
                  and cannot make their images: that takes the Swift engine.";
    vec![InstallChoice {
        command: Some(format!("{TART_INSTALL_COMMAND} && brew install openai/tools/softnet")),
        needs_homebrew: true,
        ..option(
            "tart-brew",
            "tart via Homebrew",
            &detail.replace("SOFTNET_ROOT", SOFTNET_ROOT),
            "https://tart.run/",
        )
    }]
}

/// The ways to install Apple's `container`.
pub(super) fn container() -> Vec<InstallChoice> {
    let detail = "Linux containers as lightweight VMs (Apple silicon, recent macOS). Installs the container CLI, then \
                  starts its system service. The Homebrew build is ad-hoc signed: keeping its data on an external \
                  volume needs a fresh Full Disk Access grant after every upgrade, so use Apple's signed installer for \
                  that.";
    vec![InstallChoice {
        command: Some("brew install container && container system start --enable-kernel-install".to_owned()),
        needs_homebrew: true,
        ..option(
            "container-brew",
            "Apple container via Homebrew",
            detail,
            "https://github.com/apple/container/releases",
        )
    }]
}

/// The ways that work on `host`, the best one first.
pub(super) fn docker(host: &HostFacts) -> Vec<InstallChoice> {
    let has_memory = host.memory_gb >= DESKTOP_MEMORY_GB;
    match host.os {
        HostOs::MacOs => {
            let others = [
                InstallChoice {
                    command: Some("brew install --cask orbstack".to_owned()),
                    ..option(
                        "docker-orbstack",
                        "OrbStack",
                        "A faster, lighter Docker for Mac. Open OrbStack once after installing.",
                        "https://orbstack.dev/download",
                    )
                },
                InstallChoice {
                    command: Some("brew install colima docker && colima start".to_owned()),
                    ..option(
                        "docker-colima",
                        "Colima + Docker CLI",
                        "Command-line only, no app. Installs colima and docker, then starts colima.",
                        "https://github.com/abiosoft/colima",
                    )
                },
            ];
            let desktop = has_memory.then(|| desktop_for_mac(host));
            let options = desktop.into_iter().chain(others);
            // All of them come from Homebrew.
            options
                .map(|option| InstallChoice {
                    needs_homebrew: true,
                    ..option
                })
                .collect()
        }
        HostOs::Linux => vec![InstallChoice {
            needs_terminal: true,
            ..option(
                "docker-engine",
                "Docker Engine",
                "Runs Linux jobs in containers. On Ubuntu, `kinhin setup repair docker` installs it after asking; \
                 elsewhere, follow Docker's instructions, then add your user to the docker group.",
                "https://docs.docker.com/engine/install/",
            )
        }],
        // Swift does not run there.
        HostOs::Windows if has_memory => vec![option(
            "docker-desktop",
            "Docker Desktop",
            &format!(
                "Runs Linux jobs in containers, on WSL 2. Download and install it, then open it once to finish its \
                 setup. {LICENSE}"
            ),
            DESKTOP_URL,
        )],
        HostOs::Windows => Vec::new(),
    }
}

const LICENSE: &str = "Free for companies with fewer than 250 employees and less than $10 million in yearly revenue; \
                       larger ones and government bodies need a paid subscription.";

fn desktop_for_mac(host: &HostFacts) -> InstallChoice {
    let version = host.os_version;
    let warning = (version.major < DESKTOP_MACOS).then(|| {
        format!(
            " ⚠︎ Docker Desktop supports macOS {DESKTOP_MACOS} or later (this Mac runs {version}); the install may fail."
        )
    });
    let detail = format!(
        "The standard choice (large download). Open Docker once after installing to finish its setup. {LICENSE}{}",
        warning.unwrap_or_default()
    );
    InstallChoice {
        command: Some("brew install --cask docker-desktop".to_owned()),
        ..option("docker-desktop", "Docker Desktop", &detail, DESKTOP_URL)
    }
}

/// One that the user installs by hand. Its `method` is what `kinhin setup repair docker --method` calls it.
fn option(id: &str, title: &str, detail: &str, url: &str) -> InstallChoice {
    InstallChoice {
        command: None,
        detail: detail.to_owned(),
        id: id.to_owned(),
        manual_url: Some(url.to_owned()),
        method: id.rsplit('-').next().unwrap_or(id).to_owned(),
        needs_homebrew: false,
        needs_terminal: false,
        title: title.to_owned(),
    }
}
