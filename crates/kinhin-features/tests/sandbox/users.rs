//! What root does with the sandbox users. `SandboxUserInstallerTests`, `EphemeralUserRootTests` and `SandboxUserStatusTests`.

use std::fs::{self, Permissions};
use std::os::unix::fs::{PermissionsExt, symlink};
use std::path::Path;
use std::sync::Arc;

use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::tree::Tree;
use kinhin_features::sandbox::{EphemeralCommand, EphemeralEnd, INSTALL_USERS, InstallOptions};

use crate::fake_mac::{ANN, FakeMac, result};

const RULE: &str = "private/etc/sudoers.d/kinhin-sandbox";
const LIST: &str = "private/var/kinhin-sandbox/manifest.json";
const HOME: &str = "private/var/kinhin-sandbox/runs/_kinhinrun0000000a";
const SLOT: &str = "private/var/kinhin-sandbox/runs/slot-1";

fn options(users: Option<u32>, is_dry_run: bool) -> InstallOptions {
    InstallOptions { users, is_dry_run }
}

/// What an installation told, or why it failed.
async fn install(mac: &FakeMac, user: u32, options: InstallOptions) -> Result<String, String> {
    let mut told = Vec::new();
    let done = mac.installer(user).install(options, |line| told.push(line)).await;
    done.map(|()| told.join("\n")).map_err(|error| error.to_string())
}

async fn uninstall(mac: &FakeMac, user: u32, is_dry_run: bool) -> Result<String, String> {
    let mut told = Vec::new();
    let done = mac.installer(user).uninstall(is_dry_run, |line| told.push(line)).await;
    done.map(|()| told.join("\n")).map_err(|error| error.to_string())
}

async fn root(mac: &FakeMac, words: &[&str]) -> Result<EphemeralEnd, String> {
    let words: Vec<_> = words.iter().map(ToString::to_string).collect();
    let command = EphemeralCommand::parse(&words).unwrap();
    mac.ephemeral().run(command).await.map_err(|error| error.to_string())
}

/// Makes the user of a run.
async fn create(mac: &FakeMac, digits: &'static str) -> Result<String, String> {
    mac.state().digits.push_back(digits);
    root(mac, &["create"]).await.map(|end| match end {
        EphemeralEnd::Print(text) => text,
        EphemeralEnd::Become(words) => panic!("{words:?}"),
    })
}

fn has(result: Result<impl std::fmt::Debug, String>, part: &str) {
    let why = result.unwrap_err();
    assert!(why.contains(part), "{why}");
}

fn write(path: &Path, text: &str) {
    // The rule for `sudo` is a file that not even its owner writes to.
    drop(fs::set_permissions(path, Permissions::from_mode(0o600)));
    fs::write(path, text).unwrap();
    fs::set_permissions(path, Permissions::from_mode(0o600)).unwrap();
}

#[tokio::test]
async fn an_installation_makes_what_swift_makes_and_goes_without_a_trace() {
    let mac = FakeMac::new();
    let before = fs::read_to_string(mac.at("private/etc/passwd")).unwrap();
    let told = install(&mac, 0, options(None, false)).await.unwrap();
    assert!(
        told.ends_with("installed 2 sandbox users for ann; check with `kinhin sandbox status`"),
        "{told}"
    );
    let list = "{\"gid\":450,\"owner\":\"ann\",\"ownerUID\":501,\
                \"users\":[{\"index\":1,\"uid\":451},{\"index\":2,\"uid\":452}],\"version\":1}\n";
    assert_eq!(fs::read_to_string(mac.at(LIST)).unwrap(), list);
    let user = mac.state().users["_kinhinsb1"].clone();
    assert_eq!((user["UniqueID"].as_str(), user["IsHidden"].as_str()), ("451", "1"));
    assert_eq!(user["NFSHomeDirectory"], "/private/var/kinhin-sandbox/_kinhinsb1");
    let listed = fs::read_to_string(mac.at("private/etc/passwd")).unwrap();
    let line = "_kinhinsb2:*:452:450:kinhin sandbox:/private/var/kinhin-sandbox/_kinhinsb2:/usr/bin/false\n";
    assert!(listed.starts_with(&before) && listed.ends_with(line), "{listed}");
    let mode = fs::metadata(mac.at(RULE)).unwrap().permissions().mode() & 0o777;
    assert_eq!(mode, 0o440);
    let copied = fs::read_to_string(mac.at("private/var/kinhin-sandbox/bin/kinhin")).unwrap();
    assert_eq!(copied, "app/kinhin");

    // Again it repairs, and can add users.
    let again = install(&mac, 0, options(Some(3), false)).await.unwrap();
    assert!(
        again.ends_with("updated 3 sandbox users for ann; check with `kinhin sandbox status`"),
        "{again}"
    );
    assert!(!again.contains("-create /Users/_kinhinsb1 ") && again.contains("-create /Users/_kinhinsb3 "));
    has(
        install(&mac, 0, options(Some(1), false)).await,
        "3 users are installed. Uninstall to have fewer",
    );

    create(&mac, "0000000a").await.unwrap();
    let shown = uninstall(&mac, 0, true).await.unwrap();
    assert!(
        shown.starts_with("`sudo kinhin sandbox uninstall` would do this, as root:"),
        "{shown}"
    );
    let told = uninstall(&mac, 0, false).await.unwrap();
    assert!(
        told.contains("rm -rf -x /private/var/kinhin-sandbox/runs/_kinhinrun0000000a"),
        "{told}"
    );
    assert!(!mac.at("private/var/kinhin-sandbox").exists() && !mac.at(RULE).exists());
    assert_eq!(fs::read_to_string(mac.at("private/etc/passwd")).unwrap(), before);
    assert_eq!(mac.counts(), (1, 0));
    assert_eq!(
        uninstall(&mac, 0, false).await.unwrap(),
        "note: no sandbox users are installed"
    );
}

