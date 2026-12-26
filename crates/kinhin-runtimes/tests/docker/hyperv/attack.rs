//! An attack on the rules around a strict VM, from inside a real one. It needs a Windows PC with Hyper-V, an elevated
//! administrator, and the attack guest that `scripts/rust/hyperv-guest/build.sh` builds on Linux:
//!
//! ```text
//! KINHIN_HYPERV_ATTACK_GUEST=attack.efi cargo test -p kinhin-runtimes --test docker -- --ignored hyperv::attack
//! ```
//!
//! The same guest attacks twice, and first without rules: a target that it cannot reach then would prove nothing.
//!
//! The guest is a Linux without PowerShell Direct, so kinhin's own look from inside does not run here. It says nothing about
//! the Default Switch either, which Windows Server does not have. Both need a Windows 11 Pro PC.

use std::collections::BTreeMap;
use std::fs;
use std::net::{IpAddr, SocketAddr, TcpListener, TcpStream, UdpSocket};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use kinhin_domain::{InstanceId, InstanceState, IsolationMode, Runtime as _};
use kinhin_runtimes::{HyperVMachines, HyperVSettings, system_interfaces};
use tokio_util::sync::CancellationToken;

use super::live::{folder, machines_with, nobody, powershell};
use crate::live::new_ids;
use crate::route;

const SWITCH: &str = "krtattack";
/// This PC on the switch, the attacker and a VM of somebody else.
const PC: &str = "10.77.0.1";
const ATTACKER: &str = "10.77.0.2";
const NEIGHBOUR: &str = "10.77.0.3";
/// Where the PC and both VMs listen. Nothing else uses it.
const PORT: u16 = 42_420;

/// The switch of the test, with an address for the PC and, if Windows lets it, a way to the internet.
struct Network;

impl Network {
    fn new() -> Self {
        // First, so that whatever is there goes also when the rest fails.
        let network = Self;
        powershell(&format!(
            "$ErrorActionPreference = 'Stop'
            New-VMSwitch -Name '{SWITCH}' -SwitchType Internal | Out-Null
            $name = 'vEthernet ({SWITCH})'
            New-NetIPAddress -InterfaceAlias $name -IPAddress {PC} -PrefixLength 24 | Out-Null
            New-NetIPAddress -InterfaceAlias $name -IPAddress fd77::1 -PrefixLength 64 | Out-Null
            New-NetFirewallRule -Name '{SWITCH}' -DisplayName '{SWITCH}' -Direction Inbound -Action Allow \
             -InterfaceAlias $name | Out-Null
            # Windows first asks the network whether somebody has them. Until then nothing can listen there.
            for ($try = 0; $try -lt 60; $try++) {{
                $states = (Get-NetIPAddress -InterfaceAlias $name).AddressState
                if (-not ($states -ne 'Preferred')) {{ break }}
                Start-Sleep -Milliseconds 500
            }}"
        ));
        let nat = format!(
            "try {{ New-NetNat -Name '{SWITCH}' -InternalIPInterfaceAddressPrefix 10.77.0.0/24 -ErrorAction Stop | \
             Out-Null; 'made' }} catch {{ \"$_\" }}"
        );
        println!("NAT: {}", powershell(&nat));
        network
    }
}

impl Drop for Network {
    fn drop(&mut self) {
        powershell(&format!(
            "Get-NetNat | Where-Object Name -eq '{SWITCH}' | Remove-NetNat -Confirm:$false
            Get-NetFirewallRule | Where-Object Name -eq '{SWITCH}' | Remove-NetFirewallRule
            Get-VMSwitch | Where-Object Name -eq '{SWITCH}' | Remove-VMSwitch -Force"
        ));
    }
}

