//! Docker on a Linux host, for `kinhin setup repair docker`: which commands make it work for the user, or why there are
//! none. They need root, so kinhin shows them and asks first. `LinuxDockerHost.swift` and `LinuxDockerPlan.swift`.

use std::fs;
use std::path::PathBuf;
use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_domain::ShellResult;
use tokio_util::sync::CancellationToken;

use super::install::{InstallableTool, ToolInstallError, ToolInstaller};

const INSTRUCTIONS: &str = "https://docs.docker.com/engine/install/";
/// The Ubuntu releases whose own Docker package is current and that kinhin runs on.
const UBUNTU: [&str; 3] = ["22.04", "24.04", "26.04"];
const GROUP_WARNING: &str =
    "Anyone in the docker group can control this whole machine, like root. kinhin needs that access to run jobs.";
/// A daemon that hangs is one that does not answer.
const DOCKER_TIME: Duration = Duration::from_mins(1);
const QUICK: Duration = Duration::from_secs(20);

/// Who asks, and where the system says what it is.
pub struct LinuxHost {
    /// `/`, outside of tests.
    pub root: PathBuf,
    /// Whether this process is root's.
    pub is_root: bool,
    /// Who called `sudo` (`SUDO_USER`).
    pub sudo_user: Option<String>,
}

/// What to do about Docker.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum LinuxDockerPlan {
    /// Nothing: the user can use it.
    Ready,
    /// Nothing that kinhin should run. This says what the user can do.
    Stop(String),
    /// These steps, once the user agrees.
    Run(LinuxDockerSteps),
}

/// Commands that need root.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LinuxDockerSteps {
    /// What they do, in a few words.
    pub title: String,
    /// What the user has to know before agreeing.
    pub notes: Vec<String>,
    /// The commands, with `sudo` where it is needed.
    pub commands: Vec<Vec<String>>,
    /// What to do once they have run.
    pub afterwards: String,
}

/// What the `docker` command is, and whether the user can use it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Docker {
    Missing,
    /// Podman's stand-in, which kinhin is not tested with.
    Podman,
    Ready,
    /// The daemon refuses this user.
    NoAccess,
    NotAnswering,
}

/// The user who runs kinhin: under `sudo`, the one who called it.
#[derive(Clone, Debug, PartialEq, Eq)]
struct User {
    name: String,
    /// Whether the group has them, which a login from before that does not know yet.
    is_in_docker_group: bool,
    /// Whether their services outlive their logins, and keep their old groups.
    lingers: bool,
}

/// Everything that decides.
struct Found {
    docker: Docker,
    /// `ID` and `VERSION_ID` of `/etc/os-release`.
    distribution: String,
    version: String,
    /// What the distribution calls itself.
    name: String,
    is_wsl: bool,
    has_systemd: bool,
    is_root: bool,
    /// `None` for a login of root's.
    user: Option<User>,
}

impl ToolInstaller {
    /// Looks at this Linux host and says how Docker comes to work on it. Changes nothing.
    ///
    /// # Errors
    /// When nobody can tell who the user is.
    pub async fn plan_linux_docker(&self, host: &LinuxHost) -> Result<LinuxDockerPlan, ToolInstallError> {
        let docker = self.linux_docker().await;
        let mut found = Found::new(host, docker);
        // Without steps for this distribution the answer is a link, whoever asks.
        if docker != Docker::Missing || found.has_steps() {
            found.user = self.linux_user(host).await?;
        }
        Ok(found.plan())
    }

    async fn linux_docker(&self) -> Docker {
        if !self.is_installed(InstallableTool::Docker) {
            return Docker::Missing;
        }
        let version = self.ask("docker", &["--version"], QUICK).await;
        if version.stdout.to_lowercase().starts_with("podman") {
            return Docker::Podman;
        }
        let asked = ["info", "--format", "{{.ServerVersion}}"];
        let info = self.ask("docker", &asked, DOCKER_TIME).await;
        if info.succeeded() && !info.stdout.trim().is_empty() {
            Docker::Ready
        } else if is_access_denied(&info) {
            Docker::NoAccess
        } else {
            Docker::NotAnswering
        }
    }

