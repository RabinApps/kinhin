//! The scripts for Windows containers. Swift has none, so there is no golden file; on Windows they also run, in the Windows
//! PowerShell that the images have.

#[cfg(windows)]
mod powershell;

use kinhin_bootstrap::windows_image::{agent_script, tools_script};
use kinhin_bootstrap::{BootstrapError, RunnerVersion};
use kinhin_domain::{ForgeId, IsolationMode, RegistrationGuest};

use crate::request::{Case, strings};

impl Case {
    fn in_windows(&self) -> Result<String, BootstrapError> {
        let script = self.build(RegistrationGuest::WindowsContainer)?;
        Ok(script.expose().clone())
    }
}

#[test]
fn a_runner_registers_with_quoted_settings_in_variables() {
    let case = Case {
        token: "it's".to_owned(),
        labels: strings(&["windows", "{{token}}"]),
        ..Case::github()
    };
    let script = case.in_windows().unwrap();
    for line in [
        "$env:ACTIONS_RUNNER_INPUT_TOKEN = 'it''s'",
        "$env:ACTIONS_RUNNER_INPUT_URL = 'https://github.com/acme/web'",
        "$env:ACTIONS_RUNNER_INPUT_LABELS = 'windows,{{token}}'",
        "$env:ACTIONS_RUNNER_INPUT_NAME = 'kinhin-1'",
        r"$said = & (Join-Path $agent 'bin\Runner.Listener.exe') configure --unattended --replace --ephemeral --work _work",
        "'runner started'",
    ] {
        assert!(script.lines().any(|own| own == line), "{line}\n{script}");
    }
    let of_a_pool = Case {
        pool_labels: Some(strings(&["big"])),
        ephemeral: false,
        ..case
    };
    let script = of_a_pool.in_windows().unwrap();
    assert!(script.contains("INPUT_LABELS = 'big'\n"), "{script}");
    assert!(script.contains("--replace --work"), "{script}");
}

#[test]
fn a_runner_of_a_scale_set_only_starts() {
    let script = Case::scale_set().in_windows().unwrap();
    assert!(
        script.contains("$env:ACTIONS_RUNNER_INPUT_JITCONFIG = 'eyJhIjoxfQ=='\n"),
        "{script}"
    );
    assert!(!script.contains("configure"), "{script}");
    let without_config = Case {
        runner_tokens: [].into(),
        ..Case::scale_set()
    };
    assert_eq!(
        without_config.in_windows(),
        Err(BootstrapError::MissingJitConfig("kinhin-1".to_owned()))
    );
}

