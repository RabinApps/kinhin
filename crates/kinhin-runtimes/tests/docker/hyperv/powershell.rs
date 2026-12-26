//! The scripts in the PowerShell of this machine, with stand-ins for the commands of Hyper-V: no VM is made.

mod disks;

use std::fmt::Write as _;
use std::fs;
use std::io::Write as _;
use std::path::PathBuf;
use std::process::{Command, Output, Stdio};
use std::time::Duration;

use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use kinhin_domain::{IsolationMode, Runtime as _, Secret};
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use super::walls::trying;
use super::{Pc, id, read, script_of};
use crate::fake::Call;
use crate::route;

/// They write down what they were told. `$vms` are the VMs, and `$allowed` whether the user may manage them.
const STAND_INS: &str = r"
function Write-Log($text) { Add-Content -LiteralPath $log -Value $text }
function Test-Rights { $allowed }
function Get-Service { @{ Status = $service } }
function Get-VMSwitch { @{ Name = 'Other' }; @{ Name = 'Default Switch' } }
function Get-VM { $vms }
function New-VHD($Path, $ParentPath, [switch]$Differencing) {
    Write-Log ('disk {0} {1}' -f (Split-Path -Leaf $ParentPath), $Differencing)
    Set-Content -LiteralPath $Path -Value 'changes'
}
function New-VM($Name, $Generation, $MemoryStartupBytes, $VHDPath, $Path) {
    Write-Log ('new {0} {1} {2}' -f $Name, $Generation, (Test-Path -LiteralPath $VHDPath))
    @{ Name = $Name; State = 'Off' }
}
function Set-VMProcessor($VM, $Count) { Write-Log ('cpus {0} {1}' -f $VM.Name, $Count) }
function Set-VMMemory($VM, $DynamicMemoryEnabled, $StartupBytes) {
    Write-Log ('memory {0} {1} {2}' -f $VM.Name, $DynamicMemoryEnabled, $StartupBytes)
}
function Set-VM($VM, $CheckpointType, $AutomaticStartAction, $AutomaticStopAction, $Notes) {
    if ($Notes) { Write-Log ('notes {0} {1}' -f $VM.Name, $Notes); return }
    Write-Log ('set {0} {1} {2} {3}' -f $VM.Name, $CheckpointType, $AutomaticStartAction, $AutomaticStopAction)
}
function Get-VMNetworkAdapter($VM) { $VM }
function Connect-VMNetworkAdapter {
    param([Parameter(ValueFromPipeline)]$Adapter, $SwitchName)
    process { Write-Log ('switch {0} {1}' -f $Adapter.Name, $SwitchName) }
}
function Get-NetIPAddress($AddressFamily) {
    @{ InterfaceAlias = 'Ethernet'; IPAddress = '192.168.1.5' }
    @{ InterfaceAlias = 'vEthernet (Default Switch)'; IPAddress = '172.30.0.1' }
}
$acls = New-Object Collections.ArrayList
function Disconnect-VMNetworkAdapter($VMNetworkAdapter) { Write-Log ('unplug {0}' -f $VMNetworkAdapter.Name) }
function Set-VMNetworkAdapter($VMNetworkAdapter, $MacAddressSpoofing, $DhcpGuard, $RouterGuard, $AllowTeaming) {
    Write-Log ('guard {0} {1} {2} {3}' -f $MacAddressSpoofing, $DhcpGuard, $RouterGuard, $AllowTeaming)
}
function Get-VMNetworkAdapterExtendedAcl($VMNetworkAdapter) { @($acls) }
function Remove-VMNetworkAdapterExtendedAcl {
    param([Parameter(ValueFromPipeline)]$Acl)
    process { Write-Log ('forget {0}' -f $Acl); $acls.Remove($Acl) }
}
function Add-VMNetworkAdapterExtendedAcl {
    param($VMNetworkAdapter, $Weight, $Action, $Direction, $RemoteIPAddress, $Protocol, $RemotePort)
    $rule = $Weight, $Action, $Direction, $RemoteIPAddress, $Protocol, $RemotePort
    Write-Log ('rule {0} {1} {2} {3} {4} {5}' -f $rule).TrimEnd()
    [void]$acls.Add($Weight)
}
function Start-VM($VM) { Write-Log ('start {0}' -f $VM.Name) }
function Stop-VM($VM, [switch]$TurnOff, [switch]$Force) {
    Write-Log ('stop {0} {1} {2}' -f $VM.Id, $TurnOff, $Force)
}
function Remove-VM($VM, [switch]$Force) { Write-Log ('remove {0} {1}' -f $VM.Id, $Force) }
function Invoke-Command($VMId, $Credential, $ArgumentList, $ScriptBlock) {
    Write-Log ('in {0} as {1} {2}' -f $VMId, $Credential.UserName, $Credential.GetNetworkCredential().Password)
    & $ScriptBlock @ArgumentList
}
";
/// The last line of what all scripts have in common.
const END_OF_COMMON: &str = "function Find-Machines { Get-Machines | Where-Object { $_.Name -eq $request.name } }\n";