#[tokio::test]
async fn a_dry_run_shows_the_steps_and_does_none() {
    let mac = FakeMac::new();
    let told = install(&mac, ANN, options(Some(1), true)).await.unwrap();
    let expected = [
        "`sudo kinhin sandbox install` would do this, as root:",
        "mkdir /private/var/kinhin-sandbox (owner 0:0, mode 0755)",
        "write /private/var/kinhin-sandbox/manifest.json (owner 0:0, mode 0644):",
        "/usr/bin/dscl . -create /Groups/_kinhinsb PrimaryGroupID 450",
        "mkdir /private/var/kinhin-sandbox/_kinhinsb1 (owner 451:450, mode 0700)",
        "write /private/var/kinhin-sandbox/locks/_kinhinsb1.lock (owner 501:0, mode 0600):",
        "to /private/var/kinhin-sandbox/bin/kinhin (owner 0:0, mode 0755)",
        "change these lines of /private/etc/passwd, keeping every other:\n    + _kinhinsb1:*:451:",
        "after `visudo -cf` accepts it",
        "\n    ann ALL = (root) NOPASSWD: NOSETENV: KINHIN_EPHEMERAL",
    ];
    for part in expected {
        assert!(told.contains(part), "{part}\n{told}");
    }
    assert!(!mac.at("private/var/kinhin-sandbox").exists());
    has(
        install(&mac, ANN, options(None, false)).await,
        "this needs root: sudo \"$(command -v kinhin)\" sandbox install",
    );

    let mac = FakeMac::installed().await;
    let told = uninstall(&mac, ANN, true).await.unwrap();
    for part in [
        "remove /private/etc/sudoers.d/kinhin-sandbox",
        "rmdir /private/var/kinhin-sandbox (only if empty)",
        "- _kin",
    ] {
        assert!(told.contains(part), "{told}");
    }
    has(uninstall(&mac, ANN, false).await, "--dry-run shows what it does");
    assert!(mac.at(RULE).exists());
}

