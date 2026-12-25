//! `kinhin sandbox`: `SandboxCommandTests`.

use kinhin_schema::rpc::IsolationStatusReply;

use crate::world::World;
#[cfg(unix)]
use kinhin_core::paths::Platform;

/// No test can count on a machine with the sandbox, so only what holds everywhere is looked at.
#[tokio::test]
async fn the_status_needs_no_daemon_and_no_config() {
    let world = World::new();
    let shown = world.run(&["sandbox", "status"]).await;
    assert!(shown.stdout.starts_with("tasks can"), "{}", shown.stderr);
    let json = world.run(&["sandbox", "status", "--json"]).await;
    let found: IsolationStatusReply = serde_json::from_str(&json.stdout).unwrap();
    let is_usable = found.engine.unwrap().iter().all(|check| check.ok);
    let quiet = world.run(&["sandbox", "status", "-q"]).await;
    assert_eq!((quiet.code == 0, quiet.stdout.as_str()), (is_usable, ""));
    assert_eq!([shown.code, json.code], [quiet.code; 2]);
}

#[tokio::test]
async fn what_only_a_mac_has_is_refused() {
    refuses_what_only_a_mac_has(&World::new()).await;
}

/// The same, tested on a Mac too. There the test above is about a user who is not root.
#[cfg(unix)]
#[tokio::test]
async fn linux_has_no_users_for_tasks() {
    let mut world = World::new();
    world.platform = Platform::Linux;
    refuses_what_only_a_mac_has(&world).await;
}

async fn refuses_what_only_a_mac_has(world: &World) {
    for command in [
        &["sandbox", "install", "--users", "3"][..],
        &["sandbox", "setup", "--dry-run"],
        &["sandbox", "uninstall"],
        &["sandbox", "uninstall", "--dry-run"],
        &["sandbox", "ephemeral", "create"],
        &["sandbox", "allow-own-user"],
        &["sandbox", "refuse-own-user"],
    ] {
        let refused = world.run(command).await;
        assert_eq!((refused.code, refused.stdout.as_str()), (1, ""), "{command:?}");
        assert!(!refused.stderr.is_empty(), "{command:?}");
    }
}

#[cfg(unix)]
#[tokio::test]
async fn root_on_a_mac_says_whether_tasks_run_as_the_user() {
    use std::os::unix::fs::PermissionsExt;

    let mut world = World::new();
    world.platform = Platform::MacOs;
    let refused = world.run(&["sandbox", "allow-own-user"]).await;
    assert_eq!(refused.code, 1);
    assert!(refused.stderr.contains("this needs root: sudo"), "{}", refused.stderr);
    world.user = 0;
    let library = world.folder.path().join("root/Library/Application Support");
    std::fs::create_dir_all(&library).unwrap();
    for folder in library.ancestors().take(3) {
        std::fs::set_permissions(folder, std::fs::Permissions::from_mode(0o755)).unwrap();
    }
    let allowed = world.run(&["sandbox", "allow-own-user"]).await;
    assert_eq!((allowed.code, allowed.stderr.as_str()), (0, ""));
    assert!(library.join("Kinhin/own-user-sandbox").is_file());
    let refused = world.run(&["sandbox", "refuse-own-user"]).await;
    assert!(
        refused
            .stdout
            .starts_with("sandboxed tasks as your own user are refused"),
        "{}",
        refused.stdout
    );
    assert!(!library.join("Kinhin/own-user-sandbox").exists());
}

/// The disk of a Mac on which only root can write.
#[cfg(unix)]
fn mac_with(files: &[(&str, &str)]) -> World {
    use std::os::unix::fs::PermissionsExt;

    let mut world = World::new();
    world.platform = Platform::MacOs;
    world.user = 0;
    world.set("SUDO_USER", "ann");
    world.set("SUDO_UID", "501");
    let root = world.folder.path().join("root");
    for (path, text) in files {
        let file = root.join(path);
        std::fs::create_dir_all(file.parent().unwrap()).unwrap();
        std::fs::write(&file, text).unwrap();
        std::fs::set_permissions(&file, std::fs::Permissions::from_mode(0o600)).unwrap();
        for folder in file.ancestors().skip(1).take_while(|folder| folder.starts_with(&root)) {
            std::fs::set_permissions(folder, std::fs::Permissions::from_mode(0o755)).unwrap();
        }
    }
    world
}

