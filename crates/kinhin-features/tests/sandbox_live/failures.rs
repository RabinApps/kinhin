//! A sandbox that does less than it says. The run is refused, by name, before anything of the task runs.

use std::fs;
use std::os::unix::fs::{PermissionsExt, symlink};
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_features::tasks::StartError;

use crate::world::{World, attempt};

/// Tries a task with `program` replaced, and returns why it did not run.
async fn refusal(world: &mut World, program: &'static str, replacement: PathBuf) -> String {
    let real = Arc::clone(&world.sandbox.locate);
    world.sandbox.locate = Arc::new(move |name| {
        if name == program {
            Some(replacement.clone())
        } else {
            real(name)
        }
    });
    let ran = world.path("home/ran");
    let mut asked = attempt("weak", &format!("echo x >{}", ran.display()));
    asked.secrets = crate::world::secret("TOKEN", "decoy-value");
    let started = world.start(asked).await;
    let Err(StartError::Refused(problem)) = started else {
        panic!("it was not refused");
    };
    assert!(!ran.exists() && !world.run_folder("weak").exists());
    let status = world.sandbox.status().await;
    assert!(!status.is_usable(), "doctor does not see it");
    problem.describe()
}

/// A bubblewrap that leaves out `flag`.
fn bubblewrap_without(world: &World, flag: &str) -> PathBuf {
    let real = (world.sandbox.locate)("bwrap").unwrap();
    let script = format!(
        "#!/bin/bash\nkept=()\nfor word; do [ \"$word\" = {flag} ] || kept+=(\"$word\"); done\nexec {} \"${{kept[@]}}\"\n",
        real.display()
    );
    let fake = world.path("bwrap");
    fs::write(&fake, script).unwrap();
    fs::set_permissions(&fake, fs::Permissions::from_mode(0o755)).unwrap();
    fake
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn a_namespace_that_is_shared_is_found() {
    // Without `--unshare-pid` a run still has its own: the helper of `srt` that sets the filter makes another one.
    for (flag, name) in [("--unshare-ipc", "ipc"), ("--unshare-net", "net")] {
        let mut world = World::new().await;
        let fake = bubblewrap_without(&world, flag);
        let why = refusal(&mut world, "bwrap", fake).await;
        assert!(
            why.contains(&format!("self-check: it shares the {name} namespace")),
            "{flag}: {why}"
        );
    }
}

/// A copy of `srt` that `change` has changed.
fn other_srt(world: &World, change: &str) -> PathBuf {
    let real = fs::canonicalize((world.sandbox.locate)("srt").unwrap()).unwrap();
    let modules = real
        .ancestors()
        .find(|folder| folder.ends_with("node_modules"))
        .unwrap();
    // Where a run can read it, as it could the real one.
    let copy = world.path("npm/lib/node_modules");
    let output = world.outside(&format!(
        "mkdir -p npm/lib npm/bin && cp -R {} npm/lib/ && cd npm/lib/node_modules/@anthropic-ai/sandbox-runtime && {change} && echo changed",
        modules.display()
    ));
    assert!(output.contains("changed"), "{output}");
    let link = world.path("npm/bin/srt");
    symlink(copy.join("@anthropic-ai/sandbox-runtime/dist/cli.js"), &link).unwrap();
    link
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn a_missing_filter_or_another_version_is_named() {
    for (change, expected) in [
        (
            "rm vendor/seccomp/*/apply-seccomp",
            "apply-seccomp is missing or not executable",
        ),
        (
            "sed -i 's/0.0.83/0.0.84/' package.json",
            "srt: 0.0.84 is installed, kinhin needs 0.0.83",
        ),
        (
            "printf '#!/bin/sh\\nexec \"$@\"\\n' | tee vendor/seccomp/x64/apply-seccomp vendor/seccomp/arm64/apply-seccomp",
            "self-check: ",
        ),
    ] {
        let mut world = World::new().await;
        let srt = other_srt(&world, change);
        let why = refusal(&mut world, "srt", srt).await;
        assert!(why.contains(expected), "{change}: {why}");
        println!("{why}");
    }
}