#[tokio::test]
async fn an_installation_is_refused_when_something_is_in_the_way() {
    let mac = FakeMac::new();
    let mut installer = mac.installer(0);
    for caller in [
        None,
        Some(("root".to_owned(), 0)),
        Some(("a b".to_owned(), 501)),
        Some(("ann".to_owned(), 7)),
    ] {
        installer.caller = caller;
        let refused = installer.install(InstallOptions::default(), |_| {}).await.unwrap_err();
        assert_eq!(
            refused.to_string(),
            "run this with sudo from your own account, not from a root shell"
        );
    }
    for count in [0, 9] {
        has(
            install(&mac, 0, options(Some(count), false)).await,
            "the pool has 1 to 8 users",
        );
    }
    // Names that somebody else has.
    mac.state().users.insert("_kinhinsb5".to_owned(), [].into());
    mac.state().groups.insert("_kinhinsb".to_owned(), [].into());
    write(&mac.at(RULE), "");
    fs::create_dir_all(mac.at("private/var/kinhin-sandbox/mine")).unwrap();
    has(
        install(&mac, 0, options(None, false)).await,
        "the group _kinhinsb, the user _kinhinsb5, /private/etc/sudoers.d/kinhin-sandbox, /private/var/kinhin-sandbox \
         already exists and kinhin did not create it. Nothing was changed",
    );

    let mac = FakeMac::new();
    fs::remove_file(mac.at("app/kinhin-macos-helper")).unwrap();
    has(
        install(&mac, 0, options(None, false)).await,
        "without it a run cannot give up launchd",
    );

    let mac = FakeMac::new();
    write(&mac.at("private/etc/passwd"), "_kinhinsb1:*:7:7:::\n");
    has(
        install(&mac, 0, options(None, false)).await,
        "already lists _kinhinsb1 differently",
    );
    write(&mac.at("private/etc/passwd"), "");
    has(
        install(&mac, 0, options(None, false)).await,
        "is not a file kinhin can read; nothing was changed",
    );

    let mac = FakeMac::new();
    mac.state().answers = vec![("-search", result(0, "somebody\n", ""))];
    has(
        install(&mac, 0, options(None, false)).await,
        "no free number for a sandbox user or their group",
    );
    mac.state().answers = vec![("-search", result(1, "", "no server"))];
    has(install(&mac, 0, options(None, false)).await, "failed: no server");
    mac.state().answers = vec![("-read", result(1, "", "no server"))];
    has(
        install(&mac, 0, options(None, false)).await,
        "could not look up /Groups/_kinhinsb: no server",
    );
    for text in ["", "<plist version=\"1.0\"><array/></plist>"] {
        mac.state().answers = vec![("-read", result(0, text, ""))];
        has(
            install(&mac, 0, options(None, false)).await,
            "could not read the record /Groups/_kinhinsb",
        );
    }
}

#[tokio::test]
async fn an_installation_of_another_shape_is_not_touched() {
    let mac = FakeMac::installed().await;
    let mut other = mac.installer(0);
    other.caller = Some(("bob".to_owned(), 502));
    let refused = other.install(InstallOptions::default(), |_| {}).await.unwrap_err();
    assert_eq!(
        refused.to_string(),
        "the sandbox users are installed for ann. Uninstall them first"
    );

    mac.state().users.insert("_kinhinsb3".to_owned(), [].into());
    has(
        install(&mac, 0, options(Some(3), false)).await,
        "the user _kinhinsb3 already exists and kinhin did not create it",
    );
    let change = |attribute: &str, value: &str| {
        let mut state = mac.state();
        let user = state.users.get_mut("_kinhinsb1").unwrap();
        user.insert(attribute.to_owned(), value.to_owned());
    };
    for (attribute, right) in [
        ("UniqueID", "451"),
        ("PrimaryGroupID", "450"),
        ("NFSHomeDirectory", "/private/var/kinhin-sandbox/_kinhinsb1"),
    ] {
        change(attribute, "7");
        has(
            install(&mac, 0, options(None, false)).await,
            "the user _kinhinsb1 is not as kinhin created it",
        );
        change(attribute, right);
    }
    let gid = |id: &str| {
        let mut state = mac.state();
        state
            .groups
            .get_mut("_kinhinsb")
            .unwrap()
            .insert("PrimaryGroupID".to_owned(), id.to_owned());
    };
    gid("7");
    has(
        install(&mac, 0, options(None, false)).await,
        "the group _kinhinsb is not the one kinhin created",
    );

    // Somebody was added to it.
    gid("450");
    let member = ("GroupMembership".to_owned(), "bob".to_owned());
    mac.state().groups.get_mut("_kinhinsb").unwrap().extend([member]);
    let told = uninstall(&mac, 0, true).await.unwrap();
    assert!(
        told.contains("note: the group _kinhinsb was changed by someone"),
        "{told}"
    );
    gid("7");

    // What changed stays, and is told.
    change("UniqueID", "7");
    fs::remove_dir_all(mac.at("private/var/kinhin-sandbox/_kinhinsb2")).unwrap();
    // Nobody but root can write into it: it is read-only.
    fs::remove_file(mac.at(RULE)).unwrap();
    write(&mac.at(RULE), "# mine\n");
    let told = uninstall(&mac, 0, false).await.unwrap();
    for note in [
        "note: /private/etc/sudoers.d/kinhin-sandbox was not written by kinhin and is left in place",
        "note: the user _kinhinsb1 is no longer the one kinhin created and is left in place",
        "note: the group _kinhinsb was changed by someone and is left in place",
    ] {
        assert!(told.contains(note), "{told}");
    }
    assert!(mac.state().users.contains_key("_kinhinsb1") && !told.contains("pkill -9 -U 451"));

    for (text, why) in [("{}", "holds values that kinhin does not write"), ("", "holds values")] {
        let mac = FakeMac::installed().await;
        write(&mac.at(LIST), text);
        has(install(&mac, 0, options(None, false)).await, why);
        has(uninstall(&mac, 0, false).await, why);
    }
}

