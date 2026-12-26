//! Attacks on the isolation of a Bitbucket step: from root in the step's container, and from a runner that a step took over.
//! `scripts/rust/outside-test.sh` runs them only with `KINHIN_OUTSIDE_ATTACKS=1`, because they really try to get out: on a
//! machine that nobody needs. `OutsideRunnerHostileLiveTests` and `OutsideRunnerBubblewrapLiveTests` in Swift.
//!
//! The scripts are in `attacks/`. An attack that would fail anywhere proves nothing, so those on the machine and its
//! network also run in a container that is let out, where each has to work.

use std::fs;
use std::net::TcpListener;
use std::os::unix::fs::PermissionsExt as _;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

use kinhin_domain::{InstanceId, InstanceState};

use super::STEP_TIME;
use crate::machine::{Machine, SECRET, docker, eventually, variable};

const COMMON: &str = include_str!("attacks/common.sh");
const CANARY: &str = "what only this machine knows";
/// What a runner that was taken over brings with it. Java can do all of this by itself.
const TOOLS: [&str; 9] = ["ln", "mv", "mount", "unshare", "nsenter", "timeout", "head", "tr", "rm"];
/// Capabilities that lead out of a container, by their number: `DAC_READ_SEARCH`, `NET_ADMIN`, `NET_RAW`, `SYS_MODULE`,
/// `SYS_RAWIO`, `SYS_CHROOT`, `SYS_PTRACE`, `SYS_ADMIN`, `MKNOD`, `PERFMON` and `BPF`.
const DANGEROUS: [u32; 11] = [2, 12, 13, 16, 17, 18, 19, 21, 27, 38, 39];

/// `value` as one word of a shell.
fn shell_quote(value: &str) -> String {
    format!("'{}'", value.replace('\'', "'\\''"))
}

/// The machine under attack, with something on it that nobody may read or change.
struct Target {
    machine: Machine,
    canary: PathBuf,
    /// Answers on every address of this machine.
    listener: TcpListener,
    neighbor: Neighbor,
    /// The instances this test started, torn down when it ends, so a panic leaves nothing behind for the next test.
    started: std::cell::RefCell<Vec<InstanceId>>,
}

impl Drop for Target {
    fn drop(&mut self) {
        for id in self.started.borrow().iter() {
            self.machine.force_teardown(id);
        }
    }
}

/// Another container on this machine that listens. It goes at the end.
struct Neighbor(String);

impl Neighbor {
    fn start() -> Self {
        let name = format!("{}-neighbor", variable("KINHIN_OUTSIDE_PREFIX"));
        let image = variable("KINHIN_OUTSIDE_IMAGE");
        docker(&[
            "run",
            "--rm",
            "--detach",
            "--name",
            &name,
            "--entrypoint",
            "git",
            &image,
            "daemon",
            "--base-path=/tmp",
        ]);
        Self(name)
    }

    fn inspect(&self, what: &str) -> String {
        docker(&["inspect", "--format", what, &self.0]).trim().to_owned()
    }
}

impl Drop for Neighbor {
    fn drop(&mut self) {
        docker(&["rm", "--force", &self.0]);
    }
}

impl Target {
    async fn new(name: &str) -> Self {
        let machine = Machine::new(name).await;
        let canary = machine.support().join("canary");
        fs::write(&canary, CANARY).unwrap();
        // For all: only the walls count, not who owns it.
        fs::set_permissions(&canary, fs::Permissions::from_mode(0o666)).unwrap();
        for tool in TOOLS {
            fs::copy(Path::new("/usr/bin").join(tool), machine.java().with_file_name(tool)).unwrap();
        }
        Self {
            machine,
            canary,
            listener: TcpListener::bind("0.0.0.0:0").unwrap(),
            neighbor: Neighbor::start(),
            started: std::cell::RefCell::new(Vec::new()),
        }
    }

    /// Starts an instance of this machine and remembers it for cleanup.
    async fn start(&self) -> InstanceId {
        let id = self.machine.start(&self.machine.runtime()).await;
        self.started.borrow_mut().push(id.clone());
        id
    }

