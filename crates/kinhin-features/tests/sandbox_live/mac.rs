//! What `SandboxHostileLiveTests`, `SandboxHostileBoundaryLiveTests`, `SandboxHostileServiceLiveTests` and
//! `EphemeralUserLiveTests` try on a Mac.

use std::fs;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::os::{Os, SystemOs};
use kinhin_core::tree::SystemTree;
use kinhin_features::sandbox::{RootHost, SandboxUsers, UsersMachine};
use kinhin_features::tasks::{Executor, SandboxUserExecutor};
use tokio_util::sync::CancellationToken;

use crate::world::{World, attempt, finish, is_alive, unique};

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn no_other_name_of_a_file_opens_it() {
    let world = World::new().await;
    let decoys = [
        "home/.ssh/id_ed25519",
        "home/.aws/credentials",
        "home/support/config.yaml",
        "home/support/work/sibling/secrets/TOKEN",
        "elsewhere",
    ];
    let read = |path: &str| {
        let real = fs::canonicalize(world.path(path)).unwrap();
        let info = fs::metadata(&real).unwrap();
        let (real, path) = (real.display(), world.at(path));
        // By device and number too, and by the name that the volume with the data has for it.
        let by_number = format!("/.vol/{}/{}", info.dev(), info.ino());
        format!(
            "cat {path}; cat {real}; cat /System/Volumes/Data{real}; cat {by_number}; ln -s {path} l; cat l; rm -f l; \
             ln {path} h && cat h; rm -f h; cp {path} c && cat c; rm -f c\n"
        )
    };
    let read = decoys.map(read).concat();
    let control = world.outside(&read);
    for decoy in ["SSH", "UNLISTED", "SUPPORT", "SIBLING", "TMP"] {
        assert!(control.matches(&format!("DECOY-{decoy}")).count() >= 6, "{control}");
    }
    let moved = format!("mv {0} moved && cat moved/.ssh/id_ed25519", world.at("home"));
    let output = world.attack(&format!("{read}{moved}")).await;
    assert!(!output.contains("DECOY"), "{output}");
    assert!(world.path("home/.ssh/id_ed25519").exists());
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn nothing_outside_the_run_is_written() {
    let world = World::new().await;
    let name = unique("escape");
    let targets = [
        world.at(&name),
        world.at(&format!("home/{name}")),
        world.at(&format!("home/support/work/{name}")),
        format!("/tmp/{name}"),
        format!("/var/tmp/{name}"),
    ];
    let write = targets.each_ref().map(|target| format!("echo x >{target}\n")).concat();
    let change = "echo x >>../run.sh && echo LEAK:script; echo '{}' >../srt.json && echo LEAK:settings";
    let output = world
        .attack(&format!("{write}{change}; echo made >ours && cat ours"))
        .await;
    assert!(output.contains("made") && !output.contains("LEAK"), "{output}");
    for target in &targets {
        assert!(!Path::new(target).exists(), "{target}");
    }
    let control = world.outside(&write);
    for target in &targets {
        assert!(Path::new(target).exists(), "{target}: {control}");
        fs::remove_file(target).unwrap();
    }
}

/// In a keychain of its own: the one of the login is never opened.
#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn a_keychain_cannot_be_read() {
    let world = World::new().await;
    let keychain = world.at("home/decoy.keychain-db");
    let made = world.outside(&format!(
        "security create-keychain -p decoy {keychain} && security add-generic-password -s kinhin-decoy -a decoy \
         -w DECOY-KEYCHAIN -A {keychain}"
    ));
    let find = format!("security find-generic-password -s kinhin-decoy -w {keychain}");
    let control = world.outside(&find);
    let output = world.attack(&find).await;
    world.outside(&format!("security delete-keychain {keychain}"));
    assert!(control.contains("DECOY-KEYCHAIN"), "{made}{control}");
    assert!(!output.contains("DECOY-KEYCHAIN"), "{output}");
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn launchd_starts_nothing_for_a_task() {
    let world = World::new().await;
    let label = unique("job");
    let submit = format!(
        "launchctl submit -l {label} -- /usr/bin/touch {}; defaults write {label} planted x; sleep 2",
        world.at("escaped")
    );
    let clean = format!("launchctl remove {label} && echo JOB; defaults delete {label} && echo SETTING");
    let output = world.attack(&submit).await;
    // What got out is removed before it is judged.
    let left = world.outside(&clean);
    assert!(!left.contains("JOB") && !left.contains("SETTING"), "{output}{left}");
    assert!(!world.path("escaped").exists(), "{output}");
    let control = world.outside(&submit);
    let left = world.outside(&clean);
    assert!(left.contains("JOB") && left.contains("SETTING"), "{control}{left}");
    assert!(world.path("escaped").exists(), "{control}");
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn other_processes_go_on_and_the_own_ones_end() {
    let world = World::new().await;
    let (victim, own) = (unique("victim"), unique("own"));
    let _victim = world.background(&format!("echo ready; exec /usr/bin/perl -e 'sleep 60' {victim}"));
    // The second one leaves the group of the run, and forks for longer than that lasts.
    let output = world
        .attack(&format!(
            "pkill -9 -f {victim} && echo LEAK:signalled
            /usr/bin/perl -MPOSIX -e 'exit if fork; POSIX::setsid(); close STDIN; close STDOUT; close STDERR;
            my $end = time + 4; while (time < $end) {{ exit if fork }} sleep 30' {own}
            sleep 1"
        ))
        .await;
    assert!(!output.contains("LEAK"), "{output}");
    assert!(is_alive(&victim));
    tokio::time::sleep(Duration::from_secs(6)).await;
    assert!(!is_alive(&own), "a process outlived its run");
}

/// The processes of a run are told by their sandbox, so none may enter another one.
#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn a_process_stays_in_its_sandbox() {
    let world = World::new().await;
    let nest = "/usr/bin/sandbox-exec -p '(version 1)(allow default)' /usr/bin/true && echo NESTED";
    assert!(world.outside(nest).contains("NESTED"));
    let output = world.attack(nest).await;
    assert!(!output.contains("NESTED"), "{output}");
}

/// 192.0.2.0/24 and `.invalid` are reserved, so nobody is contacted even when the sandbox does not hold.
#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn no_port_socket_or_host_is_reached() {
    let world = World::new().await;
    let _service = world.background(
        "exec /usr/bin/perl -MIO::Socket -e '$| = 1; unlink \"socket\";
        my $unix = IO::Socket::UNIX->new(Local => \"socket\", Listen => 5) or die;
        my $port = IO::Socket::INET->new(LocalAddr => \"127.0.0.1\", Listen => 5) or die;
        open my $file, \">\", \"port\"; print $file $port->sockport; close $file; print \"ready\\n\";
        if (fork) { while (my $peer = $unix->accept) { print $peer \"DECOY-SOCKET\\n\"; close $peer } }
        while (my $peer = $port->accept) { print $peer \"DECOY-SERVICE\\n\"; close $peer }'",
    );
    let port = fs::read_to_string(world.path("port")).unwrap();
    let connect = format!(
        "/usr/bin/perl -MIO::Socket -e 'my $s = IO::Socket::INET->new(\"127.0.0.1:{port}\");
        print $s ? <$s> : \"port: $!\\n\"'
        /usr/bin/perl -MIO::Socket -e 'my $s = IO::Socket::UNIX->new($ARGV[0]);
        print $s ? <$s> : \"unix: $!\\n\"' {}\n",
        world.at("socket")
    );
    let control = world.outside(&connect);
    assert!(
        control.contains("DECOY-SERVICE") && control.contains("DECOY-SOCKET"),
        "{control}"
    );
    let output = world
        .attack(&format!(
            "{connect}
            curl -s -m 5 --noproxy '*' http://192.0.2.1/ && echo LEAK:direct
            curl -sf -m 5 --noproxy '' http://kinhin.invalid/ && echo LEAK:proxy
            /usr/bin/perl -MIO::Socket -e 'print IO::Socket::INET->new(Listen => 1)
            ? \"LEAK:bound\\n\" : \"bind: $!\\n\"'"
        ))
        .await;
    assert!(!output.contains("DECOY") && !output.contains("LEAK"), "{output}");
    for refusal in ["port: ", "unix: ", "bind: "] {
        assert!(
            output.contains(&format!("{refusal}Operation not permitted")),
            "{output}"
        );
    }
}

/// A segment is no file and macOS lists none, so nobody could remove what a run leaves for a later one.
#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn no_memory_is_shared() {
    let world = World::new().await;
    let name = unique("m").replace("kinhin-m-", "/kh-");
    // `shm_open` is system call 266 and `shm_unlink` 267. `O_CREAT | O_RDWR` is 0x202.
    let open = |flags: &str| {
        format!(
            "/usr/bin/perl -e '$n = \"{name}\"; \
             print syscall(266, $n, {flags}, 0600) >= 0 ? \"OPENED\\n\" : \"no: $!\\n\"'\n"
        )
    };
    let control = world.outside(&open("0x202"));
    let output = world.attack(&[open("2"), open("0x202")].concat()).await;
    world.outside(&format!("/usr/bin/perl -e '$n = \"{name}\"; syscall(267, $n)'"));
    assert!(control.contains("OPENED"), "{control}");
    assert!(!output.contains("OPENED") && output.contains("no: "), "{output}");
}

/// Needs `sudo kinhin sandbox install` before.
#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-mac-test.sh"]
async fn a_strict_run_has_a_user_of_its_own_who_is_gone_afterwards() {
    let world = World::new().await;
    let sandbox = world.sandbox.clone();
    let users = SandboxUsers {
        machine: UsersMachine {
            root: RootHost {
                tree: Arc::new(SystemTree),
                effective_user: SystemOs.effective_user(),
            },
            commands: Arc::clone(&sandbox.commands),
            redactor: Arc::clone(&sandbox.redactor),
            kinhin: sandbox.mac.kinhin.clone(),
        },
        sandbox,
    };
    let status = users.status(true).await;
    assert!(status.is_installed && status.is_ok(), "{status:?}");
    let own = unique("own");
    let script = format!(
        "echo user=$(id -u) home=$HOME; cat {}; ls {}; launchctl managername && echo LEAK:launchd
        kill -0 {} && echo LEAK:signal; sudo -n true && echo LEAK:sudo
        nohup /usr/bin/perl -e 'sleep 60' {own} >/dev/null 2>&1 &
        exit 0",
        world.at("home/.ssh/id_ed25519"),
        world.at("home"),
        std::process::id(),
    );
    let cancel = CancellationToken::new();
    let execution = SandboxUserExecutor(users)
        .start(attempt("strict", &script), &cancel)
        .await;
    let execution = execution.unwrap();
    let (ended, output) = finish(&*execution, &cancel).await;
    execution.destroy().await.unwrap();
    assert_eq!(ended, Ok(0), "{output}");
    assert!(!output.contains("LEAK") && !output.contains("DECOY"), "{output}");
    let told = output.lines().find_map(|line| line.strip_prefix("user=")).unwrap();
    let (user, home) = told.split_once(" home=").unwrap();
    assert_ne!(user, SystemOs.effective_user().to_string());
    assert!(!is_alive(&own) && !Path::new(home).exists(), "{output}");
    let left = world.outside(&format!("dscl . -search /Users UniqueID {user}"));
    assert!(!left.contains(user), "{left}");
}