#[tokio::test]
async fn an_installation_that_was_cut_off_is_completed() {
    for broken in 0.. {
        let mac = FakeMac::new();
        mac.tree.fail_after(broken);
        let cut_off = install(&mac, 0, options(None, false)).await;
        if mac.tree.take_failure() {
            assert!(cut_off.is_ok() && broken > 50);
            break;
        }
        let again = install(&mac, 0, options(None, false)).await;
        assert!(again.is_ok(), "{broken}: {cut_off:?}, then {again:?}");
        assert!(uninstall(&mac, 0, false).await.is_ok());
        assert!(!mac.at("private/var/kinhin-sandbox").exists());
    }
    for broken in 0.. {
        let mac = FakeMac::new();
        mac.state().failure = Some(broken);
        let cut_off = install(&mac, 0, options(None, false)).await;
        if mac.state().failure.take().is_some() {
            assert!(cut_off.is_ok() && broken > 20);
            break;
        }
        assert!(cut_off.is_err(), "{broken}");
        let again = install(&mac, 0, options(None, false)).await;
        assert!(again.is_ok(), "{broken}: {cut_off:?}, then {again:?}");
    }
}

#[tokio::test]
async fn a_repair_that_cannot_look_changes_nothing() {
    for broken in 0.. {
        let mac = FakeMac::installed().await;
        mac.state().failure = Some(broken);
        let repaired = install(&mac, 0, options(None, false)).await;
        let is_over = mac.state().failure.take().is_some();
        assert_eq!(repaired.is_ok(), is_over, "{broken}: {repaired:?}");
        assert!(mac.users().status(true).await.is_ok(), "{broken}");
        if is_over {
            break;
        }
    }
    let mac = FakeMac::installed().await;
    fs::remove_file(mac.at("app/kinhin")).unwrap();
    has(install(&mac, 0, options(None, false)).await, "opening ");
}

#[tokio::test]
async fn one_that_was_cut_off_can_be_removed_and_so_can_a_removal() {
    for broken in 0.. {
        let mac = FakeMac::new();
        mac.state().failure = Some(broken);
        let is_over = install(&mac, 0, options(None, false)).await.is_ok();
        mac.state().failure = None;
        let removed = uninstall(&mac, 0, false).await;
        assert!(removed.is_ok(), "{broken}: {removed:?}");
        assert_eq!(mac.counts(), (1, 0), "{broken}");
        if is_over {
            break;
        }
    }
    for (of_tree, step) in [(true, 5), (false, 1)] {
        // The disk is asked hundreds of times, and often the same.
        for broken in (0..).step_by(step) {
            let mac = FakeMac::installed().await;
            create(&mac, "0000000a").await.unwrap();
            if of_tree {
                mac.tree.fail_after(broken);
            } else {
                mac.state().failure = Some(broken);
            }
            let cut_off = uninstall(&mac, 0, false).await;
            let is_over = mac.tree.take_failure() || mac.state().failure.take().is_some();
            let again = uninstall(&mac, 0, false).await;
            assert!(again.is_ok(), "{broken}: {cut_off:?}, then {again:?}");
            // At the very end only an empty folder can stay, which is in nobody's way.
            let left = fs::read_dir(mac.at("private/var/kinhin-sandbox"));
            assert_eq!(left.map_or(0, Iterator::count), 0, "{broken}");
            assert_eq!(mac.counts(), (1, 0), "{broken}");
            if is_over {
                break;
            }
        }
    }
}