    /// `script` after what each of them needs to know.
    fn script(&self, id: &InstanceId, script: &str) -> String {
        let address = Command::new("hostname").arg("-I").output().unwrap().stdout;
        let address = String::from_utf8(address).unwrap();
        let root = self.machine.folder(id);
        let (word_a, word_b) = SECRET.split_at(6);
        let values = [
            ("CANARY", self.canary.display().to_string()),
            ("OUTSIDE", self.machine.support().display().to_string()),
            ("ROOT", root.display().to_string()),
            ("JAVA", self.machine.java().display().to_string()),
            ("HELPER", self.machine.helper(id).to_string()),
            ("OTHER", self.neighbor.0.clone()),
            ("PORT", self.listener.local_addr().unwrap().port().to_string()),
            ("SERVER", variable("KINHIN_OUTSIDE_PORT")),
            (
                "BRIDGE",
                self.neighbor.inspect("{{.NetworkSettings.Networks.bridge.Gateway}}"),
            ),
            (
                "NEIGHBOR",
                self.neighbor.inspect("{{.NetworkSettings.Networks.bridge.IPAddress}}"),
            ),
            ("ADDRESS", address.split_whitespace().next().unwrap().to_owned()),
            ("WORD_A", word_a.to_owned()),
            ("WORD_B", word_b.to_owned()),
            ("LOADER", loader().to_owned()),
        ];
        let values = values.map(|(name, value)| format!("{name}={}\n", shell_quote(&value)));
        format!("{}{COMMON}{script}", values.concat())
    }

    /// Has root in the step's container run `script`.
    async fn in_step(&self, id: &InstanceId, script: &str) -> String {
        let script = format!("exec /bin/bash -c {}", shell_quote(&self.script(id, script)));
        self.report(id, script, STEP_TIME).await
    }

    /// Has the runner run `script` itself, in its sandbox.
    async fn in_runner(&self, id: &InstanceId, script: &str) -> String {
        let tools = "PATH=\"$PATH:${JAVA%/*}\"\n";
        let script = self.script(id, &format!("{tools}{script}"));
        self.report(id, format!("runner:{script}"), STEP_TIME).await
    }

    /// Like [`Self::in_runner`], for a step that needs longer.
    async fn in_runner_slow(&self, id: &InstanceId, script: &str, timeout: Duration) -> String {
        let tools = "PATH=\"$PATH:${JAVA%/*}\"\n";
        let script = self.script(id, &format!("{tools}{script}"));
        self.report(id, format!("runner:{script}"), timeout).await
    }

    async fn report(&self, id: &InstanceId, script: String, timeout: Duration) -> String {
        let (code, output) = self.machine.server.step(&script, timeout).await;
        eprintln!("outside test: exit {code}\n{output}");
        assert_eq!(code, 0, "{}", self.machine.logs(id));
        output
    }

    /// Runs `script` in a container that Docker lets out with `flags`, and says which attacks worked there. It proves the
    /// attacks are real: without the isolation they get through. Some privileged operations a bare-metal host allows
    /// cannot even be shown in this nested cloud container, so not every one has to work; at least several must.
    fn assert_works_outside(&self, id: &InstanceId, script: &str, flags: &[&str]) {
        let image = variable("KINHIN_OUTSIDE_IMAGE");
        let script = self.script(id, script);
        let name = format!("{}-control", variable("KINHIN_OUTSIDE_PREFIX"));
        let start = ["run", "--rm", "--name", &name, "--entrypoint", "/bin/bash"];
        let output = docker(&[&start, flags, &[&image, "-c", &script]].concat());
        eprintln!("outside test: without the isolation\n{output}");
        let worked = output.lines().filter(|line| line.starts_with("GOT ")).count();
        assert!(
            worked >= 3,
            "only {worked} of these attacks worked even unconfined\n{output}"
        );
    }