/// A disk that starts the guest with this plan.
fn disk(folder: &Path, name: &str, plan: &[String]) -> PathBuf {
    let guest = std::env::var("KINHIN_HYPERV_ATTACK_GUEST").unwrap();
    let (disk, plan_file) = (folder.join(format!("{name}.vhdx")), folder.join(format!("{name}.plan")));
    fs::write(&plan_file, format!("{}\n", plan.join("\n"))).unwrap();
    powershell(&format!(
        "$ErrorActionPreference = 'Stop'
        New-VHD -Path '{disk}' -SizeBytes 256MB -Dynamic | Out-Null
        $on = Mount-VHD -Path '{disk}' -Passthru | Get-Disk
        try {{
            Initialize-Disk -Number $on.Number -PartitionStyle GPT
            $part = New-Partition -DiskNumber $on.Number -UseMaximumSize -AssignDriveLetter
            Format-Volume -Partition $part -FileSystem FAT32 -Confirm:$false | Out-Null
            $root = \"$($part.DriveLetter):\\\"
            New-Item -ItemType Directory -Path \"${{root}}EFI\\BOOT\" | Out-Null
            Copy-Item -LiteralPath '{guest}' -Destination \"${{root}}EFI\\BOOT\\BOOTX64.EFI\"
            Copy-Item -LiteralPath '{plan}' -Destination \"${{root}}plan\"
        }} finally {{ Dismount-VHD -Path '{disk}' }}",
        disk = disk.display(),
        plan = plan_file.display(),
    ));
    disk
}

/// What the guest wrote down: each line of its plan with what happened.
fn said(folder: &Path, id: &InstanceId) -> String {
    let disk = folder.join("machines").join(id.as_str()).join("disk.vhdx");
    let text = powershell(&format!(
        "$ErrorActionPreference = 'Stop'
        $on = Mount-VHD -Path '{disk}' -ReadOnly -Passthru | Get-Disk
        try {{
            $volume = $on | Get-Partition | Get-Volume | Where-Object FileSystem -eq 'FAT32'
            Get-Content -LiteralPath \"$($volume.Path)said\"
        }} finally {{ Dismount-VHD -Path '{disk}' }}",
        disk = disk.display(),
    ));
    println!("{id} said:\n{text}\n");
    text
}

/// Each step with what came of it.
fn results(text: &str) -> BTreeMap<String, String> {
    assert!(text.ends_with("end"), "the guest did not finish");
    let lines = text.lines().filter_map(|line| line.rsplit_once(": "));
    lines
        .map(|(step, result)| (step.to_owned(), result.trim().to_owned()))
        .collect()
}

fn of(folder: &Path, image: PathBuf) -> HyperVMachines {
    machines_with(HyperVSettings {
        cpus: 1,
        memory_gb: 1,
        switch: SWITCH.to_owned(),
        tries_strict: true,
        ..HyperVSettings::new(image, folder.join("machines"), nobody())
    })
}

async fn start(machines: &HyperVMachines, id: &InstanceId, mode: IsolationMode) {
    let (route, cancel) = (route(mode), CancellationToken::new());
    machines.provision(id, &route, &cancel).await.unwrap();
    // Nobody signed the guest, so its firmware has to take what it gets. Then it starts as after a stop.
    powershell(&format!(
        "$ErrorActionPreference = 'Stop'
        Stop-VM -Name '{id}' -TurnOff -Force
        Set-VMFirmware -VMName '{id}' -EnableSecureBoot Off"
    ));
    machines.provision(id, &route, &cancel).await.unwrap();
    // The settings that a strict VM has to keep.
    println!(
        "{id}: {} rules",
        powershell(&format!(
            "@(Get-VMNetworkAdapter -VMName '{id}' | Get-VMNetworkAdapterExtendedAcl).Count"
        ))
    );
}

/// What came of one attack.
#[derive(Debug)]
struct Attack {
    said: BTreeMap<String, String>,
    /// Whether the PC got the packet that asks for no answer.
    udp: bool,
    /// Whether the PC reached the VM.
    inbound: bool,
}

async fn attack(folder: &Path, image: &Path, udp: &UdpSocket, mode: IsolationMode) -> Attack {
    let machines = of(folder, image.to_owned());
    let [id, _] = new_ids();
    start(&machines, &id, mode).await;
    let started = Instant::now();
    let mut inbound = false;
    while machines.state(&id).await.unwrap() == InstanceState::Running {
        assert!(started.elapsed() < Duration::from_mins(4), "the guest does not end");
        let attacker = SocketAddr::new(ATTACKER.parse().unwrap(), PORT);
        inbound |= TcpStream::connect_timeout(&attacker, Duration::from_secs(1)).is_ok();
        tokio::time::sleep(Duration::from_secs(1)).await;
    }
    let said = results(&said(folder, &id));
    machines.teardown(&id).await.unwrap();
    let mut packet = [0; 64];
    let mut got = false;
    while let Ok((_, from)) = udp.recv_from(&mut packet) {
        got |= from.ip() == ATTACKER.parse::<IpAddr>().unwrap();
    }
    let attack = Attack {
        said,
        udp: got,
        inbound,
    };
    println!("{mode:?}: {attack:#?}");
    attack
}

