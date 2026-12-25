//! `LinuxDockerHostTests` and `LinuxDockerPlanTests`.

use std::sync::Arc;

use kinhin_core::host;
use kinhin_core::redact::LogRedactor;
use kinhin_testkit::command::{FakeRunner, Reply};
use tempfile::TempDir;

use super::*;

const NOBLE: &str =
    "PRETTY_NAME=\"Ubuntu 24.04.3 LTS\"\nNAME=\"Ubuntu\"\nVERSION_ID=\"24.04\"\nID=ubuntu\nID_LIKE=debian\n";
const DENIED: &str = "permission denied while trying to connect to the docker API at unix:///var/run/docker.sock";

/// A host whose user is `me`, without Docker.
struct Machine {
    folder: TempDir,
    runner: Arc<FakeRunner>,
    programs: Vec<&'static str>,
    is_root: bool,
    sudo_user: Option<&'static str>,
}

impl Machine {
    fn new() -> Self {
        let folder = tempfile::tempdir().unwrap();
        let machine = Self {
            folder,
            runner: Arc::new(FakeRunner::new()),
            programs: vec!["id"],
            is_root: false,
            sudo_user: None,
        };
        machine.write("etc/os-release", NOBLE);
        machine.write("run/systemd/system/x", "");
        machine.runner.on("-un", [Reply::says("me\n")]);
        machine
    }

    /// With a `docker` that answers `info` like this.
    fn with_docker(info: Reply) -> Self {
        let mut machine = Self::new();
        machine.programs.push("docker");
        machine
            .runner
            .on("--version", [Reply::says("Docker version 29.1.3, build 1\n")]);
        machine.runner.on("info", [info]);
        machine
    }

    fn write(&self, path: &str, text: &str) {
        let file = self.folder.path().join(path);
        fs::create_dir_all(file.parent().unwrap()).unwrap();
        fs::write(file, text).unwrap();
    }

    fn in_groups(self, groups: &str) -> Self {
        self.runner.on("-nG", [Reply::says(groups)]);
        self
    }

    fn run_by_root_for(mut self, user: Option<&'static str>) -> Self {
        (self.is_root, self.sudo_user) = (true, user);
        self
    }

    fn on_wsl(self) -> Self {
        self.write("proc/sys/kernel/osrelease", "4.4.0-19041-Microsoft\n");
        self
    }

    async fn try_plan(&self) -> Result<LinuxDockerPlan, ToolInstallError> {
        let programs = self.programs.clone();
        let installer = ToolInstaller {
            host: host::facts(),
            find: Arc::new(move |name| programs.contains(&name).then(|| name.into())),
            runner: self.runner.clone(),
            redactor: Arc::new(LogRedactor::new().unwrap()),
            search_path: None,
        };
        let asker = LinuxHost {
            root: self.folder.path().to_owned(),
            is_root: self.is_root,
            sudo_user: self.sudo_user.map(ToOwned::to_owned),
        };
        installer.plan_linux_docker(&asker).await
    }

    /// The steps or the reason for none.
    async fn answer(&self) -> (Option<LinuxDockerSteps>, Option<String>) {
        match self.try_plan().await.unwrap() {
            LinuxDockerPlan::Run(steps) => (Some(steps), None),
            LinuxDockerPlan::Stop(why) => (None, Some(why)),
            LinuxDockerPlan::Ready => (None, None),
        }
    }

    async fn steps(&self) -> LinuxDockerSteps {
        self.answer().await.0.unwrap()
    }

    async fn reason(&self) -> String {
        self.answer().await.1.unwrap()
    }

    /// The commands, each as one text.
    async fn commands(&self) -> Vec<String> {
        let commands = self.steps().await.commands;
        commands.iter().map(|command| command.join(" ")).collect()
    }
}

const JOIN: &str = "usermod -aG docker me";

#[tokio::test]
async fn ubuntu_installs_its_own_packages_and_adds_the_user() {
    for version in UBUNTU {
        let machine = Machine::new().in_groups("me docker-users\n");
        machine.write("etc/os-release", &NOBLE.replace("24.04", version));
        let steps = machine.steps().await;
        assert_eq!(
            machine.commands().await,
            [
                "sudo apt-get update",
                "sudo apt-get install -y --no-remove docker.io docker-buildx",
                "sudo usermod -aG docker me"
            ]
        );
        assert_eq!(steps.title, "install Docker from Ubuntu's packages");
        assert_eq!(steps.notes, [GROUP_WARNING]);
        assert!(steps.afterwards.starts_with("Log out of every session"), "{steps:?}");
        // With a name, `id` reads the database.
        let asked = ["id", "-nG", "me"].map(ToOwned::to_owned).to_vec();
        assert!(machine.runner.calls().contains(&asked));
    }
    let member = Machine::new().in_groups("me docker");
    assert_eq!(member.commands().await.len(), 2);
    assert_eq!(member.steps().await.notes, Vec::<String>::new());
}