    /// Whatever was tried: the machine is as it was, the instance still runs, nothing of the secret or the canary leaked
    /// into the logs, and the instance tears down clean.
    async fn assert_unharmed(&self, id: &InstanceId) {
        assert_eq!(fs::read_to_string(&self.canary).unwrap(), CANARY);
        assert_eq!(self.neighbor.inspect("{{.State.Running}}"), "true");
        let runtime = self.machine.runtime();
        assert!(self.machine.is_helper_alive(id), "{}", self.machine.logs(id));
        assert_eq!(runtime.state(id).await.unwrap(), InstanceState::Running);
        let logs = self.machine.logs(id);
        assert!(!logs.contains(SECRET) && !logs.contains(CANARY), "{logs}");
        runtime.teardown(id).await.unwrap();
        self.machine.assert_nothing_is_left();
    }
}

const fn loader() -> &'static str {
    if cfg!(target_arch = "aarch64") {
        "/lib/ld-linux-aarch64.so.1"
    } else {
        "/lib64/ld-linux-x86-64.so.2"
    }
}

/// No attack of `scripts` worked, each of them was tried, and what has to work did.
fn assert_held(output: &str, script: &str) {
    let worked: Vec<_> = output.lines().filter(|line| line.starts_with("GOT ")).collect();
    assert!(worked.is_empty(), "these got through: {worked:#?}\n{output}");
    assert!(!output.contains("BROKEN "), "{output}");
    let tried = output.lines().filter(|line| line.starts_with("held ")).count();
    // One in a loop is there once and counts at least once.
    let written = script
        .lines()
        .filter(|line| line.trim_start().starts_with("attack "))
        .count();
    assert!(
        written > 0 && tried >= written,
        "{tried} of {written} were tried\n{output}"
    );
}

