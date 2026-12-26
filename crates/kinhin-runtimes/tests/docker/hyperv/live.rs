//! Real Hyper-V VMs. They need a Windows PC with Hyper-V and a user who may manage it:
//!
//! ```text
//! cargo test -p kinhin-runtimes --test docker -- --ignored hyperv::live
//! ```
//!
//! Without a base disk the VMs get an empty one: they start and find no Windows. For the test with a Windows in them, set
//! `KINHIN_HYPERV_DISK` to a `.vhdx` with an installed Windows (generation 2), and `KINHIN_HYPERV_USER` and
//! `KINHIN_HYPERV_PASSWORD` to an administrator in it.

use std::env;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostOs, InstanceId, InstanceState, Runtime as _, RuntimeError, Secret};
use kinhin_runtimes::{GuestAccount, Host, HyperVMachines, HyperVSettings, system_interfaces};
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use super::{now, shared};
use crate::live::{naming, new_ids};
use crate::services;

/// A switch of the test's own: Windows Server has no default one.
const SWITCH: &str = "krtlive";

/// Runs `script` and hands back what it said.
pub fn powershell(script: &str) -> String {
    let mut command = Command::new("powershell");
    let output = command
        .args(["-NoProfile", "-NonInteractive", "-Command", script])
        .output();
    let output = output.unwrap();
    assert!(output.status.success(), "{output:?}");
    String::from_utf8_lossy(&output.stdout).trim().to_owned()
}

/// Removes the switch, also when a test fails.
struct Switch;

impl Switch {
    fn new() -> Self {
        powershell(&format!(
            "if (-not (Get-VMSwitch | Where-Object Name -eq '{SWITCH}')) {{ New-VMSwitch -Name '{SWITCH}' -SwitchType \
             Private }}"
        ));
        Self
    }
}

impl Drop for Switch {
    fn drop(&mut self) {
        powershell(&format!("Remove-VMSwitch -Name '{SWITCH}' -Force"));
    }
}

fn machines(folder: &Path, image: PathBuf, guest: GuestAccount) -> HyperVMachines {
    let settings = HyperVSettings {
        cpus: 2,
        memory_gb: 2,
        switch: SWITCH.to_owned(),
        ..HyperVSettings::new(image, folder.join("machines"), guest)
    };
    machines_with(settings)
}

pub fn machines_with(settings: HyperVSettings) -> HyperVMachines {
    let host = Host {
        os: HostOs::Windows,
        home: env::home_dir().unwrap_or_default(),
        path: env::var_os("PATH"),
        temporary_directory: env::temp_dir(),
        files: Arc::new(SystemOs),
        interfaces: system_interfaces,
    };
    let runner = Arc::new(SystemRunner::new(Reach::Process));
    HyperVMachines::new(settings, naming(), host, services(runner))
}

/// A folder with a long name, as Hyper-V tells it. The one for temporary files can have a short one (`RUNNER~1`).
pub fn folder() -> TempDir {
    tempfile::tempdir_in(env::current_dir().unwrap()).unwrap()
}

/// For VMs that have no account.
pub fn nobody() -> GuestAccount {
    GuestAccount {
        user: "nobody".to_owned(),
        password: Arc::new(|| Ok(Some(Secret::new("none".to_owned())))),
    }
}

async fn use_empty_vm(machines: &HyperVMachines, id: &InstanceId, folder: &Path) -> Result<(), RuntimeError> {
    let cancel = CancellationToken::new();
    machines.provision(id, &shared(), &cancel).await?;
    assert_eq!(machines.state(id).await?, InstanceState::Running);
    assert_eq!(machines.existing_instance_ids().await?, std::slice::from_ref(id));
    let disk = folder.join("machines").join(id.as_str()).join("disk.vhdx");
    assert!(disk.is_file(), "{disk:?}");
    // It is there and runs, so nothing changes and nothing is swept.
    machines.provision(id, &shared(), &cancel).await?;
    machines.sweep_leftovers(Duration::ZERO, now()).await?;
    assert!(disk.is_file(), "{disk:?}");

    let waited = machines.await_ready(id, Duration::from_secs(5), &cancel).await;
    println!("{waited:?}");
    assert!(waited.unwrap_err().to_string().contains("did not start/register"));

    // As after the PC was off. It comes back, with its disk.
    powershell(&format!("Stop-VM -Name '{id}' -TurnOff -Force"));
    assert_eq!(machines.state(id).await?, InstanceState::Stopped);
    machines.provision(id, &shared(), &cancel).await?;
    assert_eq!(machines.state(id).await?, InstanceState::Running);
    Ok(())
}

