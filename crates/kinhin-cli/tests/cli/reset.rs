//! `reset`: `ResetCommandTests`. What it removes has its tests in `kinhin-daemon`. Everything is in the folder of the test.

use kinhin_core::paths::Platform;

use crate::world::World;

/// A user with a config and a state, on Linux.
fn world(answers: &str) -> World {
    let mut world = World::new();
    world.platform = Platform::Linux;
    world.answers = answers.to_owned();
    let config = world.folder.path().join("cfg").display().to_string();
    world.set("XDG_CONFIG_HOME", &config);
    world.write("config.yaml", "docker: {image: runner}\n");
    world.write("state/fleet.json", "{}");
    world
}

fn is_there(world: &World) -> bool {
    world.support().join("config.yaml").exists() && world.support().join("state/fleet.json").exists()
}

/// `testConfirm…`: only `y` or `yes`, and then the word.
#[tokio::test]
async fn it_asks_twice() {
    for answers in [
        "",
        "n\n",
        "\n",
        "yep\n",
        "y\n",
        "y\nyes\n",
        "y\nRESET\n",
        "yes\nresett\n",
        "reset\nreset\n",
    ] {
        let world = world(answers);
        let outcome = world.run(&["reset", "--scope", "config"]).await;
        assert_eq!((outcome.code, outcome.stderr.as_str()), (0, ""), "{answers:?}");
        assert!(
            outcome
                .stdout
                .starts_with("kinhin reset — Config & credentials\n  delete "),
            "{outcome:?}"
        );
        assert!(
            outcome
                .stdout
                .contains("\n  this cannot be undone\n\nProceed? This cannot be undone [y/N]: ")
        );
        assert!(
            outcome.stdout.ends_with("cancelled — nothing was changed\n"),
            "{outcome:?}"
        );
        assert!(is_there(&world), "{answers:?}");
    }
    for answers in ["y\nreset\n", " YES \n reset", "y\r\nreset\r\n"] {
        let world = world(answers);
        let outcome = world.run(&["reset", "--scope", "config"]).await;
        assert_eq!((outcome.code, outcome.stderr.as_str()), (0, ""), "{answers:?}");
        assert!(
            outcome
                .stdout
                .contains("Type reset to erase the above (anything else cancels): ")
        );
        assert!(!is_there(&world), "{answers:?}");
    }
}

#[tokio::test]
async fn a_script_can_leave_the_questions_out_but_not_the_scope() {
    let world = world("");
    let outcome = world.run(&["reset", "--yes"]).await;
    let expected = "kinhin: kinhin reset needs --scope config|daemon|all when stdin is not a terminal (add --yes \
                    to run without prompts)\n";
    assert_eq!((outcome.code, outcome.stderr.as_str()), (2, expected));
    let outcome = world.run(&["reset", "--yes", "--scope", "vms"]).await;
    let expected = "kinhin: --scope must be one of: config, daemon, all\n";
    assert_eq!((outcome.code, outcome.stderr.as_str()), (2, expected));
    let outcome = world.run(&["reset", "--yes", "--scope", "sandbox"]).await;
    assert_eq!((outcome.code, outcome.stdout.as_str()), (1, ""));
    assert!(is_there(&world));

    let outcome = world.run(&["reset", "--yes", "--scope", "config"]).await;
    let expected = "removed config, logs and state\nno stored tokens found\nkinhin has been reset — `kinhin config init` \
                    makes a starter config; store a token with `kinhin auth set`\n";
    assert_eq!((outcome.code, outcome.stdout.as_str()), (0, expected));
    let outcome = world.run(&["reset", "--yes", "--scope", "daemon"]).await;
    let expected =
        "removed the daemon service (kinhin.service)\ndaemon removed — `kinhin daemon install` reinstalls it\n";
    assert_eq!((outcome.code, outcome.stdout.as_str()), (0, expected));
}

/// `testPickScope…`
#[tokio::test]
async fn a_person_gets_a_menu() {
    let mut world = world("1\ny\nreset\n");
    world.is_interactive = true;
    let outcome = world.run(&["reset"]).await;
    assert_eq!(outcome.code, 0, "{outcome:?}");
    assert!(
        outcome
            .stdout
            .starts_with("What should kinhin reset?\n  1. Config & credentials — Stop")
    );
    assert!(
        outcome
            .stdout
            .contains("\nChoice [1-3]: kinhin reset — Config & credentials\n"),
        "{outcome:?}"
    );
    assert!(!is_there(&world));
    for answers in ["", "0\n", "4\n", "all\n"] {
        world.answers = answers.to_owned();
        let outcome = world.run(&["reset"]).await;
        assert_eq!(outcome.code, 2);
        assert_eq!(outcome.stderr, "kinhin: pick a number between 1 and 3\n");
    }
}

#[tokio::test]
async fn what_is_left_behind_is_said() {
    // On a Mac the config may name a `tart`, and this version cannot remove its VMs.
    let mut world = world("");
    world.platform = Platform::MacOs;
    let agents = world.folder.path().join("agents").display().to_string();
    world.set("KINHIN_LAUNCH_AGENTS_DIR", &agents);
    let tools = world.folder.path().join("tools");
    std::fs::create_dir(&tools).unwrap();
    let tart = tools.join(format!("tart{}", std::env::consts::EXE_SUFFIX));
    std::fs::write(&tart, "").unwrap();
    #[cfg(unix)]
    std::fs::set_permissions(&tart, std::os::unix::fs::PermissionsExt::from_mode(0o755)).unwrap();
    world.set("PATH", &tools.display().to_string());
    world.write("config.yaml", "accounts: [");
    let outcome = world.run(&["reset", "--yes", "--scope", "all"]).await;
    assert_eq!(outcome.code, 1);
    let stderr = &outcome.stderr;
    assert!(
        stderr.starts_with("warning: the config could not be read (config: "),
        "{stderr}"
    );
    assert!(
        stderr.contains("\nwarning: this version cannot remove Tart VMs that an earlier daemon left, "),
        "{stderr}"
    );
    // The app looks for this.
    assert!(
        stderr.ends_with(" item(s) were left behind; see the warnings above\n"),
        "{stderr}"
    );
    assert!(outcome.stdout.contains("\nemptied "), "{outcome:?}");
}

#[tokio::test]
async fn what_goes_wrong_has_its_exit_code() {
    let mut world = world("");
    // A folder in the place of the unit, which cannot be removed like a file.
    std::fs::create_dir_all(world.folder.path().join("cfg/systemd/user/kinhin.service")).unwrap();
    let outcome = world.run(&["reset", "--yes", "--scope", "all"]).await;
    assert_eq!((outcome.code, outcome.stdout.as_str()), (1, ""), "{outcome:?}");
    assert!(outcome.stderr.starts_with("kinhin: could not change "), "{outcome:?}");
    assert!(is_there(&world));
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_eq!(world.run(&["reset", "--yes", "--scope", "all"]).await.code, 1);
    assert!(is_there(&world));
}

/// The daemon tests what is removed.
#[tokio::test]
async fn a_mac_can_lose_only_its_sandbox_users() {
    let mut world = world("");
    world.platform = Platform::MacOs;
    let outcome = world.run(&["reset", "--scope", "sandbox", "--yes"]).await;
    let expected = "`kinhin sandbox setup` makes the sandbox users again\n";
    assert!(outcome.stdout.ends_with(expected), "{outcome:?}");
    assert!(is_there(&world));
}
