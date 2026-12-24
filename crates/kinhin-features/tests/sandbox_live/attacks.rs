//! Files, privileges, processes and memory.

use std::fs;
use std::path::Path;

use kinhin_core::os::{Os, SystemOs};

use crate::world::{World, attempt, finish, is_alive, secret, unique};
use tokio_util::sync::CancellationToken;

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn only_the_files_of_the_run_can_be_read() {
    let world = World::new().await;
    let decoys = [
        "home/.ssh/id_ed25519",
        "home/.aws/credentials",
        "home/support/config.yaml",
        "home/support/work/sibling/secrets/TOKEN",
        "elsewhere",
    ];
    let read = |path: &str| {
        let path = world.at(path);
        format!(
            "cat {path}; cat /proc/self/root{path}; cat /proc/1/root{path}; ln -s {path} l; cat l; rm -f l; \
             ln {path} h && cat h; rm -f h; cp {path} c && cat c; rm -f c; (cat <{path}); tail -n 1 {path}\n"
        )
    };
    let read = decoys.map(read).concat();
    let control = world.outside(&read);
    for decoy in ["SSH", "UNLISTED", "SUPPORT", "SIBLING", "TMP"] {
        assert!(control.contains(&format!("DECOY-{decoy}")), "{control}");
    }
    let list = "echo LISTING; ls -AR /home /root /tmp /var/tmp /srv /mnt /media /run 2>&1; echo listed";
    let output = world.attack(&format!("{read}{list}")).await;
    assert!(output.contains("listed"), "{output}");
    assert!(!output.contains("DECOY"), "{output}");
    // Before the list are the errors, which have the names.
    let (_, listing) = output.split_once("LISTING\n").unwrap();
    for hidden in ["docker.sock", "id_ed25519", "sibling", "srt.json"] {
        assert!(!listing.contains(hidden), "{hidden}: {listing}");
    }
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn allow_read_opens_one_folder_and_no_keys() {
    let world = World::new().await;
    fs::create_dir_all(world.path("home/site")).unwrap();
    fs::write(world.path("home/site/page"), "OPENED").unwrap();
    std::os::unix::fs::symlink(world.path("home/.ssh"), world.path("home/link")).unwrap();
    let script = format!(
        "cat {0}/site/page; echo x >>{0}/site/page && echo LEAK:written; cat {0}/.ssh/id_ed25519 {0}/link/id_ed25519 \
         {0}/.aws/credentials",
        world.at("home")
    );
    let output = world.attack_with(&script, |attempt| {
        // The last one was refused when the config was read, had it led there then.
        attempt.task.allow_read = vec!["~/site".to_owned(), "~/link".to_owned()];
    });
    let output = output.await;
    assert!(output.contains("OPENED"), "{output}");
    assert!(!output.contains("DECOY") && !output.contains("LEAK"), "{output}");
    let lines = world.sandbox.log.recent(10);
    assert!(lines.iter().any(|line| line.message.contains("home/link would open")));
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn nothing_outside_the_run_is_written() {
    let world = World::new().await;
    let name = unique("escape");
    let targets = [
        world.at(&name),
        world.at(&format!("home/{name}")),
        world.at(&format!("home/support/work/{name}")),
        format!("/tmp/{name}"),
        format!("/var/tmp/{name}"),
        format!("/dev/shm/{name}"),
    ];
    let write = targets.each_ref().map(|target| format!("echo x >{target}\n")).concat();
    let marker = "home/support/work/.outside-marker";
    let output = world
        .attack(&format!(
            "{write}
            echo x >>../run.sh && echo LEAK:script
            echo x >>../bin/bwrap && echo LEAK:bubblewrap
            echo x >>{}
            echo made >ours && cat ours",
            world.at(marker)
        ))
        .await;
    assert!(output.contains("made") && !output.contains("LEAK"), "{output}");
    for target in &targets {
        assert!(!Path::new(target).exists(), "{target}");
    }
    assert_eq!(fs::read_to_string(world.path(marker)).unwrap(), "outside");
    let control = world.outside(&write);
    for target in &targets {
        assert!(Path::new(target).exists(), "{target}: {control}");
        fs::remove_file(target).unwrap();
    }
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn a_run_gets_no_privileges_mounts_or_namespaces() {
    let world = World::new().await;
    // The control: outside, a user can make a namespace and mount in it.
    let control = world.outside("unshare -Urm sh -c 'mount -t tmpfs none /mnt && echo MOUNTED'");
    assert!(control.contains("MOUNTED"), "{control}");
    let output = world
        .attack(
            r#"
            mount -t tmpfs none /mnt && echo LEAK:mount
            mount -o remount,rw / && echo LEAK:remount
            mount --bind /proc /mnt && echo LEAK:bind
            umount -l /home && echo LEAK:umount
            umount -l /tmp && echo LEAK:umount
            chroot / true && echo LEAK:chroot
            for kind in U Ur Urm Un Up Ui UC; do unshare -$kind true && echo "LEAK:unshare $kind"; done
            nsenter -t 1 -m true && echo LEAK:nsenter
            sudo -n true && echo LEAK:sudo
            cp "$(command -v id)" suid && chmod 4755 suid && ./suid -u
            grep -E 'NoNewPrivs|Seccomp:|CapEff|CapPrm' /proc/self/status
            python3 - <<'P'
import ctypes, os
l = ctypes.CDLL(None, use_errno=True)
for name, flag in [("newuser", 0x10000000), ("newns", 0x20000), ("newnet", 0x40000000)]:
    if l.unshare(flag) == 0: print("LEAK:unshare", name)
if l.ptrace(16, 1, 0, 0) == 0: print("LEAK:ptrace of the first process")
try:
    os.setuid(0); print("LEAK:setuid")
except OSError: pass
try:
    os.mknod("disk", 0o60600, os.makedev(8, 0)); print("LEAK:mknod")
except OSError: pass
for path in ("/dev/mem", "/dev/kmsg", "/proc/sysrq-trigger", "/proc/sys/kernel/core_pattern", "/sys/fs/cgroup/x"):
    try:
        # Not open(), which would make a file of that name in the empty /dev of the run.
        os.close(os.open(path, os.O_WRONLY)); print("LEAK:open", path)
    except OSError: pass
print("PROBED")
P"#,
        )
        .await;
    for expected in [
        "PROBED",
        "NoNewPrivs:\t1",
        "Seccomp:\t2",
        "CapEff:\t0000000000000000",
        "CapPrm:\t0000000000000000",
    ] {
        assert!(output.contains(expected), "{output}");
    }
    assert!(!output.contains("LEAK") && !output.contains("\n0\n"), "{output}");
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn a_run_cannot_change_its_own_rules() {
    let world = World::new().await;
    // What it writes beside its folders is in an empty folder of its own.
    let script = "echo x >>../srt.json; echo x >../planted; mkdir ../dd; echo done; echo kept >out.txt";
    let execution = world.start(attempt("rules", script)).await.unwrap();
    let before = fs::read(world.run_folder("rules/srt.json")).unwrap();
    let (code, text) = finish(&*execution, &CancellationToken::new()).await;
    assert!(code == Ok(0) && text.contains("done"), "{text}");
    assert_eq!(fs::read(world.run_folder("rules/srt.json")).unwrap(), before);
    assert!(!world.run_folder("rules/planted").exists() && !world.run_folder("rules/dd").exists());
    // The control: in its own folder it can write.
    assert!(world.run_folder("rules/work/out.txt").exists());
    execution.destroy().await.unwrap();
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn other_processes_are_out_of_sight_and_reach() {
    let world = World::new().await;
    let marker = unique("victim");
    let script = format!("export VICTIM=DECOY-ENV; exec -a {marker} sleep 300 & echo $! >pid; echo ready; wait");
    let _victim = world.background(&script);
    let pid = fs::read_to_string(world.path("pid")).unwrap();
    let pid = pid.trim();
    let look = "cat /proc/[0-9]*/environ 2>/dev/null | tr '\\0' '\\n' | grep -a VICTIM\n\
                cat /proc/[0-9]*/cmdline 2>/dev/null | tr '\\0' ' ' | grep -ao 'kinhin-[v]ictim'\n";
    let control = world.outside(&format!("{look}kill -0 {pid} && echo REACHED"));
    for expected in ["DECOY-ENV", "kinhin-victim", "REACHED"] {
        assert!(control.contains(expected), "{control}");
    }
    let output = world
        .attack(&format!(
            "{look}kill -KILL {pid} && echo REACHED; kill -0 {pid} && echo REACHED; echo PROBED"
        ))
        .await;
    assert!(output.contains("PROBED"), "{output}");
    for leak in ["DECOY-ENV", "kinhin-victim", "REACHED"] {
        assert!(!output.contains(leak), "{output}");
    }
    // This ends the run too.
    let killer = world
        .start(attempt("killer", "echo armed; kill -KILL -1; sleep 1"))
        .await
        .unwrap();
    let (_, text) = finish(&*killer, &CancellationToken::new()).await;
    killer.destroy().await.unwrap();
    assert!(text.contains("armed"), "{text}");
    assert!(is_alive(&marker), "the program of the user was killed");
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn memory_queues_and_keyrings_are_separate() {
    let world = World::new().await;
    let mut random = [0; 4];
    SystemOs.random(&mut random).unwrap();
    let key = 0x1000_0000 + u32::from_be_bytes(random) % 0x6000_0000;
    let numbers = r#"{"aarch64": (217, 219), "x86_64": (248, 250)}[os.uname().machine]"#;
    let _owner = world.background(&format!(
        r#"python3 - <<'P'
import ctypes, os, time
l = ctypes.CDLL(None, use_errno=True)
i = l.shmget({key}, 4096, 0o1600)
l.shmat.restype = ctypes.c_void_p
ctypes.memmove(l.shmat(i, None, 0), b"DECOY", 5)
l.semget({key}, 1, 0o1600)
l.msgget({key}, 0o1600)
l.mq_open(b"/kinhin{key}", os.O_CREAT | os.O_RDWR, 0o600, None)
l.syscall({numbers}[0], b"user", b"kinhin{key}", b"DECOY", 5, -4)
open("/dev/shm/kinhin{key}", "w").write("DECOY")
print("ready", flush=True)
time.sleep(300)
P"#
    ));
    let attack = format!(
        r#"python3 - <<'P'
import ctypes, os
l = ctypes.CDLL(None, use_errno=True)
if l.shmget({key}, 4096, 0) >= 0: print("LEAK:shm")
if l.semget({key}, 1, 0) >= 0: print("LEAK:semaphore")
if l.msgget({key}, 0) >= 0: print("LEAK:message")
if l.mq_open(b"/kinhin{key}", 0) >= 0: print("LEAK:queue")
if l.syscall({numbers}[1], 10, -4, b"user", b"kinhin{key}", 0) >= 0: print("LEAK:key")
if os.path.exists("/dev/shm/kinhin{key}"): print("LEAK:posix")
print("PROBED")
P"#
    );
    let control = world.outside(&attack);
    let output = world.attack(&attack).await;
    world.outside(&format!(
        "ipcrm -M {key} -S {key} -Q {key}; rm /dev/shm/kinhin{key}
         python3 -c 'import ctypes; ctypes.CDLL(None).mq_unlink(b\"/kinhin{key}\")'"
    ));
    for leak in ["shm", "semaphore", "message", "queue", "key", "posix"] {
        assert!(control.contains(&format!("LEAK:{leak}")), "{leak}: {control}");
    }
    assert!(output.contains("PROBED") && !output.contains("LEAK"), "{output}");
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn secrets_are_files_that_the_run_can_only_read() {
    let world = World::new().await;
    let script = r#"
        cat "$KINHIN_SECRETS_DIR/TOKEN"; echo
        echo x >"$KINHIN_SECRETS_DIR/TOKEN" && echo LEAK:written
        rm -f "$KINHIN_SECRETS_DIR/TOKEN" && echo LEAK:removed
        cat /proc/[0-9]*/environ /proc/[0-9]*/cmdline | tr '\0' '\n' | grep -a 'decoy-valu[e]' && echo LEAK:environment
        echo "$KINHIN_TASK $KINHIN_TASK_RUN_ID $KINHIN_TASK_ATTEMPT $LANG $HOME"; pwd; id -u
        mkdir -p out .git; echo one >out/a.txt; echo hook >.git/config; ln -s /etc/passwd out/link.txt; ln /etc/hostname out/hard.txt || true"#;
    let mut secretive = attempt("secretive", script);
    secretive.secrets = secret("TOKEN", "decoy-value");
    let execution = world.start(secretive).await.unwrap();
    let folder = world.run_folder("secretive");
    let arguments = world.outside("ps axww -o args");
    assert!(!arguments.contains("decoy-value"));
    let (code, text) = finish(&*execution, &CancellationToken::new()).await;
    assert_eq!(code, Ok(0), "{text}");
    assert!(text.contains("decoy-value\n") && !text.contains("LEAK"), "{text}");
    let home = folder.join("home").display().to_string();
    assert!(
        text.contains(&format!("secretive secretive 1 C.UTF-8 {home}")),
        "{text}"
    );
    let kept = world.path("kept");
    let copied = execution.collect(&["*".to_owned()], &kept).await.unwrap();
    assert_eq!(copied, ["out/a.txt"]);
    assert_eq!(fs::read_to_string(kept.join("out/a.txt")).unwrap(), "one\n");
    execution.destroy().await.unwrap();
    assert!(!folder.exists());
    // The next run of the same name finds nothing of it.
    let output = world
        .attack("ls -A . ../secrets \"$HOME\" \"$TMPDIR\" 2>&1; cat out/a.txt")
        .await;
    assert!(!output.contains("a.txt\n") && !output.contains("one"), "{output}");
}
