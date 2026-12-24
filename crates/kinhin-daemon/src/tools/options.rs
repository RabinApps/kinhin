//! The ways to install Docker. `RuntimeInstaller.options` and `HostRequirements`.

use kinhin_domain::{HostFacts, HostOs};
use kinhin_schema::rpc::InstallOption;

/// Docker Desktop supports the current macOS and the two before it, so this moves yearly. Below it, it may still work.
const DESKTOP_MACOS: u32 = 15;
/// Docker Desktop does not start with less.
const DESKTOP_MEMORY_GB: u32 = 4;
const DESKTOP_URL: &str = "https://www.docker.com/products/docker-desktop/";

/// The ways that work on `host`, the best one first.
pub(super) fn docker(host: &HostFacts) -> Vec<InstallOption> {
    let has_memory = host.memory_gb >= DESKTOP_MEMORY_GB;
    match host.os {
        HostOs::MacOs => {
            let others = [
                InstallOption {
                    command: Some("brew install --cask orbstack".to_owned()),
                    ..option(
                        "docker-orbstack",
                        "OrbStack",
                        "A faster, lighter Docker for Mac. Open OrbStack once after installing.",
                        "https://orbstack.dev/download",
                    )
                },
                InstallOption {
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
                .map(|option| InstallOption {
                    needs_homebrew: true,
                    ..option
                })
                .collect()
        }
        HostOs::Linux => vec![InstallOption {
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

fn desktop_for_mac(host: &HostFacts) -> InstallOption {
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
    InstallOption {
        command: Some("brew install --cask docker-desktop".to_owned()),
        ..option("docker-desktop", "Docker Desktop", &detail, DESKTOP_URL)
    }
}

/// One that the user installs by hand. Its `method` is what `kinhin setup repair docker --method` calls it.
fn option(id: &str, title: &str, detail: &str, url: &str) -> InstallOption {
    InstallOption {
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