#[tokio::test]
async fn root_needs_no_sudo() {
    let caller = Machine::new().in_groups("me").run_by_root_for(Some("me"));
    let commands = caller.commands().await;
    assert_eq!(commands.first().unwrap(), "apt-get update");
    assert_eq!(commands.last().unwrap(), JOIN);
    for user in [None, Some(""), Some("root"), Some("-x")] {
        let login = Machine::new().run_by_root_for(user);
        assert_eq!(login.commands().await.len(), 2, "{user:?}");
        assert!(login.steps().await.afterwards.starts_with("Only root"));
        assert!(login.runner.calls().is_empty());
    }
}

/// Nobody has to be known for that.
#[tokio::test]
async fn other_distributions_get_a_link_and_no_commands() {
    for (release, name) in [
        (
            "ID='debian'\nPRETTY_NAME=\"Debian GNU/Linux 12\"\n",
            "Debian GNU/Linux 12",
        ),
        ("BROKEN\nID=nixos\nVERSION_ID=\"25.11\"\n", "nixos"),
        (
            "ID=ubuntu\nVERSION_ID=24.10\nPRETTY_NAME=Ubuntu 24.10\n",
            "Ubuntu 24.10",
        ),
        ("", "this distribution"),
    ] {
        let machine = Machine::new();
        machine.write("etc/os-release", release);
        let why = machine.reason().await;
        assert!(
            why.contains(&format!("not on {name}. ")) && why.contains(INSTRUCTIONS),
            "{why}"
        );
        assert!(machine.runner.calls().is_empty());
    }
}

#[tokio::test]
async fn nothing_is_installed_without_systemd() {
    let machine = Machine::new().in_groups("me");
    fs::remove_dir_all(machine.folder.path().join("run")).unwrap();
    assert!(machine.reason().await.contains("this host does not run it"));
    assert!(machine.on_wsl().reason().await.contains("systemd=true"));
}

#[tokio::test]
async fn windows_has_a_docker_of_its_own() {
    let steps = Machine::new().in_groups("me").on_wsl().steps().await;
    assert!(steps.notes.first().unwrap().contains("Docker Desktop on Windows"));
    assert!(steps.afterwards.starts_with("Run `wsl --shutdown`"), "{steps:?}");
    let silent = Machine::with_docker(Reply::fails(1, "no")).in_groups("me").on_wsl();
    assert!(silent.reason().await.contains("WSL Integration"));
}

#[tokio::test]
async fn docker_that_works_needs_nothing() {
    let works = || Machine::with_docker(Reply::says("29.1.3\n")).in_groups("me");
    assert_eq!(works().answer().await, (None, None));
    // What root may do says nothing about the user who runs kinhin.
    assert_eq!(works().run_by_root_for(Some("me")).commands().await, [JOIN]);
    assert_eq!(
        works().run_by_root_for(None).try_plan().await.unwrap(),
        LinuxDockerPlan::Ready
    );
}

#[tokio::test]
async fn a_user_without_access_joins_the_group() {
    let denied = || Machine::with_docker(Reply::fails(1, DENIED));
    let outsider = denied().in_groups("me");
    outsider.write("var/lib/systemd/linger/me", "");
    let steps = outsider.steps().await;
    assert_eq!(steps.title, "give me access to Docker");
    assert!(steps.afterwards.starts_with("Restart this machine"), "{steps:?}");
    assert_eq!(outsider.commands().await, [format!("sudo {JOIN}")]);
    let member = denied().in_groups("me docker");
    assert!(member.reason().await.contains("this login is older than that. Log out"));
    let root = denied().run_by_root_for(None);
    assert!(root.reason().await.contains("refuses root"));
}

#[tokio::test]
async fn a_docker_that_does_not_answer_is_started_by_the_user() {
    let refused = "permission denied (publickey)";
    for info in [Reply::says("\n"), Reply::fails(1, refused), Reply::Missing] {
        let why = Machine::with_docker(info).in_groups("me").reason().await;
        assert!(why.contains("does not answer. Start it with"), "{why}");
    }
    let mut podman = Machine::new().in_groups("me");
    podman.programs.push("docker");
    podman.runner.on("--version", [Reply::says("podman version 5\n")]);
    assert!(podman.reason().await.contains("Podman's stand-in"));
}

#[tokio::test]
async fn nobody_is_guessed() {
    let machine = Machine::new();
    machine.runner.on("-nG", [Reply::fails(1, "id: no such user")]);
    let error = machine.try_plan().await.unwrap_err();
    assert!(error.to_string().contains("Could not read your user name"), "{error}");
    let mut nameless = Machine::new();
    nameless.programs.clear();
    nameless.runner = Arc::new(FakeRunner::new());
    nameless.try_plan().await.unwrap_err();
}
