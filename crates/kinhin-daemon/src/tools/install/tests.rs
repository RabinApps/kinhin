//! `RuntimeInstallerTests`, for what runs commands.

use kinhin_domain::{HostArch, OsVersion};
use kinhin_testkit::command::{FakeRunner, Reply};

use super::*;

fn host(os: HostOs, major: u32, memory_gb: u32) -> HostFacts {
    HostFacts {
        os,
        arch: HostArch::Arm64,
        memory_gb,
        os_version: OsVersion {
            major,
            minor: 0,
            patch: 0,
        },
    }
}

const MAC: fn() -> HostFacts = || host(HostOs::MacOs, 27, 16);

fn installer(host: HostFacts, programs: &'static [&'static str]) -> (ToolInstaller, Arc<FakeRunner>) {
    let runner = Arc::new(FakeRunner::new());
    let installer = ToolInstaller {
        host,
        find: Arc::new(|name| programs.contains(&name).then(|| format!("/opt/{name}").into())),
        runner: runner.clone(),
        redactor: Arc::new(LogRedactor::new().unwrap()),
        search_path: None,
    };
    (installer, runner)
}

fn lines(runner: &FakeRunner) -> Vec<String> {
    runner.calls().iter().map(|call| call.join(" ")).collect()
}

fn refusal(host: HostFacts, tool: InstallableTool, method: Option<&str>) -> String {
    installer(host, &["brew"])
        .0
        .choose(tool, method)
        .unwrap_err()
        .to_string()
}

#[test]
fn the_best_way_is_taken_or_the_one_that_was_asked_for() {
    let (mac, _) = installer(MAC(), &["brew"]);
    for (tool, method, expected) in [
        (InstallableTool::Docker, None, "brew install --cask docker-desktop"),
        (
            InstallableTool::Docker,
            Some("orbstack"),
            "brew install --cask orbstack",
        ),
        (
            InstallableTool::Container,
            None,
            "brew install container && container system start --enable-kernel-install",
        ),
        (
            InstallableTool::Tart,
            Some("brew"),
            "brew tap openai/tools && brew trust openai/tools && brew install openai/tools/tart && brew install \
             openai/tools/softnet",
        ),
    ] {
        let (choice, command) = mac.choose(tool, method).unwrap();
        assert_eq!(command, expected);
        assert_eq!(choice.command.as_deref(), Some(expected));
    }
    let error = installer(MAC(), &[]).0.choose(InstallableTool::Tart, None).unwrap_err();
    assert!(error.to_string().starts_with("Homebrew isn't installed."), "{error}");
    assert_eq!(error.category(), ErrorCategory::Runtime);
}

/// The terminal has another way for Docker on Linux.
#[test]
fn what_asks_for_a_password_takes_a_terminal() {
    let why = refusal(host(HostOs::Linux, 6, 16), InstallableTool::Docker, None);
    let end = "asks for a password while it is installed, so that takes a terminal: `kinhin setup repair docker`";
    assert!(why.ends_with(end), "{why}");
}

#[test]
fn what_cannot_be_installed_here_says_why() {
    let (docker, tart, container) = (
        InstallableTool::Docker,
        InstallableTool::Tart,
        InstallableTool::Container,
    );
    let (linux, windows) = (host(HostOs::Linux, 6, 16), host(HostOs::Windows, 10, 16));
    for (host, tool, method, part) in [
        (
            MAC(),
            docker,
            Some("podman"),
            "'podman' is not a way to install Docker. Use one of: desktop, orbstack, colima",
        ),
        (host(HostOs::MacOs, 15, 16), tart, None, "Tart needs macOS 26 or later"),
        (
            host(HostOs::MacOs, 15, 16),
            container,
            None,
            "Apple container needs macOS 26 or later",
        ),
        (linux, tart, None, "Tart needs a Mac with Apple silicon."),
        (
            windows,
            container,
            None,
            "Apple container needs a Mac with Apple silicon.",
        ),
        (
            windows,
            docker,
            None,
            "kinhin cannot install Docker Desktop here. Download it from https://www.docker.com/",
        ),
        (
            host(HostOs::Windows, 10, 2),
            docker,
            None,
            "Docker has no install option for this Windows PC.",
        ),
    ] {
        let why = refusal(host, tool, method);
        assert!(why.starts_with(part), "{why}");
    }
}