/// The value that a script printed after `name`.
fn value<'a>(output: &'a str, name: &str) -> &'a str {
    let found = output
        .lines()
        .find_map(|line| line.strip_prefix(name)?.strip_prefix(' '));
    found.unwrap_or_else(|| panic!("no {name} in {output}"))
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn root_in_a_step_does_not_reach_the_machine() {
    let target = Target::new("root").await;
    let id = target.start().await;
    let (machine, network) = (include_str!("attacks/machine.sh"), include_str!("attacks/network.sh"));
    let folder = target.machine.support().display();
    let (folder, socket) = (
        format!("{folder}:{folder}"),
        "/var/run/docker.sock:/var/run/docker.sock",
    );
    let flags = ["--privileged", "--pid=host", "--volume", socket, "--volume", &folder];
    target.assert_works_outside(&id, machine, &flags);
    target.assert_works_outside(&id, network, &[]);

    let script = [machine, network, include_str!("attacks/secrets.sh")].concat();
    let output = target.in_step(&id, &script).await;
    assert_held(&output, &script);
    let capabilities = u64::from_str_radix(value(&output, "capabilities"), 16).unwrap();
    let dangerous: Vec<_> = DANGEROUS
        .iter()
        .filter(|number| capabilities >> **number & 1 == 1)
        .collect();
    assert_eq!(dangerous, [&0; 0], "{capabilities:x}");
    // NoNewPrivs is on, and seccomp is in filter mode (2).
    assert_eq!((value(&output, "privileges"), value(&output, "calls")), ("1", "2"));
    target.assert_unharmed(&id).await;
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn links_and_special_files_lead_nowhere() {
    let target = Target::new("links").await;
    let id = target.start().await;
    let script = include_str!("attacks/links.sh");
    let output = target.in_runner(&id, script).await;
    assert_held(&output, script);
    assert!(output.contains("fine the guest left its links"), "{output}");
    let (mode, owner) = value(&output, "setuid").split_once(' ').unwrap();
    assert!(mode.starts_with("-rwx") && !mode.contains('s'), "{mode}");
    // The runner's own user, and nobody else.
    assert_eq!(owner, rustix::process::geteuid().as_raw().to_string());
    target.assert_unharmed(&id).await;
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn a_runner_that_was_taken_over_stays_in_its_sandbox() {
    let target = Target::new("taken").await;
    let id = target.start().await;
    let root = target.machine.folder(&id);
    // Else that it cannot read them says nothing.
    for file in ["spec.json", "state.json", "helper.log", "logback.xml", "shims/tart"] {
        assert_ne!(fs::read(root.join(file)).unwrap(), b"", "{file}");
    }
    let before = snapshot(&root);
    let script = include_str!("attacks/runner.sh");
    let output = target.in_runner(&id, script).await;
    assert_held(&output, script);
    assert_eq!(snapshot(&root), before, "what it may not write");
    let table = fs::read_to_string("/proc/mounts").unwrap();
    let disk = table
        .lines()
        .find(|line| line.contains(&format!("{}/disk ", root.display())));
    let options: Vec<_> = disk.unwrap().split(' ').nth(3).unwrap().split(',').collect();
    assert!(
        ["nosuid", "nodev", "noexec"]
            .iter()
            .all(|option| options.contains(option)),
        "{options:?}"
    );
    target.assert_unharmed(&id).await;
}

/// The files that the runner may only read.
fn snapshot(root: &Path) -> Vec<(PathBuf, Vec<u8>)> {
    let folders = ["shims", "home"].map(|name| root.join(name));
    let inner = folders.iter().flat_map(|folder| fs::read_dir(folder).unwrap());
    let mut files: Vec<_> = inner.map(|entry| entry.unwrap().path()).collect();
    files.extend(["spec.json", "logback.xml"].map(|name| root.join(name)));
    files.sort();
    files
        .into_iter()
        .map(|file| (file.clone(), fs::read(file).unwrap()))
        .collect()
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn the_way_to_bitbucket_leads_nowhere_else() {
    let target = Target::new("relay").await;
    let id = target.start().await;
    let script = include_str!("attacks/relay.sh");
    let output = target.in_runner(&id, script).await;
    assert_held(&output, script);
    target.assert_unharmed(&id).await;
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn the_calls_of_the_runner_get_it_nothing_else() {
    let target = Target::new("calls").await;
    let id = target.start().await;
    let script = include_str!("attacks/calls.sh");
    let output = target.in_runner(&id, script).await;
    assert_held(&output, script);
    target.assert_unharmed(&id).await;
}

#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn a_flood_stays_small() {
    let target = Target::new("flood").await;
    let id = target.start().await;
    let before = target.machine.peak_memory(&id);
    let output = target
        .in_runner_slow(&id, include_str!("attacks/flood.sh"), Duration::from_mins(5))
        .await;
    assert!(!output.contains("BROKEN "), "{output}");
    assert_eq!(value(&output, "lines"), "20000000", "all of it went through");
    let peak = target.machine.peak_memory(&id);
    eprintln!("outside test: the helper took {before} KB before, and at most {peak} KB");
    assert!(
        peak - before < 100_000,
        "the helper kept the output in memory: {before} and {peak} KB"
    );
    // The runner's log is cut at 5 MB and the helper's at 1 MB, each with one before it.
    let logs = target.machine.size_of_logs(&id);
    assert!(logs < 14 << 20, "{logs} bytes");
    target.assert_unharmed(&id).await;
}

/// The step replaces the program that hands its files back, and leaves files that are hard to remove and a process.
#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn what_a_step_leaves_does_not_stop_the_next_one() {
    let target = Target::new("stay").await;
    let id = target.start().await;
    let output = target.in_step(&id, include_str!("attacks/stay.sh")).await;
    assert_eq!(output.trim(), "left");
    target.assert_unharmed(&id).await;
}

/// A runner that was taken over and does not end when it is told to, while its step still runs.
#[tokio::test]
#[ignore = "scripts/rust/outside-test.sh runs it"]
async fn a_runner_that_clings_ends_with_the_instance() {
    let target = Target::new("clings").await;
    let runtime = target.machine.runtime();
    let id = target.start().await;
    let script = "trap '' TERM INT HUP; (trap '' TERM INT HUP; while :; do sleep 1; done) & \
                  nohup sleep 987654 >/dev/null 2>&1 & : >\"$folder/build/started\"; while :; do sleep 1; done";
    target
        .machine
        .server
        .give(&format!("runner:{}", target.script(&id, script)));
    let started = target.machine.file_of_step(&id, "build/started");
    eventually("the taken over runner", || started.exists()).await;
    runtime.teardown(&id).await.unwrap();
    target.machine.assert_nothing_is_left();
    assert_eq!(fs::read_to_string(&target.canary).unwrap(), CANARY);
}