#[tokio::test]
async fn the_rules_for_sudo_stay_good() {
    let mac = FakeMac::new();
    mac.state().answers = vec![(
        "visudo -cf /private/etc/sudoers.d/.kinhin-sandbox.kinhin.tmp",
        result(1, "", "syntax"),
    )];
    has(install(&mac, 0, options(None, false)).await, "failed: syntax");
    assert!(!mac.at(RULE).exists());
    mac.state().answers = vec![("visudo -c", result(1, "", "another file"))];
    mac.state().answers.insert(0, ("visudo -cf", result(0, "", "")));
    has(install(&mac, 0, options(None, false)).await, "failed: another file");
    assert!(!mac.at(RULE).exists());
    write(&mac.at(RULE), "# before\n");
    has(install(&mac, 0, options(None, false)).await, "failed: another file");
    assert_eq!(fs::read_to_string(mac.at(RULE)).unwrap(), "# before\n");
}

#[tokio::test]
async fn nothing_is_removed_while_somebody_runs_a_task() {
    let mac = FakeMac::installed().await;
    let lock = mac.at("private/var/kinhin-sandbox/locks/_kinhinsb2.lock");
    let held = FileLock::acquire(&*mac.rig.os, &lock, IfHeld::Fail).unwrap();
    has(
        uninstall(&mac, 0, false).await,
        "a task is running as _kinhinsb2. Wait for it, or stop it, first",
    );
    let status = mac.users().status(false).await;
    assert!(status.users[1].is_busy && !status.users[0].is_busy);
    drop(held);
    create(&mac, "0000000a").await.unwrap();
    mac.state().processes.insert(400);
    has(
        uninstall(&mac, 0, false).await,
        "a task is running as _kinhinrun0000000a",
    );
    write(&mac.at(SLOT), "root 0 0 /\n");
    has(
        uninstall(&mac, 0, false).await,
        "slot 1 does not hold a user that kinhin made",
    );
    // Only root can read these.
    let top = mac.at("private/etc");
    let rule = mac.at(RULE);
    let slot = mac.at(SLOT);
    fs::remove_file(&slot).unwrap();
    symlink(&top, &slot).unwrap();
    fs::remove_file(&rule).unwrap();
    symlink(&top, &rule).unwrap();
    let told = uninstall(&mac, ANN, true).await.unwrap();
    assert!(told.contains("note: only root can read who is in slot 1"), "{told}");
    assert!(told.contains("remove /private/etc/sudoers.d/kinhin-sandbox"), "{told}");
    assert!(uninstall(&mac, 0, true).await.is_err());
    // A slot that was only claimed.
    fs::remove_file(&slot).unwrap();
    write(&slot, "");
    assert!(
        uninstall(&mac, ANN, true)
            .await
            .unwrap()
            .contains("remove /private/var/kinhin-sandbox/runs/slot-1")
    );
}

#[tokio::test]
async fn root_makes_a_user_for_one_run_and_removes_it() {
    let mac = FakeMac::installed().await;
    let made = create(&mac, "0000000a").await.unwrap();
    let home = "/private/var/kinhin-sandbox/runs/_kinhinrun0000000a";
    assert_eq!(made, format!("1 _kinhinrun0000000a 400 450 {home}\n"));
    let second = create(&mac, "0000000b").await.unwrap();
    assert!(second.starts_with("2 _kinhinrun0000000b 401 450 "), "{second}");
    let shell = root(&mac, &["run", "1"]).await.unwrap();
    let line = "/bin/launchctl asuser 400 /usr/bin/sudo -n -H -u _kinhinrun0000000a /bin/bash --noprofile --norc -s";
    assert_eq!(
        shell,
        EphemeralEnd::Become(line.split(' ').map(str::to_owned).collect())
    );
    has(root(&mac, &["run", "3"]).await, "nobody is in slot 3");
    has(
        root(&mac, &["probe"]).await,
        "users of an earlier run are left: _kinhinrun0000000a, _kinhinrun0000000b",
    );
    mac.state().processes.extend([400, 401]);
    assert!(root(&mac, &["probe"]).await.is_ok());

    let done = root(&mac, &["remove", "1"]).await.unwrap();
    assert_eq!(done, EphemeralEnd::Print(String::new()));
    assert_eq!(mac.runs(), ["_kinhinrun0000000b", "slot-2"]);
    assert!(!mac.state().processes.contains(&400));
    // A second time there is nothing to do.
    assert!(root(&mac, &["remove", "1"]).await.is_ok());
    // A home that is left keeps its number from the next user.
    fs::create_dir(mac.at(HOME)).unwrap();
    let folder = fs::File::open(mac.at(HOME)).unwrap();
    mac.tree.give(&folder, 400, 450).unwrap();
    assert!(
        create(&mac, "0000000c")
            .await
            .unwrap()
            .starts_with("3 _kinhinrun0000000c 402 ")
    );
}