#[cfg(unix)]
#[tokio::test]
async fn root_on_a_mac_looks_after_the_sandbox_users() {
    let mut world = mac_with(&[("private/etc/passwd", "root\n")]);
    let nothing = world.run(&["sandbox", "uninstall"]).await;
    assert_eq!(
        (nothing.code, nothing.stdout.as_str()),
        (0, "note: no sandbox users are installed\n")
    );
    // There is no helper beside this program.
    for user in [0, 501] {
        world.user = user;
        world.set("USER", "ann");
        let refused = world.run(&["sandbox", "setup", "--users", "3", "--dry-run"]).await;
        assert_eq!(refused.code, 1);
        assert!(
            refused.stderr.contains("without it a run cannot give up launchd"),
            "{}",
            refused.stderr
        );
    }
    world.user = 0;
    world.environment.remove(std::ffi::OsStr::new("SUDO_UID"));
    let refused = world.run(&["sandbox", "setup"]).await;
    assert!(
        refused.stderr.contains("run this with sudo from your own account"),
        "{}",
        refused.stderr
    );
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    let refused = world.run(&["sandbox", "setup"]).await;
    assert!(refused.stderr.contains("cannot mask credentials"), "{}", refused.stderr);
    world.executable = std::sync::Arc::new(|| Err(std::io::ErrorKind::NotFound.into()));
    assert_ne!(world.run(&["sandbox", "setup"]).await.code, 0);
}

/// The commands that the rule for `sudo` names.
#[cfg(unix)]
#[tokio::test]
async fn sudo_gets_a_user_for_one_run() {
    use kinhin_core::tree::Tree;
    use kinhin_testkit::command::Reply;

    const HOME: &str = "/private/var/kinhin-sandbox/runs/_kinhinrun0000000a";
    let list = r#"{"gid":450,"owner":"ann","ownerUID":501,"users":[{"index":1,"uid":451}],"version":1}"#;
    let record = format!("_kinhinrun0000000a 400 450 {HOME}\n");
    let world = mac_with(&[
        ("private/var/kinhin-sandbox/manifest.json", list),
        ("private/var/kinhin-sandbox/runs/slot-1", &record),
    ]);
    let user = [
        ("UniqueID", "400"),
        ("PrimaryGroupID", "450"),
        ("NFSHomeDirectory", HOME),
    ];
    let user = user
        .map(|(name, value)| format!("<key>dsAttrTypeStandard:{name}</key><array><string>{value}</string></array>"));
    let user = format!("<plist version=\"1.0\"><dict>{}</dict></plist>", user.concat());
    world.runner.on("-plist", [Reply::says(user)]);
    let home = world.folder.path().join("root").join(&HOME[1..]);
    std::fs::create_dir(&home).unwrap();
    world.disk.give(&std::fs::File::open(&home).unwrap(), 400, 450).unwrap();

    let became = world.run(&["sandbox", "ephemeral", "run", "1"]).await;
    let line = "became /bin/launchctl asuser 400 /usr/bin/sudo -n -H -u _kinhinrun0000000a /bin/bash";
    assert!(became.stderr.contains(line), "{}", became.stderr);
    let refused = world.run(&["sandbox", "ephemeral", "run", "2"]).await;
    assert!(refused.stderr.contains("nobody is in slot 2"), "{}", refused.stderr);
    // The system here says that every name is taken.
    world.runner.on("-search", [Reply::says("")]);
    let refused = world.run(&["sandbox", "ephemeral", "create"]).await;
    assert!(
        refused.stderr.contains("no free name for a user of one run"),
        "{}",
        refused.stderr
    );
    std::fs::remove_dir(&home).unwrap();
    std::fs::write(
        world.folder.path().join("root/private/var/kinhin-sandbox/runs/slot-1"),
        "",
    )
    .unwrap();
    let probed = world.run(&["sandbox", "ephemeral", "probe"]).await;
    assert_eq!((probed.code, probed.stderr.as_str()), (0, ""));
    let refused = world.run(&["sandbox", "ephemeral", "run", "01"]).await;
    assert_eq!(refused.code, 2);
    assert!(
        refused.stderr.contains("only through the rule for sudo"),
        "{}",
        refused.stderr
    );
}