/// What `carry_out` says and how it ends.
async fn done(installer: &ToolInstaller, plan: &Installation) -> (Vec<String>, Result<(), ToolInstallError>) {
    let mut said = Vec::new();
    let mut say = |line: &str| said.push(line.to_owned());
    let result = installer.carry_out(plan, &CancellationToken::new(), &mut say).await;
    (said, result)
}

#[tokio::test]
async fn the_commands_run_in_turn_until_one_fails() {
    let cancel = CancellationToken::new();
    let (mac, runner) = installer(MAC(), &["brew", "colima", "docker"]);
    let line = "brew install colima docker && colima start";
    mac.run(line, &cancel).await.unwrap();
    assert_eq!(lines(&runner), ["/opt/brew install colima docker", "/opt/colima start"]);

    runner.on("install", [Reply::fails(1, "Error: no bottle"), Reply::Missing]);
    let error = mac.run(line, &cancel).await.unwrap_err();
    assert_eq!(error.to_string(), "brew install colima docker failed: Error: no bottle");
    let error = mac.run(line, &cancel).await.unwrap_err();
    assert!(error.to_string().contains("Failed to launch"), "{error}");
    assert_eq!(runner.calls().len(), 4);

    let (bare, runner) = installer(MAC(), &["brew"]);
    let error = bare.run(line, &cancel).await.unwrap_err();
    assert_eq!(error.to_string(), "colima start failed: colima was not found");
    let error = installer(MAC(), &[]).0.run(SOFTNET, &cancel).await.unwrap_err();
    assert!(error.to_string().starts_with("Homebrew isn't installed."), "{error}");
    runner.on("install", [Reply::Hangs]);
    cancel.cancel();
    let error = bare.run(line, &cancel).await.unwrap_err();
    assert_eq!(error.to_string(), "cancelled");
}

#[tokio::test]
async fn a_plan_is_carried_out_and_checked() {
    let (mac, runner) = installer(MAC(), &["brew"]);
    let plan = mac.plan(InstallableTool::Docker, Some("orbstack")).unwrap();
    let (said, result) = done(&mac, &plan).await;
    assert_eq!(said[0], "installing OrbStack: brew install --cask orbstack");
    // Its license.
    assert_eq!(said.len(), 2);
    let error = result.unwrap_err().to_string();
    assert!(error.contains("but docker still isn't on the PATH"), "{error}");
    assert_eq!(lines(&runner), ["/opt/brew install --cask orbstack"]);

    let (there, runner) = installer(MAC(), &["brew", "docker", "tart"]);
    let plan = there.plan(InstallableTool::Docker, None).unwrap();
    let (said, result) = done(&there, &plan).await;
    result.unwrap();
    assert_eq!(said, ["Docker is already installed"]);
    assert_eq!(runner.calls().len(), 0);
    let plan = there.plan(InstallableTool::Tart, None).unwrap();
    let (said, result) = done(&there, &plan).await;
    result.unwrap();
    assert_eq!(said[1], format!("installing Softnet: {SOFTNET}"));
    assert_eq!(
        said[2],
        format!("installed Softnet. Give it root (one-time): {SOFTNET_ROOT}")
    );
}

#[test]
fn a_tool_that_is_needed_has_to_be_there() {
    let (mac, _) = installer(MAC(), &["container"]);
    mac.require(InstallableTool::Container).unwrap();
    let error = mac.require(InstallableTool::Tart).unwrap_err();
    assert_eq!(error.to_string(), "tart is not installed.");
    let (linux, _) = installer(host(HostOs::Linux, 6, 16), &["container"]);
    let error = linux.require(InstallableTool::Container).unwrap_err();
    assert_eq!(error.to_string(), "Apple container needs a Mac with Apple silicon.");
}

#[test]
fn every_runtime_but_the_machine_itself_needs_a_tool() {
    for runtime in [RuntimeId::Docker, RuntimeId::AppleContainer, RuntimeId::Tart] {
        assert_eq!(InstallableTool::of(runtime).unwrap().runtime(), runtime);
    }
    assert_eq!(InstallableTool::of(RuntimeId::Host), None);
}

#[test]
fn softnet_is_looked_for_where_it_can_run() {
    let (mac, _) = installer(MAC(), &["softnet"]);
    assert_eq!(mac.softnet().unwrap(), Softnet::Installed);
    let (mac, _) = installer(MAC(), &[]);
    assert_eq!(mac.softnet().unwrap(), Softnet::Missing);
    let old = installer(host(HostOs::MacOs, 15, 16), &["softnet"]).0;
    assert!(old.softnet().unwrap_err().to_string().contains("Softnet dependency"));
}