#[test]
fn a_runner_of_gitea_or_forgejo_registers_for_jobs_on_the_machine_itself() {
    let case = Case {
        token: "it's".to_owned(),
        labels: strings(&["windows", "node:docker://node:20", "say \"hi\""]),
        ..Case::default()
    };
    let script = case.in_windows().unwrap();
    for line in [
        "[IO.File]::WriteAllText($token, 'it''s')",
        r#"$arguments = '"-c" "config.yaml" "register" "--no-interactive" "--instance" "https://gitea.example.com" "--token-file" ".kinhin-token" "--name" "kinhin-1" "--labels" "windows:host,node:host,say \"hi\":host,kinhin-host:host"'"#,
        r"    $digest = Get-ListedDigest 'https://gitea.com/gitea/runner/releases/download/v3.5.0/checksums.txt' 'gitea-runner-3.5.0-windows-amd64.exe'",
    ] {
        assert!(script.lines().any(|own| own == line), "{line}\n{script}");
    }
    let forgejo = Case::forgejo().in_windows().unwrap();
    assert!(
        forgejo.contains(r#""--instance" "https://forgejo.example.com:3000/""#),
        "{forgejo}"
    );
}

#[test]
fn a_runner_of_gitlab_takes_one_job_and_is_deleted() {
    let script = Case::gitlab().in_windows().unwrap();
    for part in [
        "$env:CI_SERVER_URL = 'https://gitlab.example.com/sub'\n",
        "gitlab-runner.exe run-single --description \"kinhin-1\" --executor shell --shell powershell ",
        "-File deregister.ps1\n",
        "Method = 'Delete'",
    ] {
        assert!(script.contains(part), "{part}\n{script}");
    }
    let without_token = Case {
        runner_tokens: [].into(),
        ..Case::gitlab()
    };
    assert_eq!(
        without_token.in_windows(),
        Err(BootstrapError::MissingRunnerToken("kinhin-1".to_owned()))
    );
}

#[test]
fn an_agent_of_buildkite_gets_its_settings_in_variables() {
    let case = Case {
        pool_labels: Some(strings(&["kinhin-docker", "size=big"])),
        ..Case::buildkite()
    };
    let script = case.in_windows().unwrap();
    assert!(
        script.contains("kinhin-runtime=docker,size=big'\n$env:BUILDKITE_AGENT_DISCONNECT_AFTER_JOB = 'true'\n"),
        "{script}"
    );
    let reused = Case {
        ephemeral: false,
        ..case
    };
    let script = reused.in_windows().unwrap();
    assert!(script.contains("DISCONNECT_AFTER_JOB = 'false'\n"), "{script}");
}

#[test]
fn an_agent_of_azure_says_what_it_can_do() {
    let case = Case {
        pool_labels: Some(strings(&["kinhin-docker", "what=it's"])),
        ..Case::azure()
    };
    let script = case.in_windows().unwrap();
    for part in [
        "[Environment]::SetEnvironmentVariable('kinhin_docker', 'true')\n",
        "[Environment]::SetEnvironmentVariable('what', 'it''s')\n",
        "run.cmd --once > run.log",
    ] {
        assert!(script.contains(part), "{part}\n{script}");
    }
    let reused = Case {
        ephemeral: false,
        ..case
    };
    let script = reused.in_windows().unwrap();
    assert!(script.contains("run.cmd > run.log"), "{script}");
}

#[test]
fn what_windows_containers_cannot_do_is_refused() {
    let not_ported = |forge| BootstrapError::NotPorted {
        forge,
        guest: RegistrationGuest::WindowsContainer,
    };
    let sandboxed = Case {
        sandbox: true,
        ..Case::github()
    };
    let strict = Case {
        isolation: IsolationMode::Strict,
        ..Case::default()
    };
    for (case, error) in [
        (Case::bitbucket(), not_ported(ForgeId::Bitbucket)),
        (strict, not_ported(ForgeId::Gitea)),
        (Case::two_of_a_scale_set(), BootstrapError::WindowsContainerShares),
        (sandboxed, BootstrapError::WindowsContainerShares),
    ] {
        assert_eq!(case.in_windows(), Err(error));
    }
}

#[test]
fn an_image_gets_the_runners_that_someone_vouches_for() {
    let version = RunnerVersion::new("9.8.7").unwrap();
    for (forge, part) in [
        (ForgeId::GitHub, "repos/actions/runner/releases/latest"),
        (ForgeId::Gitea, "gitea-runner-9.8.7-windows-amd64.exe"),
        (ForgeId::Forgejo, "gitea-runner-9.8.7-windows-amd64.exe"),
        (
            ForgeId::GitLab,
            "s3.amazonaws.com/v9.8.7/binaries/gitlab-runner-windows-amd64.exe' $digest (Join-Path $agent 'gitlab-runner.exe')",
        ),
        (
            ForgeId::Buildkite,
            "download/v9.8.7/buildkite-agent-windows-amd64-9.8.7.zip' $digest $agent",
        ),
        (ForgeId::AzureDevOps, "vsts-agent-win-x64-9.8.7.zip"),
    ] {
        let script = agent_script(forge, &version).unwrap();
        assert!(script.contains(part), "{part}\n{script}");
        assert!(!script.contains("{{"), "{script}");
    }
    assert_eq!(agent_script(ForgeId::Bitbucket, &version), None);
    assert!(tools_script().contains("PortableGit"));
}