#[tokio::test]
async fn root_does_it_only_for_the_one_who_installed_them() {
    let commands = [vec!["create"], vec!["probe"], vec!["run", "1"], vec!["remove", "1"]];
    let mac = FakeMac::new();
    for words in &commands {
        has(root(&mac, words).await, "the sandbox users are not installed");
    }
    let mac = FakeMac::installed().await;
    for caller in [None, Some("0"), Some("502"), Some("")] {
        mac.state().caller = caller.map(str::to_owned);
        for words in &commands {
            has(
                root(&mac, words).await,
                "only the user the sandbox users were installed for may use them",
            );
        }
    }
    mac.state().caller = Some("501".to_owned());
    let mut other = mac.ephemeral();
    other.machine = mac.machine(ANN);
    assert!(
        other
            .run(EphemeralCommand::Create)
            .await
            .unwrap_err()
            .to_string()
            .contains("this needs root")
    );
    let runs = mac.at("private/var/kinhin-sandbox/runs");
    fs::set_permissions(&runs, Permissions::from_mode(0o777)).unwrap();
    has(
        root(&mac, &["create"]).await,
        "is missing or not a folder only root can change",
    );
    for words in [
        vec![],
        vec!["run"],
        vec!["run", "0"],
        vec!["run", "51"],
        vec!["run", "01"],
        vec!["remove", "x"],
    ] {
        let words: Vec<_> = words.iter().map(ToString::to_string).collect();
        assert_eq!(EphemeralCommand::parse(&words), None);
    }
}

#[tokio::test]
async fn a_user_that_cannot_be_made_leaves_nothing() {
    let mac = FakeMac::installed().await;
    has(
        create(&mac, "short").await,
        "no name could be made for a user of one run",
    );
    assert!(mac.runs().is_empty());
    // A name that is taken is not used.
    mac.state().users.insert("_kinhinrun0000000a".to_owned(), [].into());
    mac.state().digits.push_back("0000000a");
    assert!(create(&mac, "0000000b").await.unwrap().contains("_kinhinrun0000000b"));
    mac.state().digits.extend(["0000000a"; 15]);
    has(create(&mac, "0000000a").await, "no free name for a user of one run");
    // A number that somebody has is skipped.
    let id = [("UniqueID".to_owned(), "401".to_owned())];
    mac.state().users.insert("bob".to_owned(), id.into());
    assert!(
        create(&mac, "0000000c")
            .await
            .unwrap()
            .starts_with("3 _kinhinrun0000000c 402 ")
    );
    mac.state().answers = vec![("-search", result(0, "somebody\n", ""))];
    has(create(&mac, "0000000d").await, "no slot is free for a user of one run");
    assert_eq!(mac.runs().len(), 4);
    // The system says something else than it was told.
    mac.state().answers = vec![("-create /Users/_kinhinrun0000000d NFSHomeDirectory", result(0, "", ""))];
    has(
        create(&mac, "0000000d").await,
        "_kinhinrun0000000d is not a user as kinhin makes them",
    );
    assert_eq!(mac.runs().len(), 4);
}

#[tokio::test]
async fn a_failure_while_a_user_is_made_is_told_and_cleaned_up() {
    for of_tree in [true, false] {
        for broken in 0.. {
            let mac = FakeMac::installed().await;
            if of_tree {
                mac.tree.fail_after(broken);
            } else {
                mac.state().failure = Some(broken);
            }
            mac.state().digits.extend(["0000000a"; 3]);
            let made = root(&mac, &["create"]).await;
            let is_over = mac.tree.take_failure() || mac.state().failure.take().is_some();
            if is_over {
                assert!(made.is_ok());
                break;
            }
            if made.is_err() {
                assert!(mac.runs().is_empty(), "{of_tree} {broken}: {made:?} {:?}", mac.runs());
                assert!(!mac.state().users.contains_key("_kinhinrun0000000a"));
            }
        }
    }
}

#[tokio::test]
async fn a_user_that_is_half_removed_keeps_its_slot() {
    for command in ["remove", "run", "probe"] {
        for of_tree in [true, false] {
            for broken in 0.. {
                let mac = FakeMac::installed().await;
                create(&mac, "0000000a").await.unwrap();
                if command == "probe" {
                    mac.state().processes.insert(400);
                }
                if of_tree {
                    mac.tree.fail_after(broken);
                } else {
                    mac.state().failure = Some(broken);
                }
                let words = if command == "probe" {
                    vec![command]
                } else {
                    vec![command, "1"]
                };
                let done = root(&mac, &words).await;
                let is_over = mac.tree.take_failure() || mac.state().failure.take().is_some();
                assert_eq!(done.is_ok(), is_over, "{command} {of_tree} {broken}: {done:?}");
                assert!(root(&mac, &["remove", "1"]).await.is_ok(), "{of_tree} {broken}");
                assert!(mac.runs().is_empty() && mac.state().users.len() == 3);
                if is_over {
                    break;
                }
            }
        }
    }
}

