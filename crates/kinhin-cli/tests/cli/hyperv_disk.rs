//! `image prepare --hyperv`, on a Windows PC whose PowerShell is scripted: no real one ran this.

use std::env::consts::EXE_SUFFIX;
use std::path::PathBuf;

use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use kinhin_domain::HostOs;
use kinhin_testkit::command::Reply;
use serde_json::json;
use tokio::sync::mpsc::unbounded_channel;

use crate::world::{Outcome, World};

/// A PC with an installer of Windows.
fn pc() -> World {
    let mut world = World::new();
    world.tools.facts.os = HostOs::Windows;
    let folder = world.folder.path().to_owned();
    let powershell = folder.join(format!("powershell{EXE_SUFFIX}"));
    std::fs::write(&powershell, "").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&powershell, std::fs::Permissions::from_mode(0o755)).unwrap();
    }
    world.set("PATH", folder.to_str().unwrap());
    std::fs::write(folder.join("windows.iso"), "").unwrap();
    world
}

fn target(world: &World) -> PathBuf {
    world.folder.path().join("it's new.vhdx")
}

async fn prepare(world: &World, target: &str, more: &[&str]) -> Outcome {
    let installer = world.folder.path().join("windows.iso");
    let command = ["image", "prepare", "--hyperv", "--target", target, "--windows-iso"];
    let all = [&command[..], &[installer.to_str().unwrap()], more].concat();
    world.run(&all).await
}

/// What PowerShell says up to the end, when every step works.
fn script_success(world: &World, steps: usize) {
    let says = |value: serde_json::Value| Reply::says(BASE64_STANDARD.encode(value.to_string()));
    let ran = || says(json!({ "exit_code": 0, "stdout": "", "stderr": "" }));
    // Clearing up, unpacking and starting say nothing.
    let quiet = (0..3).map(|_| Reply::says(""));
    let ended = says(json!({ "machines": [], "folders": [] }));
    let answers = quiet.chain((0..=steps).map(|_| ran())).chain([ended, Reply::says("")]);
    world.runner.on("-Command", answers);
}

#[tokio::test]
async fn a_base_disk_is_made_from_an_installer() {
    let world = pc();
    script_success(&world, 3);
    let target = target(&world);
    let path = target.to_str().unwrap();
    let made = prepare(&world, path, &["--edition", "Windows 11 Pro"]).await;
    assert_eq!(made.code, 0, "{made:?}");
    assert!(made.stderr.contains("Windows needs a license"), "{made:?}");
    let quoted = path.replace('\'', "''");
    assert_eq!(
        made.stdout,
        format!(
            "base disk ready: {path}\nto use it, put this into your config:\n  hyperv:\n    image: '{quoted}'\n    user: \
             'kinhin'\n"
        )
    );

    // With a script of the user there is one step more.
    let world = pc();
    script_success(&world, 4);
    let script = world.folder.path().join("tools.ps1");
    std::fs::write(&script, "choco install git").unwrap();
    let made = prepare(&world, path, &["--provision-script", script.to_str().unwrap()]).await;
    assert_eq!(made.code, 0, "{made:?}");
}

#[tokio::test]
async fn what_makes_no_disk_is_said() {
    let world = pc();
    let target = target(&world);
    let path = target.to_str().unwrap();
    let wrong = prepare(&world, "windows", &[]).await;
    assert_eq!(wrong.code, 2);
    assert!(wrong.stderr.contains("the path of a new .vhdx file"), "{wrong:?}");
    let wrong = prepare(&world, path, &["--provision-script", "missing.ps1"]).await;
    assert_eq!(wrong.code, 2);
    assert!(wrong.stderr.contains("missing.ps1 cannot be read"), "{wrong:?}");
    let missing = [
        "image",
        "prepare",
        "--hyperv",
        "--target",
        path,
        "--windows-iso",
        "missing.iso",
    ];
    let wrong = world.run(&missing).await;
    assert!(
        wrong
            .stderr
            .contains("--windows-iso missing.iso: there is no such file"),
        "{wrong:?}"
    );
    for incomplete in [
        &missing[..5],
        &["image", "prepare", "--edition", "Windows 11 Pro"],
        &["image", "prepare", "--disk-gb", "99"],
    ] {
        assert_eq!(world.run(incomplete).await.code, 2, "{incomplete:?}");
    }
    assert!(world.runner.calls().is_empty());

    world.runner.on("-Command", [Reply::fails(1, "Access is denied.")]);
    let failed = prepare(&world, path, &[]).await;
    assert_eq!(failed.code, 4);
    assert!(failed.stderr.contains("Access is denied."), "{failed:?}");

    let mut world = pc();
    world.tools.facts.os = HostOs::Linux;
    let failed = prepare(&world, path, &[]).await;
    assert!(
        failed.stderr.contains("Hyper-V VMs only run on a Windows PC"),
        "{failed:?}"
    );
}

#[tokio::test]
async fn making_a_disk_can_be_cancelled() {
    let world = pc();
    world
        .runner
        .on("-Command", [Reply::says(""), Reply::Hangs, Reply::says("")]);
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    interrupt.send(()).unwrap();
    let target = target(&world);
    let cancelled = prepare(&world, target.to_str().unwrap(), &[]).await;
    assert_eq!(cancelled.code, 130, "{cancelled:?}");
}
