//! The scripts in the PowerShell of this machine, with stand-ins for the commands of Hyper-V: no VM is made.

use std::fmt::Write as _;
use std::fs;
use std::io::Write as _;
use std::path::PathBuf;
use std::process::{Command, Output, Stdio};
use std::time::Duration;

use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use kinhin_domain::{Runtime as _, Secret};
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use super::{Pc, id, read, shared};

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
function Set-VM($VM, $CheckpointType, $AutomaticStartAction, $AutomaticStopAction) {
    Write-Log ('set {0} {1} {2} {3}' -f $VM.Name, $CheckpointType, $AutomaticStartAction, $AutomaticStopAction)
}
function Get-VMNetworkAdapter($VM) { $VM }
function Connect-VMNetworkAdapter {
    param([Parameter(ValueFromPipeline)]$Adapter, $SwitchName)
    process { Write-Log ('switch {0} {1}' -f $Adapter.Name, $SwitchName) }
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
        let mut pc = Pc::new();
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
        let path = quote(&self.root.join(folder).join(name).display().to_string());
        let name = quote(name);
        write!(
            self.setting,
            "$vms += New-Object PSObject -Property @{{ Id = {number}; Name = {name}; State = '{state}'; Path = {path} }};"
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
        let call = self.pc.bench.docker.calls().pop().unwrap();
        let (script, request) = read(&call);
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
        let (id, cancel) = (id("kinhin-a"), CancellationToken::new());
        let machines = self.pc.machines();
        machines.provision(&id, &shared(), &cancel).await.unwrap();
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
            "machines": [{ "name": "kinhin-a", "state": "Off" }],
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