    async fn linux_user(&self, host: &LinuxHost) -> Result<Option<User>, ToolInstallError> {
        let name = if host.is_root {
            let caller = host.sudo_user.clone();
            caller.filter(|name| !name.is_empty() && name != "root" && !name.starts_with('-'))
        } else {
            Some(self.id(&["-un"]).await?)
        };
        let Some(name) = name else { return Ok(None) };
        // With a name it reads the database of the groups. Without one it lists the groups of this login.
        let groups = self.id(&["-nG", &name]).await?;
        Ok(Some(User {
            is_in_docker_group: groups.split_whitespace().any(|group| group == "docker"),
            lingers: host.root.join("var/lib/systemd/linger").join(&name).exists(),
            name,
        }))
    }

    /// What `id` answers. A failure must not read as "not in the group".
    async fn id(&self, arguments: &[&str]) -> Result<String, ToolInstallError> {
        let result = self.ask("id", arguments, QUICK).await;
        let answer = result.stdout.trim().to_owned();
        if result.succeeded() && !answer.is_empty() {
            Ok(answer)
        } else {
            Err(ToolInstallError::UnknownUser)
        }
    }

    /// Runs a program that only looks. One that is missing or does not start has failed like any other.
    async fn ask(&self, program: &str, arguments: &[&str], timeout: Duration) -> ShellResult {
        let program = (self.find)(program).unwrap_or_else(|| program.into());
        let command = Command {
            timeout,
            ..Command::new(program, arguments.iter().copied())
        };
        let result = self.runner.run(&command, &CancellationToken::new()).await;
        result.unwrap_or(ShellResult {
            exit_code: 1,
            ..ShellResult::default()
        })
    }
}

/// Whether the daemon's own socket refused. An SSH host that refuses a key says "permission denied" too, and the group
/// would not help there.
fn is_access_denied(result: &ShellResult) -> bool {
    let output = format!("{}{}", result.stderr, result.stdout).to_lowercase();
    output.contains("permission denied") && (output.contains("docker.sock") || output.contains("unix://"))
}

/// The value of `key` in the text of an os-release file, without its quotes.
fn release_value(text: &str, key: &str) -> Option<String> {
    let mut lines = text.lines().filter_map(|line| line.split_once('='));
    let (_, value) = lines.find(|(name, _)| *name == key)?;
    Some(value.trim_matches(['"', '\'', ' ']).to_owned())
}

impl Found {
    fn new(host: &LinuxHost, docker: Docker) -> Self {
        // A file that cannot be read says nothing: the host then counts as an unknown distribution.
        let read = |file: &str| fs::read_to_string(host.root.join(file)).unwrap_or_default();
        let release = read("etc/os-release");
        let distribution = release_value(&release, "ID");
        let name = release_value(&release, "PRETTY_NAME").or_else(|| distribution.clone());
        Self {
            docker,
            distribution: distribution.unwrap_or_default(),
            version: release_value(&release, "VERSION_ID").unwrap_or_default(),
            name: name.unwrap_or_else(|| "this distribution".to_owned()),
            is_wsl: read("proc/sys/kernel/osrelease").to_lowercase().contains("microsoft"),
            has_systemd: host.root.join("run/systemd/system").exists(),
            is_root: host.is_root,
            user: None,
        }
    }

    fn has_steps(&self) -> bool {
        self.distribution == "ubuntu" && UBUNTU.contains(&self.version.as_str())
    }

    fn plan(&self) -> LinuxDockerPlan {
        let stop = |text: &str| LinuxDockerPlan::Stop(text.to_owned());
        match self.docker {
            // Under `sudo` the answer is root's, and says nothing about the user who runs kinhin.
            Docker::Ready if self.is_root && self.user.as_ref().is_some_and(|user| !user.is_in_docker_group) => {
                self.give_access()
            }
            Docker::Ready => LinuxDockerPlan::Ready,
            Docker::Podman => stop(
                "The `docker` command here is Podman's stand-in, and kinhin is not tested with Podman. Nothing was \
                 changed. To use Docker instead, remove the podman-docker package and run this again.",
            ),
            Docker::NotAnswering if self.is_wsl => stop(
                "Docker is installed, but it does not answer. With Docker Desktop on Windows, start it and turn on this \
                 distribution under Settings > Resources > WSL Integration. With Docker Engine: sudo systemctl start \
                 docker",
            ),
            Docker::NotAnswering => {
                stop("Docker is installed, but its daemon does not answer. Start it with: sudo systemctl start docker")
            }
            Docker::NoAccess => self.give_access(),
            Docker::Missing => self.install(),
        }
    }