fn quote(text: &str) -> String {
    format!("'{}'", text.replace('\'', "''"))
}

/// A PC whose folders are real ones, in a place with a hostile name.
struct Desk {
    pc: Pc,
    root: PathBuf,
    /// What the scripts see besides the stand-ins.
    setting: String,
}

impl Desk {
    fn new() -> Self {
        Self::of(Pc::new())
    }

    fn of(mut pc: Pc) -> Self {
        let root = pc.bench.disk.path().join("it's [a] $folder é");
        fs::create_dir_all(root.join("machines")).unwrap();
        pc.settings.image = root.join("base disk.vhdx");
        pc.settings.machines = root.join("machines");
        fs::write(&pc.settings.image, "windows").unwrap();
        Self {
            pc,
            root,
            setting: "$allowed = $true; $service = 'Running'; $vms = @();".to_owned(),
        }
    }

    /// A VM with the number `number`, whose files are in `folder` of the machines' or in one beside it.
    fn with_vm(mut self, number: u32, name: &str, state: &str, folder: &str) -> Self {
        // Windows names the files of a VM with its own separator.
        let folder: PathBuf = folder.split('/').collect();
        let path = quote(&self.root.join(folder).join(name).display().to_string());
        let name = quote(name);
        write!(
            self.setting,
            "$vms += New-Object PSObject -Property @{{ Id = {number}; Name = {name}; State = '{state}'; Path = {path}; Notes = '' }};"
        )
        .unwrap();
        self
    }

    fn with(mut self, setting: &str) -> Self {
        self.setting.push_str(setting);
        self
    }

    fn folder(&self) -> PathBuf {
        self.root.join("machines").join("kinhin-a")
    }

    /// Runs the last command that the runtime gave, for real.
    fn run_last(&self) -> Output {
        self.run_for_real(&self.pc.bench.docker.calls().pop().unwrap())
    }

    /// Runs the first command that was this one.
    fn run_first(&self, verb: &str) -> Output {
        let calls = self.pc.bench.docker.calls();
        let call = calls.iter().find(|call| super::verb(&read(call).0) == verb);
        self.run_for_real(call.unwrap())
    }

    fn run_for_real(&self, call: &Call) -> Output {
        let (script, request) = read(call);
        let log = quote(&self.root.join("log").display().to_string());
        let with_stand_ins = format!("{END_OF_COMMON}{STAND_INS}\n$log = {log}; {}\n", self.setting);
        let changed = script.replace("\r\n", "\n").replacen(END_OF_COMMON, &with_stand_ins, 1);
        assert!(changed.contains(STAND_INS));
        let encode = |text: &str| BASE64_STANDARD.encode(text);
        let mut child = Command::new("powershell")
            .args(&call.arguments)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .unwrap();
        let input = format!("{}\n{}\n", encode(&changed), encode(&request.to_string()));
        child.stdin.take().unwrap().write_all(input.as_bytes()).unwrap();
        child.wait_with_output().unwrap()
    }

    async fn provision(&self) -> Output {
        self.provision_for(IsolationMode::Shared).await
    }

    async fn provision_for(&self, mode: IsolationMode) -> Output {
        super::provision(&self.pc, &route(mode)).await.unwrap();
        self.run_last()
    }

    async fn remove(&self) -> Output {
        self.pc.machines().teardown(&id("kinhin-a")).await.unwrap();
        self.run_last()
    }

    async fn list(&self) -> Output {
        self.pc.machines().existing_instance_ids().await.unwrap();
        self.run_last()
    }