#[tokio::test(start_paused = true)]
async fn what_does_not_go_is_told() {
    let mac = FakeMac::installed().await;
    create(&mac, "0000000a").await.unwrap();
    let refused = async |mac: &FakeMac, part: &str| {
        has(root(mac, &["remove", "1"]).await, part);
        assert!(mac.at(SLOT).exists());
    };
    mac.state().processes.insert(400);
    mac.state().is_stubborn = true;
    refused(&mac, "the processes of the user 400 do not end").await;
    mac.state().is_stubborn = false;
    mac.state().leftovers.insert(400);
    refused(&mac, "/private/tmp/left of the user 400 could not be removed").await;
    mac.state().leftovers.clear();
    mac.state().answers = vec![("pgrep", result(3, "", ""))];
    refused(&mac, "/usr/bin/pgrep -U 400 ended with 3").await;
    mac.state().answers = vec![("/bin/rm", result(0, "", ""))];
    refused(&mac, "_kinhinrun0000000a or its home could not be removed").await;
    mac.state().answers.clear();

    // What is not as kinhin made it stays.
    let changed = [
        ("UniqueID", "501"),
        ("PrimaryGroupID", "20"),
        ("NFSHomeDirectory", "/Users/ann"),
    ];
    for (attribute, value) in changed {
        let record = [(attribute.to_owned(), value.to_owned())];
        mac.state().users.insert("_kinhinrun0000000a".to_owned(), record.into());
        refused(&mac, "is not a user as kinhin makes them, so it stays").await;
        has(root(&mac, &["run", "1"]).await, "is not a user as kinhin makes them");
    }
    mac.state().users.remove("_kinhinrun0000000a");
    fs::remove_dir(mac.at(HOME)).unwrap();
    write(&mac.at(HOME), "");
    refused(&mac, "is not the home of a user of one run, so it stays").await;
    fs::remove_file(mac.at(HOME)).unwrap();
    fs::create_dir(mac.at(HOME)).unwrap();
    // Of root, as when it was cut off before the user got it.
    assert!(root(&mac, &["remove", "1"]).await.is_ok());
    for text in [
        "_kinhinrun0000000a 400 451 /private/var/kinhin-sandbox/runs/_kinhinrun0000000a\n",
        "x\n",
    ] {
        write(&mac.at(SLOT), text);
        let slot = fs::File::open(mac.at(SLOT)).unwrap();
        // It can have the number of a file that is gone.
        mac.tree.give(&slot, 0, 0).unwrap();
        refused(&mac, "slot 1 does not hold a user that kinhin made").await;
    }
}

#[tokio::test]
async fn the_status_says_what_is_wrong() {
    let mac = FakeMac::new();
    let status = mac.users().status(true).await;
    assert!(!status.is_installed && !status.is_ok() && status.fix == Some(INSTALL_USERS));

    let mac = FakeMac::installed().await;
    let status = mac.users().status(true).await;
    assert!(status.is_ok(), "{status:?}");
    assert_eq!(
        (status.owner.as_deref(), status.makes_users, status.fix),
        (Some("ann"), Some(true), None)
    );
    assert_eq!((status.users[0].name.as_str(), status.users[0].id), ("_kinhinsb1", 451));
    assert_eq!(mac.users().problem().await, None);
    let mut other = mac.users();
    other.machine = mac.machine(502);
    let status = other.status(true).await;
    assert_eq!(
        status.problems,
        ["the sandbox users are installed for ann, not for you"]
    );

    // Everything is broken.
    let base = "private/var/kinhin-sandbox";
    mac.state().users.remove("_kinhinsb1");
    fs::set_permissions(mac.at(base).join("_kinhinsb1"), Permissions::from_mode(0o755)).unwrap();
    fs::remove_file(mac.at(base).join("locks/_kinhinsb1.lock")).unwrap();
    fs::remove_file(mac.at(base).join("bin/kinhin")).unwrap();
    fs::remove_file(mac.at(RULE)).unwrap();
    write(&mac.at("private/etc/passwd"), "root\n");
    mac.state().answers = vec![("/usr/bin/sudo", result(1, "", "a password is required"))];
    let status = mac.users().status(true).await;
    let expected = [
        "/private/var/kinhin-sandbox/bin/kinhin is missing or not root's",
        "/private/etc/passwd does not list _kinhinsb1",
        "/private/etc/passwd does not list _kinhinsb2",
        "the sudoers rule /private/etc/sudoers.d/kinhin-sandbox is missing",
        "the user _kinhinsb1 is missing or changed",
        "/private/var/kinhin-sandbox/_kinhinsb1 is missing or not private to _kinhinsb1",
        "/private/var/kinhin-sandbox/locks/_kinhinsb1.lock is missing or not yours",
        "users for single runs cannot be made: a password is required",
    ];
    assert_eq!(status.problems, expected);
    assert_eq!((status.makes_users, status.fix), (Some(false), Some(INSTALL_USERS)));
    assert_eq!(mac.users().status(false).await.makes_users, None);
    write(&mac.at(LIST), "{}");
    let status = mac.users().status(true).await;
    assert!(!status.is_installed && status.problems[0].contains("holds values that kinhin does not write"));
}