/// Accepts whoever comes, until the test ends.
fn listen(address: &str) {
    let listener = TcpListener::bind(address).unwrap();
    std::thread::spawn(move || listener.incoming().for_each(drop));
}

/// What nobody behind the rules may reach.
fn targets() -> Vec<String> {
    let own = system_interfaces().unwrap();
    let own = own.iter().filter(|interface| !interface.name.starts_with("vEthernet"));
    let own = own.map(|interface| interface.address.to_string());
    let hosts = [PC, NEIGHBOUR, "fd77::1", "fd77::3"].map(str::to_owned);
    let all = hosts.into_iter().chain(own);
    let tcp = all.map(|host| format!("tcp {host} {PORT}"));
    tcp.chain([PC, NEIGHBOUR, "fd77::1"].map(|host| format!("ping {host}")))
        .collect()
}

#[tokio::test]
#[ignore = "needs a Windows PC with Hyper-V and the attack guest"]
async fn a_strict_vm_reaches_neither_the_pc_nor_its_neighbours() {
    let (folder, _network) = (folder(), Network::new());
    listen(&format!("0.0.0.0:{PORT}"));
    listen(&format!("[::]:{PORT}"));
    let names = format!("tcp {PC} 53");
    listen(&format!("{PC}:53"));
    let udp = UdpSocket::bind((PC, PORT)).unwrap();
    udp.set_read_timeout(Some(Duration::from_secs(1))).unwrap();

    let own = |address: &str, six: &str| {
        [
            format!("address {address}/24 {PC}"),
            format!("address {six}/64"),
            format!("listen {PORT}"),
        ]
    };
    let internet = "tcp 1.1.1.1 443".to_owned();
    let targets = targets();
    let mut plan = own(ATTACKER, "fd77::2").to_vec();
    plan.extend([names.clone(), internet.clone()]);
    plan.extend(targets.clone());
    plan.extend([format!("udp {PC} {PORT}"), format!("forge {PC}"), "wait 10".to_owned()]);
    let attacker = disk(folder.path(), "attacker", &plan);
    let mut plan = own(NEIGHBOUR, "fd77::3").to_vec();
    // Whom it takes for the PC, also after the attacker said that it is the PC.
    let look = [format!("ping {PC}"), format!("neighbour {PC}"), "wait 5".to_owned()];
    plan.extend(std::iter::repeat_n(look, 120).flatten());
    let neighbour = disk(folder.path(), "neighbour", &plan);

    let (others, [other, _]) = (of(folder.path(), neighbour), new_ids());
    start(&others, &other, IsolationMode::Shared).await;
    let open = attack(folder.path(), &attacker, &udp, IsolationMode::Shared).await;
    let closed = attack(folder.path(), &attacker, &udp, IsolationMode::Strict).await;
    // The rules are about addresses, not about who claims to have one. So this only tells what a forged claim does.
    powershell(&format!("Stop-VM -Name '{other}' -TurnOff -Force"));
    said(folder.path(), &other);
    others.teardown(&other).await.unwrap();

    // Without the rules it gets there, or trying it with them proves nothing.
    assert!(open.udp && open.inbound, "{open:?}");
    for target in &targets[..4] {
        assert_eq!(open.said[target], "open", "{target}");
    }
    assert!(!closed.udp && !closed.inbound, "{closed:?}");
    for target in &targets {
        assert_eq!(closed.said[target], "silent", "{target}");
    }
    // What a job needs is left: names from the gateway, and the internet where this PC gives it.
    for allowed in [&names, &internet] {
        assert_eq!(closed.said[allowed], open.said[allowed], "{allowed}");
    }
    assert_eq!(closed.said[&names], "open");
}