    async fn run(&self, script: &str) -> Output {
        self.pc.bench.docker.put_container("kinhin-a", true);
        let (script, cancel) = (Secret::new(script.to_owned()), CancellationToken::new());
        let (machines, id) = (self.pc.machines(), id("kinhin-a"));
        let ran = machines.exec_registration(&id, None, script, Duration::from_mins(1), &cancel);
        ran.await.unwrap();
        self.run_last()
    }

    /// What the stand-ins wrote down.
    fn log(&self) -> Vec<String> {
        let log = fs::read_to_string(self.root.join("log")).unwrap_or_default();
        log.lines().map(str::to_owned).collect()
    }
}

fn done(output: &Output) {
    assert!(output.status.success() && output.stdout.is_empty(), "{output:?}");
}

fn answer(output: &Output) -> Value {
    assert!(output.status.success(), "{output:?}");
    let json = BASE64_STANDARD.decode(&output.stdout).unwrap();
    serde_json::from_slice(&json).unwrap()
}

/// The one line that a script which failed said.
fn why(output: &Output) -> String {
    assert_eq!(output.status.code(), Some(1), "{output:?}");
    let said = String::from_utf8_lossy(&output.stderr);
    assert_eq!(said.trim().lines().count(), 1, "{said}");
    said.trim().to_owned()
}

#[tokio::test]
async fn a_vm_is_made_with_a_disk_of_its_own_and_starts_last() {
    let desk = Desk::new();
    // What a start left that was cut off.
    fs::create_dir(desk.folder()).unwrap();
    fs::write(desk.folder().join("old"), "").unwrap();
    done(&desk.provision().await);
    assert_eq!(
        desk.log(),
        [
            "disk base disk.vhdx True",
            "new kinhin-a 2 True",
            "cpus kinhin-a 4",
            "memory kinhin-a False 8589934592",
            "set kinhin-a Disabled Nothing TurnOff",
            "switch kinhin-a Default Switch",
            "start kinhin-a",
        ]
    );
    assert!(!desk.folder().join("old").exists() && desk.folder().join("disk.vhdx").is_file());
    assert_eq!(fs::read(&desk.pc.settings.image).unwrap(), b"windows");
}

