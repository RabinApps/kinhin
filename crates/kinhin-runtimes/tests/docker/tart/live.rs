//! The Tart runtime over the real `tart` of a Mac. `scripts/rust/tart-test.sh` runs it.

use std::env;
use std::net::{Ipv4Addr, TcpListener};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_bootstrap::vm::{shared_guest_script, strict_guest_script};
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostOs, InstanceState, IsolationMode, RepoRoute, Runtime, RuntimeError, Secret};
use kinhin_runtimes::{Host, SystemLauncher, TartRuntime, TartServices, TartSettings, system_interfaces};
use kinhin_testkit::runtime::conformance::{Subject, check_lifecycle};
use tokio_util::sync::CancellationToken;

use crate::live::{naming, new_ids};
use crate::{route, services};

const BOOT: Duration = Duration::from_mins(5);

/// Everything the script gives comes from its variables.
fn variable(name: &str) -> String {
    env::var(name).unwrap()
}

fn runtime() -> TartRuntime {
    let host = Host {
        os: HostOs::MacOs,
        home: env::home_dir().unwrap(),
        path: env::var_os("PATH"),
        temporary_directory: env::temp_dir(),
        files: Arc::new(SystemOs),
        interfaces: system_interfaces,
    };
    let settings = TartSettings {
        cpus: 2,
        memory_gb: 4,
        tart_home: env::var_os("TART_HOME").map(PathBuf::from),
        ..TartSettings::new(variable("KINHIN_TART_STATE").into())
    };
    let services = TartServices {
        common: services(Arc::new(SystemRunner::new(Reach::Process))),
        launcher: Arc::new(SystemLauncher),
    };
    TartRuntime::new(settings, naming(), host, services)
}

fn image(mode: IsolationMode) -> RepoRoute {
    RepoRoute {
        image: variable("KINHIN_TART_IMAGE"),
        boot_timeout: BOOT,
        ..route(mode)
    }
}

#[tokio::test]
#[ignore = "needs Tart and an image"]
async fn the_real_tart_passes_the_conformance_suite() {
    let runtime = runtime();
    let health = runtime.health().await;
    assert!(health.is_ready(), "{health:?}");
    let ids = new_ids();
    let subject = Subject {
        runtime: &runtime,
        route: &image(IsolationMode::Shared),
        ids: [&ids[0], &ids[1]],
    };
    check_lifecycle(&subject).await.unwrap();
}

/// Asks the Mac for something at `port`, through the gateway of the VM.
fn knock(port: u16) -> Secret<String> {
    Secret::new(format!(
        "gateway=$(route -n get default 2>/dev/null | awk '/gateway/ {{print $2}}')\n\
         gateway=${{gateway:-$(ip route 2>/dev/null | awk '/default/ {{print $3; exit}}')}}\n\
         test -n \"$gateway\" || exit 1\n\
         curl -s -m 5 -o /dev/null \"http://$gateway:{port}/\"\n\
         echo knocked\n"
    ))
}

/// Whether a VM on the network of `mode` reaches a port of the Mac. Another runtime asks, as after a restart, and still
/// knows the VM and its key.
async fn reaches_the_mac(mode: IsolationMode) -> bool {
    let (first, next, cancel) = (runtime(), runtime(), CancellationToken::new());
    let [id, _] = new_ids();
    let door = TcpListener::bind((Ipv4Addr::UNSPECIFIED, 0)).unwrap();
    door.set_nonblocking(true).unwrap();
    let port = door.local_addr().unwrap().port();
    let used = async {
        first.provision(&id, &image(mode), &cancel).await?;
        let ip = first.await_ready(&id, BOOT, &cancel).await?;
        next.require_verified_connections(&id);
        let state = next.state(&id).await?;
        let minute = Duration::from_mins(1);
        let said = next.exec_registration(&id, ip.as_deref(), knock(port), minute, &cancel);
        Ok::<_, RuntimeError>((state, said.await?, next.usage(&cancel).await?))
    };
    let used = used.await;
    first.teardown(&id).await.unwrap();
    assert_eq!(first.state(&id).await.unwrap(), InstanceState::Gone);
    let (state, said, usage) = used.unwrap();
    assert_eq!(state, InstanceState::Running);
    assert_eq!(said.stdout, "knocked\n", "{said:?}");
    assert!(usage[&id].memory_used_mb.is_some(), "{usage:?}");
    door.accept().is_ok()
}

/// The second VM shows that the port can be reached at all: a firewall of the Mac would also keep the first one out.
#[tokio::test]
#[ignore = "needs Tart, Softnet and an image"]
async fn a_strict_vm_cannot_reach_the_mac_and_a_shared_one_can() {
    assert!(!reaches_the_mac(IsolationMode::Strict).await);
    assert!(reaches_the_mac(IsolationMode::Shared).await, "is a firewall on?");
}

/// The scripts try by themselves whether the runners are apart. Then one goes, and what parts the others stays.
#[tokio::test]
#[ignore = "needs Tart, Softnet and an image of macOS"]
async fn runners_that_share_a_strict_vm_are_parted_and_one_can_go() {
    let (runtime, cancel, minutes) = (runtime(), CancellationToken::new(), Duration::from_mins(5));
    let [id, _] = new_ids();
    let route = image(IsolationMode::Strict);
    assert_eq!(runtime.guest_os(&route.image).await, Some(HostOs::MacOs));
    let used = async {
        runtime.provision(&id, &route, &cancel).await?;
        let ip = runtime.await_ready(&id, BOOT, &cancel).await?;
        let run = |script: String| runtime.exec_registration(&id, ip.as_deref(), Secret::new(script), minutes, &cancel);
        let parted = run(shared_guest_script() + &strict_guest_script(3) + "echo parted\n").await?;
        let removed = runtime.remove_runner(&id, ip.as_deref(), 2, minutes, &cancel).await?;
        let left = "for n in 1 2 3; do id kinhin-r$n >/dev/null 2>&1 && echo $n; done\n\
                    sudo -n pfctl -a com.apple/kinhin-runners -sr 2>/dev/null | grep -c 'pass quick on lo0'\n\
                    test -f /var/run/kinhin-netgate.ready && echo guarded\n";
        Ok::<_, RuntimeError>((parted, removed, run(left.to_owned()).await?))
    };
    let used = used.await;
    runtime.teardown(&id).await.unwrap();
    let (parted, removed, left) = used.unwrap();
    assert!(parted.stdout.ends_with("parted\n"), "{parted:?}");
    assert!(removed.succeeded(), "{removed:?}");
    let words: Vec<_> = left.stdout.split_whitespace().collect();
    assert!(
        words.starts_with(&["1", "3"]) && words.ends_with(&["guarded"]) && words[2] != "0",
        "{left:?}"
    );
}