#[tokio::test]
#[ignore = "needs a Windows PC with Hyper-V"]
async fn a_vm_without_windows_lives_and_leaves_nothing() {
    let (folder, _switch) = (folder(), Switch::new());
    let image = folder.path().join("empty.vhdx");
    powershell(&format!("New-VHD -Path '{}' -SizeBytes 1GB -Dynamic", image.display()));
    let machines = machines(folder.path(), image.clone(), nobody());
    let health = machines.health().await;
    assert!(health.is_ready(), "{health:?}");
    let [id, leftover] = new_ids();

    let used = use_empty_vm(&machines, &id, folder.path()).await;
    let removed = machines.teardown(&id).await;
    used.unwrap();
    removed.unwrap();
    assert_eq!(machines.state(&id).await.unwrap(), InstanceState::Gone);
    machines.teardown(&id).await.unwrap();

    std::fs::create_dir(folder.path().join("machines").join(leftover.as_str())).unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    machines.sweep_leftovers(Duration::ZERO, now()).await.unwrap();
    let left = std::fs::read_dir(folder.path().join("machines")).unwrap().count();
    assert_eq!(left, 0);
    assert!(image.is_file());
}

async fn use_windows(machines: &HyperVMachines, id: &InstanceId) -> Result<(), RuntimeError> {
    let (cancel, minutes) = (CancellationToken::new(), Duration::from_mins(10));
    machines.provision(id, &shared(), &cancel).await?;
    machines.await_ready(id, minutes, &cancel).await?;
    let run = async |script: &str| {
        let script = Secret::new(script.to_owned());
        machines.exec_registration(id, None, script, minutes, &cancel).await
    };
    let result = run("'kinhin'; [Console]::Error.WriteLine('trouble'); exit 3").await?;
    assert_eq!((result.exit_code, &*result.stdout), (3, "kinhin"), "{result:?}");
    assert!(result.stderr.contains("trouble"), "{result:?}");

    // As a runner starts. What a script starts itself may end with its session.
    let start = "$action = New-ScheduledTaskAction -Execute ping.exe -Argument '-n 600 127.0.0.1'
        $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType S4U -RunLevel Highest
        Register-ScheduledTask -TaskName kinhin-test -Action $action -Principal $principal | Out-Null
        Start-ScheduledTask -TaskName kinhin-test";
    let started = run(start).await?;
    assert!(started.succeeded(), "{started:?}");
    let still = run("@(Get-Process ping).Count").await?;
    assert_eq!(still.stdout.trim(), "1", "{still:?}");
    Ok(())
}

#[tokio::test]
#[ignore = "needs a Windows PC with Hyper-V and a disk with Windows"]
async fn windows_in_a_vm_runs_scripts() {
    let Some(image) = env::var_os("KINHIN_HYPERV_DISK").map(PathBuf::from) else {
        println!("skipped: KINHIN_HYPERV_DISK is not set");
        return;
    };
    let guest = GuestAccount {
        user: env::var("KINHIN_HYPERV_USER").unwrap(),
        password: Arc::new(|| Ok(env::var("KINHIN_HYPERV_PASSWORD").ok().map(Secret::new))),
    };
    let (folder, _switch) = (folder(), Switch::new());
    let machines = machines(folder.path(), image, guest);
    let [id, _] = new_ids();
    let used = use_windows(&machines, &id).await;
    let removed = machines.teardown(&id).await;
    used.unwrap();
    removed.unwrap();
}
