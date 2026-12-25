//! Jobs in VMs with the real runtime of Tart, over programs that stand in for `tart` and `ssh`. What a command would do to
//! a Mac, they do to a folder. The other scenarios have a runtime of their own.

use std::env;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText, Reach, SystemRunner};
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostOs, InstanceNaming, ShellResult, VmPhase};
use kinhin_fleet::FleetStatus;
use kinhin_runtimes::{Host, Services, SystemLauncher, TartRuntime, TartServices, TartSettings};
use tokio_util::sync::CancellationToken;

use crate::world::{Mode, Setup, World};

/// A VM is a folder, and it runs while there is `running` in it. `ssh` leaves the script it got in the folder of the VM
/// whose address it was given, and ends once the runner is `online` there, like the script of a real one.
const TART: &str = r#"#!/bin/sh
set -eu
vms="$(dirname "$0")/vms"
echo "$1" >>"$vms/../verbs"
for name; do :; done
case "$1 ${2:-}" in
    "--version "*) echo 2.40.0 ;;
    "run --help") echo "  --no-audio  --no-clipboard" ;;
    "run "*)
        echo "$*" >"$vms/$name/arguments"
        : >"$vms/$name/running"
        while [ -e "$vms/$name/running" ]; do sleep 0.05; done
        ;;
    "list "*)
        found=
        for vm in "$vms"/*/; do
            state=stopped
            [ ! -e "$vm/running" ] || state=running
            found="$found${found:+,}{\"Name\": \"$(basename "$vm")\", \"Source\": \"local\", \"State\": \"$state\"}"
        done
        echo "[$found]"
        ;;
    "clone "*)
        [ -d "$vms/$2" ]
        mkdir "$vms/$3"
        ;;
    "ip "*)
        [ -e "$vms/$name/running" ]
        echo "$name" >"$vms/../192.168.64.3"
        echo 192.168.64.3
        ;;
    "exec "*) echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeGuestHostKey" ;;
    "stop "*)
        [ -e "$vms/$name/running" ] || { echo "VM \"$name\" is not running" >&2; exit 2; }
        rm "$vms/$name/running"
        ;;
    "delete "*) rm -r "${vms:?}/${name:?}" ;;
    "set "*) echo "$*" >"$vms/$2/size" ;;
    *) ;;
esac
"#;
const SSH: &str = r#"#!/bin/sh
set -eu
here="$(dirname "$0")"
for word; do
    case "$word" in admin@*) name="$(cat "$here/${word#admin@}")" ;; esac
done
cd "$here/vms/$name"
echo "$*" >ssh
cat >script.new
mv script.new script
while [ -e running ] && [ ! -e online ]; do sleep 0.01; done
"#;

/// Runs the commands of this machine, but the `ssh` of `folder`: the runtime takes that of the system only.
struct Programs {
    folder: PathBuf,
    system: SystemRunner,
}

#[async_trait]
impl CommandRunner for Programs {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let mut command = command.clone();
        if command.program.ends_with("ssh") {
            command.program = self.folder.join("ssh");
        }
        self.system.stream(&command, cancel, on_stdout).await
    }
}

/// A Mac with these programs, and with the image `base`.
struct Mac {
    world: World,
    folder: PathBuf,
}

impl Mac {
    fn new(isolation: &'static str) -> Self {
        let setup = Setup::new(Mode::Threads).tart("runtimes: {default: tart}\nimage: base");
        let world = setup.config(isolation).build();
        let folder = world.folder.path().join("mac");
        fs::create_dir_all(folder.join("vms/base")).unwrap();
        for (name, text) in [("tart", TART), ("ssh", SSH), ("softnet", "#!/bin/sh\n")] {
            let program = folder.join(name);
            fs::write(&program, text).unwrap();
            fs::set_permissions(&program, fs::Permissions::from_mode(0o755)).unwrap();
        }
        let host = Host {
            os: HostOs::MacOs,
            home: folder.join("home"),
            path: Some(env::join_paths([&folder, Path::new("/usr/bin"), Path::new("/bin")]).unwrap()),
            temporary_directory: folder.clone(),
            files: Arc::new(SystemOs),
            interfaces: || Ok(Vec::new()),
        };
        let runner = Programs {
            folder: folder.clone(),
            system: SystemRunner::new(Reach::Group),
        };
        let services = TartServices {
            common: Services {
                runner: Arc::new(runner),
                redactor: world.shared_redactor(),
                log: world.log.clone(),
            },
            launcher: Arc::new(SystemLauncher),
        };
        let settings = TartSettings {
            image: Some("base".to_owned()),
            boot_timeout: Duration::from_mins(1),
            ..TartSettings::new(folder.join("state"))
        };
        let runtime = TartRuntime::new(settings, InstanceNaming::default(), host, services);
        Self {
            world: world.with_tart(Arc::new(runtime)),
            folder,
        }
    }

    fn vms(&self) -> Vec<String> {
        let vms = fs::read_dir(self.folder.join("vms")).unwrap();
        let names = vms.map(|vm| vm.unwrap().file_name().into_string().unwrap());
        names.filter(|name| name != "base").collect()
    }

    fn of(&self, vm: &str, file: &str) -> Option<String> {
        fs::read_to_string(self.folder.join("vms").join(vm).join(file)).ok()
    }

    /// What the only VM was told to run, once it was. Its runner is online from then on.
    async fn registered(&self) -> (String, String) {
        self.world.forge().queue(1);
        let name = self.world.until_one(VmPhase::Registering).await;
        let script = async {
            loop {
                if let Some(script) = self.of(&name, "script") {
                    break script;
                }
                tokio::time::sleep(Duration::from_millis(5)).await;
            }
        };
        let script = tokio::time::timeout(Duration::from_mins(1), script).await.unwrap();
        self.world.forge().set_runner(&name, true, false);
        fs::write(self.folder.join("vms").join(&name).join("online"), "").unwrap();
        (name, script)
    }
}

fn is_there(path: &Path) -> bool {
    path.try_exists().unwrap()
}

#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn a_job_runs_in_a_strict_vm() {
    let mac = Mac::new("isolation: strict");
    mac.world.forge().fake().set_limited_to_one_job(Some(true));
    mac.world.engine.start().await.unwrap();
    let (name, script) = mac.registered().await;
    assert!(
        script.contains("https://main.example.com") && script.contains(&name),
        "{script}"
    );
    let arguments = mac.of(&name, "arguments").unwrap();
    assert!(arguments.contains("--net-softnet --net-softnet-block="), "{arguments}");
    assert!(arguments.contains("--no-clipboard --no-audio"), "{arguments}");
    assert_eq!(
        mac.of(&name, "size").unwrap(),
        format!("set {name} --cpu 4 --memory 8192\n")
    );
    // Only to the VM that was started, and nothing secret where every user of the Mac sees it.
    let ssh = mac.of(&name, "ssh").unwrap();
    assert!(
        ssh.contains("StrictHostKeyChecking=yes") && ssh.contains("admin@192.168.64.3 bash -s"),
        "{ssh}"
    );
    let pin = mac.folder.join("state/known-hosts").join(format!("{name}.known_hosts"));
    assert!(is_there(&pin));

    mac.world.until_phase(VmPhase::Ready, 1).await;
    mac.world.forge().take_job(&name);
    let is_busy = |status: &FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Busy);
    mac.world.until_so("a busy VM", is_busy).await;
    mac.world.forge().finish_job(&name, true);
    mac.world.forge().queue(0);
    // It served one job, so it is gone with it. A look at the queue from before the job was taken may have made another.
    let is_gone = |status: &FleetStatus| status.records.iter().all(|record| record.id != name);
    mac.world.until_so("the end of the VM", is_gone).await;
    assert!(!mac.vms().contains(&name) && !is_there(&pin));
    mac.world.stop_clean().await;
    assert_eq!(mac.vms(), [""; 0]);
}

#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn a_vm_is_removed_when_the_engine_stops() {
    let mac = Mac::new("isolation: shared");
    mac.world.engine.start().await.unwrap();
    let (name, _) = mac.registered().await;
    mac.world.until_phase(VmPhase::Ready, 1).await;
    assert_eq!(mac.vms(), std::slice::from_ref(&name));
    assert!(!mac.of(&name, "arguments").unwrap().contains("softnet"));
    mac.world.forge().queue(0);
    mac.world.stop_clean().await;
    assert_eq!(mac.vms(), [""; 0]);
}

#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn without_its_image_nothing_is_cloned() {
    let mac = Mac::new("isolation: shared");
    fs::remove_dir(mac.folder.join("vms/base")).unwrap();
    mac.world.engine.start().await.unwrap();
    mac.world.forge().queue(1);
    let alert = mac.world.until_alert("tart-image").await;
    assert!(alert.contains("the image base is not on this Mac"), "{alert}");
    mac.world.passes(3).await;
    let verbs = fs::read_to_string(mac.folder.join("verbs")).unwrap();
    assert!(
        verbs.lines().all(|verb| ["--version", "list"].contains(&verb)),
        "{verbs}"
    );
    mac.world.forge().queue(0);
    mac.world.stop_clean().await;
}