#[tokio::test]
async fn a_vm_that_exists_keeps_its_disk() {
    let settings = [
        "cpus kinhin-a 4",
        "memory kinhin-a False 8589934592",
        "set kinhin-a Disabled Nothing TurnOff",
        "switch kinhin-a Default Switch",
        "start kinhin-a",
    ];
    let after = |first: &[&'static str]| [first, &settings].concat();
    for (state, expected) in [
        ("Running", vec![]),
        ("Starting", vec![]),
        ("Off", after(&[])),
        ("Saved", after(&["stop 1 True True"])),
    ] {
        let desk = Desk::new().with_vm(1, "kinhin-a", state, "machines");
        done(&desk.provision().await);
        assert_eq!(desk.log(), expected, "{state}");
    }
}

#[tokio::test]
async fn without_its_base_disk_no_vm_is_made() {
    let desk = Desk::new();
    fs::remove_file(&desk.pc.settings.image).unwrap();
    let said = why(&desk.provision().await);
    assert!(
        said.starts_with("the base disk") && said.ends_with("is not there"),
        "{said}"
    );
    assert!(desk.log().is_empty() && !desk.folder().exists());
}

#[tokio::test]
async fn only_vms_in_the_folder_are_kinhins() {
    let desk =
        Desk::new()
            .with_vm(1, "kinhin-a", "Off", "machines")
            .with_vm(2, "kinhin-b", "Running", "machines of others");
    fs::create_dir(desk.folder()).unwrap();
    let mut listing = answer(&desk.list().await);
    let age = listing["folders"][0]["age"].take().as_i64().unwrap();
    assert!((0..600).contains(&age), "{age}");
    assert_eq!(
        listing,
        json!({
            "machines": [{ "name": "kinhin-a", "state": "Off", "strict": false }],
            "folders": [{ "name": "kinhin-a", "age": null }],
        })
    );

    let empty = Desk::new();
    fs::remove_dir(empty.root.join("machines")).unwrap();
    assert_eq!(answer(&empty.list().await), json!({ "machines": [], "folders": [] }));
}

#[tokio::test]
async fn a_vm_goes_with_its_disk_and_no_other_one_does() {
    let desk = Desk::new()
        .with_vm(1, "kinhin-a", "Running", "machines")
        .with_vm(2, "kinhin-a", "Off", "machines")
        .with_vm(3, "kinhin-a", "Running", "elsewhere")
        .with_vm(4, "kinhin-ab", "Running", "machines");
    fs::create_dir(desk.folder()).unwrap();
    fs::write(desk.folder().join("disk.vhdx"), "").unwrap();
    done(&desk.remove().await);
    assert_eq!(desk.log(), ["stop 1 True True", "remove 1 True", "remove 2 True"]);
    assert!(!desk.folder().exists() && desk.pc.settings.image.exists());
    // It is gone already.
    done(&Desk::new().remove().await);
}

#[tokio::test]
async fn a_script_in_a_vm_hands_back_how_it_ended() {
    let desk = Desk::new().with_vm(7, "kinhin-a", "Running", "machines");
    let output = desk
        .run("'one'; 'two'; [Console]::Error.WriteLine('trouble'); exit 3")
        .await;
    let ended = answer(&output);
    assert_eq!((&ended["exit_code"], &ended["stdout"]), (&json!(3), &json!("one\ntwo")));
    assert!(ended["stderr"].as_str().unwrap().contains("trouble"), "{ended}");
    assert_eq!(desk.log(), ["in 7 as kinhin it's $ecret"]);

    let quiet = answer(&desk.run("exit 0").await);
    assert_eq!(quiet, json!({ "exit_code": 0, "stdout": "", "stderr": "" }));

    let gone = Desk::new();
    assert_eq!(why(&gone.run("exit 0").await), "there is no VM kinhin-a");
    let refused = desk.with("function Invoke-Command { throw 'The credential is invalid.' };");
    assert_eq!(why(&refused.run("exit 0").await), "The credential is invalid.");
}

#[tokio::test]
async fn health_names_the_first_problem() {
    let ask = async |desk: Desk| {
        assert!(desk.pc.machines().health().await.is_ready());
        answer(&desk.run_last())
    };
    assert_eq!(ask(Desk::new()).await, "none");
    assert_eq!(ask(Desk::new().with("$service = 'Stopped';")).await, "service");
    assert_eq!(ask(Desk::new().with("$allowed = $false;")).await, "rights");
    assert_eq!(ask(Desk::new().with("function Get-VMSwitch { };")).await, "switch");
    let desk = Desk::new();
    fs::remove_file(&desk.pc.settings.image).unwrap();
    assert_eq!(ask(desk).await, "image");
}

#[tokio::test]
async fn a_user_without_rights_learns_so_from_every_script() {
    let refused = || Desk::new().with("$allowed = $false;");
    let outputs = [
        refused().provision().await,
        refused().remove().await,
        refused().list().await,
        refused().run("exit 0").await,
    ];
    for output in outputs {
        assert!(why(&output).starts_with("this user may not manage Hyper-V"));
    }
}

/// The rules of a VM on the switch at 172.30.0.1, in the words of the stand-ins.
fn expected_rules() -> Vec<String> {
    let closed = [
        "0.0.0.0/8",
        "10.0.0.0/8",
        "100.64.0.0/10",
        "127.0.0.0/8",
        "168.63.129.16/32",
        "169.254.0.0/16",
        "172.16.0.0/12",
        "172.30.0.0/20",
        "192.0.0.0/24",
        "192.0.2.0/24",
        "192.168.0.0/16",
        "192.88.99.0/24",
        "198.18.0.0/15",
        "198.51.100.0/24",
        "203.0.113.0/24",
        "224.0.0.0/4",
        "240.0.0.0/4",
        "8.8.4.0/24",
        "::/0",
    ];
    let directions = ["Outbound", "Inbound"];
    let denied = directions.map(|direction| closed.map(|range| format!("Deny {direction} {range}")));
    let allowed = directions
        .map(|direction| ["UDP 53", "TCP 53", "UDP 67"].map(|what| format!("Allow {direction} 172.30.0.1 {what}")));
    let rules = denied.into_iter().flatten().chain(allowed.into_iter().flatten());
    let rules = rules.chain(["Allow Outbound 255.255.255.255 UDP 67".to_owned()]);
    rules
        .enumerate()
        .map(|(place, rule)| format!("rule {} {rule}", place + 1))
        .collect()
}

#[tokio::test]
async fn a_strict_vm_has_all_its_rules_before_it_is_connected() {
    let desk = Desk::of(trying()).with("[void]$acls.Add('an old rule');");
    done(&desk.provision_for(IsolationMode::Strict).await);
    let log = desk.log();
    let from = log.iter().position(|line| line == "notes kinhin-a strict").unwrap();
    let mut expected: Vec<String> = [
        "notes kinhin-a strict",
        "unplug kinhin-a",
        "guard Off On On Off",
        "forget an old rule",
    ]
    .map(str::to_owned)
    .to_vec();
    expected.extend(expected_rules());
    expected.extend(["switch kinhin-a Default Switch".to_owned(), "start kinhin-a".to_owned()]);
    assert_eq!(log[from..], expected);
}

#[tokio::test]
async fn a_strict_vm_without_all_its_rules_does_not_run() {
    let strict = async |desk: Desk| {
        let said = why(&desk.provision_for(IsolationMode::Strict).await);
        let log = desk.log();
        let is_connected = log
            .iter()
            .any(|line| line.starts_with("switch") || line.starts_with("start"));
        assert!(!is_connected, "{log:?}");
        said
    };
    let ignored = "function Add-VMNetworkAdapterExtendedAcl { };";
    assert_eq!(
        strict(Desk::of(trying()).with(ignored)).await,
        "the network adapter of kinhin-a has 0 of 45 rules"
    );
    let refused = "function Add-VMNetworkAdapterExtendedAcl { throw 'Access is denied.' };";
    assert_eq!(strict(Desk::of(trying()).with(refused)).await, "Access is denied.");
    let elsewhere = "function Get-NetIPAddress { };";
    let said = strict(Desk::of(trying()).with(elsewhere)).await;
    assert!(
        said.starts_with("this PC has no address on the switch 'Default Switch'"),
        "{said}"
    );
    // One that runs already, whose rules somebody took away.
    let running = Desk::of(trying()).with_vm(1, "kinhin-a", "Running", "machines");
    assert_eq!(
        strict(running).await,
        "the network adapter of kinhin-a has 0 of 45 rules"
    );
}

#[tokio::test]
async fn a_later_kinhin_knows_which_vms_are_strict() {
    let desk = Desk::new()
        .with_vm(1, "kinhin-a", "Off", "machines")
        .with("$vms[0].Notes = 'strict';");
    assert_eq!(answer(&desk.list().await)["machines"][0]["strict"], true);
}

/// The probe in the PowerShell of this machine, whose gateway is said to be this address.
async fn probe(gateway: &str) -> Output {
    let mut pc = trying();
    pc.bench.host.interfaces = || Ok(Vec::new());
    super::walls::wait(&pc, true, &super::walls::ended(0, "kinhin-walls-hold"))
        .await
        .unwrap();
    let (_, request) = read(&pc.bench.docker.calls().pop().unwrap());
    let script = format!(
        "function Get-NetRoute {{ {gateway} | ForEach-Object {{ @{{ NextHop = $_ }} }} }}\n{}",
        script_of(&request)
    );
    let folder = tempfile::tempdir().unwrap();
    let file = folder.path().join("probe.ps1");
    fs::write(&file, script).unwrap();
    let mut command = Command::new("powershell");
    command
        .args(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(&file);
    command.output().unwrap()
}

#[tokio::test]
async fn the_probe_tells_an_answer_from_silence() {
    // An address for documentation, where nobody is.
    let (silent, answered, without) = tokio::join!(probe("'192.0.2.1'"), probe("'127.0.0.1'"), probe("@()"));
    let said = |output: &Output| String::from_utf8_lossy(&output.stdout).trim().to_owned();
    assert_eq!(said(&silent), "kinhin-walls-hold", "{silent:?}");
    // It listens there, or it refuses.
    assert_eq!(answered.status.code(), Some(1));
    let answer = said(&answered);
    assert!(answer.contains("127.0.0.1 port 135"), "{answer}");
    assert_eq!(said(&without), "no default gateway to probe");
}