    fn give_access(&self) -> LinuxDockerPlan {
        let Some(user) = &self.user else {
            let text = "Docker is installed, but it refuses root. Check its socket and any security policy.";
            return LinuxDockerPlan::Stop(text.to_owned());
        };
        let (name, new_login) = (&user.name, self.new_login(user));
        if user.is_in_docker_group {
            return LinuxDockerPlan::Stop(format!(
                "{name} is in the docker group, but this login is older than that. {new_login}"
            ));
        }
        LinuxDockerPlan::Run(LinuxDockerSteps {
            title: format!("give {name} access to Docker"),
            notes: vec![GROUP_WARNING.to_owned()],
            commands: vec![self.join_group(user)],
            afterwards: new_login,
        })
    }

    fn install(&self) -> LinuxDockerPlan {
        if !self.has_steps() {
            return LinuxDockerPlan::Stop(format!(
                "kinhin can install Docker on Ubuntu {} only, not on {}. Follow Docker's instructions, then add your \
                 user to the docker group: {INSTRUCTIONS}",
                UBUNTU.join(", "),
                self.name
            ));
        }
        if !self.has_systemd {
            return LinuxDockerPlan::Stop(if self.is_wsl {
                "Docker needs systemd, which is off here. Add `systemd=true` under `[boot]` in /etc/wsl.conf, run `wsl \
                 --shutdown` in PowerShell, then run this again."
                    .to_owned()
            } else {
                format!("Docker needs systemd to start it, and this host does not run it. See {INSTRUCTIONS}")
            });
        }
        let mut notes = Vec::new();
        if self.is_wsl {
            let text = "This is WSL. If you use Docker Desktop on Windows, stop here and turn on its WSL integration \
                        instead: the two can conflict.";
            notes.push(text.to_owned());
        }
        // apt stops, and changes nothing, rather than remove a package that conflicts.
        let packages = ["install", "-y", "--no-remove", "docker.io", "docker-buildx"];
        let mut commands = vec![self.as_root("apt-get", &["update"]), self.as_root("apt-get", &packages)];
        let afterwards = match &self.user {
            Some(user) => {
                if !user.is_in_docker_group {
                    notes.push(GROUP_WARNING.to_owned());
                    commands.push(self.join_group(user));
                }
                self.new_login(user)
            }
            None => "Only root can use Docker. To run kinhin as another user, run this again as that user.".to_owned(),
        };
        LinuxDockerPlan::Run(LinuxDockerSteps {
            title: "install Docker from Ubuntu's packages".to_owned(),
            notes,
            commands,
            afterwards,
        })
    }

    fn join_group(&self, user: &User) -> Vec<String> {
        self.as_root("usermod", &["-aG", "docker", &user.name])
    }

    fn as_root(&self, program: &str, arguments: &[&str]) -> Vec<String> {
        let sudo = (!self.is_root).then_some("sudo");
        let words = sudo.into_iter().chain([program]).chain(arguments.iter().copied());
        words.map(ToOwned::to_owned).collect()
    }

    /// A login keeps the groups it started with, and so does the user manager of systemd, which runs kinhin's service.
    fn new_login(&self, user: &User) -> String {
        let how = if self.is_wsl {
            "Run `wsl --shutdown` in PowerShell and open this distribution again"
        } else if user.lingers {
            "Restart this machine (your services keep running after you log out, with their old groups)"
        } else {
            "Log out of every session and back in"
        };
        format!(
            "{how}, so that Docker access takes effect. Restarting only the kinhin service is not enough. Then check \
             with: docker ps"
        )
    }
}

#[cfg(test)]
mod tests;