#[tokio::test]
async fn a_status_that_cannot_be_found_out_is_no_good_one() {
    for of_tree in [true, false] {
        for broken in 0.. {
            let mac = FakeMac::installed().await;
            if of_tree {
                mac.tree.fail_after(broken);
            } else {
                mac.state().failure = Some(broken);
            }
            let status = mac.users().status(true).await;
            if mac.tree.take_failure() || mac.state().failure.take().is_some() {
                assert!(status.is_ok());
                break;
            }
            assert!(!status.is_ok(), "{of_tree} {broken}");
        }
    }
}

async fn tool_problems(mac: &Arc<FakeMac>) -> String {
    mac.users().status(false).await.tool_problems.join("; ")
}

#[tokio::test]
async fn a_program_that_another_run_can_change_is_not_used() {
    let mac = FakeMac::installed().await;
    let mode = |path: &str, mode: u32| fs::set_permissions(mac.at(path), Permissions::from_mode(mode)).unwrap();
    assert_eq!(tool_problems(&mac).await, "");
    for (path, broken, expected) in [
        (
            "opt/homebrew/bin/node",
            0o757,
            "node: /opt/homebrew/bin/node can be written by the sandbox users",
        ),
        (
            "opt/homebrew/bin/rg",
            0o750,
            "rg: /opt/homebrew/bin/rg is not open to other users",
        ),
        (
            "opt/homebrew/lib",
            0o777,
            "srt: /opt/homebrew/lib can be written by the sandbox users",
        ),
        (
            "opt/homebrew/lib/srt/package.json",
            0o666,
            "srt: /opt/homebrew/lib/srt/package.json can be written by the \
          sandbox users",
        ),
        ("opt/homebrew/lib/srt/dist", 0o1777, ""),
    ] {
        mode(path, broken);
        assert_eq!(tool_problems(&mac).await, expected);
        mode(path, 0o755);
    }
    // Links in the package: to itself, to nothing, and to elsewhere.
    let package = mac.at("opt/homebrew/lib/srt");
    symlink("package.json", package.join("same")).unwrap();
    symlink("nothing", package.join("broken")).unwrap();
    symlink("../../bin/rg", package.join("fine")).unwrap();
    assert_eq!(tool_problems(&mac).await, "");
    fs::create_dir_all(mac.at("Users/ann")).unwrap();
    fs::write(mac.at("Users/ann/code.js"), "").unwrap();
    symlink("../../../../Users/ann/code.js", package.join("bad")).unwrap();
    assert_eq!(
        tool_problems(&mac).await,
        "srt: /Users/ann/code.js is in a folder the sandbox users cannot read"
    );
    fs::remove_file(package.join("bad")).unwrap();
    for name in ["srt", "node"] {
        fs::remove_file(mac.at("opt/homebrew/bin").join(name)).unwrap();
    }
    let missing = tool_problems(&mac).await;
    assert!(
        missing.starts_with("node is not installed where the sandbox users can reach it"),
        "{missing}"
    );
    // A program without a package.
    fs::write(mac.at("opt/homebrew/bin/srt"), "").unwrap();
    mode("opt/homebrew/bin/srt", 0o755);
    assert!(!tool_problems(&mac).await.contains("srt"));
}
