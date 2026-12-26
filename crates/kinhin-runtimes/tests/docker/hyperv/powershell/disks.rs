//! The scripts that make a base disk, with stand-ins for what they do to disks and images.

use std::fs;
use std::process::Output;

use kinhin_runtimes::NewDisk;
use tokio_util::sync::CancellationToken;

use super::super::disks::vm_name;
use super::super::{Pc, now};
use super::{Desk, done, why};

/// An installer with two editions. `$wim` is the file it has, `$arch` what it is for.
const INSTALLER: &str = r"
$administrator = $true; $arch = 9; $wim = 'install.esd'; $boot = 0;
function Test-Administrator { $administrator }
function Test-Path($LiteralPath, $PathType) {
    if ($LiteralPath -like '*install.*') { return $LiteralPath -like ('*' + $wim) }
    Microsoft.PowerShell.Management\Test-Path -LiteralPath $LiteralPath
}
function Mount-DiskImage($ImagePath, $Access, [switch]$PassThru) { Write-Log 'insert'; 'installer' }
function Dismount-DiskImage($ImagePath) { Write-Log 'eject' }
function Get-Volume { @{ DriveLetter = 'I' } }
function Join-Path($Path, $ChildPath) { $Path + '\' + $ChildPath }
function Get-WindowsImage($ImagePath, $Index) {
    $names = 'Windows 11 Home', 'Windows 11 Pro'
    if ($Index) { return @{ ImageIndex = $Index; Architecture = $arch; Languages = @('de-DE') } }
    1..2 | ForEach-Object { @{ ImageName = $names[$_ - 1]; ImageIndex = $_ } }
}
function New-VHD($Path, $SizeBytes, [switch]$Dynamic) { Write-Log ('new disk {0} {1}' -f $SizeBytes, $Dynamic) }
function Mount-VHD($Path, [switch]$Passthru) { Write-Log 'attach'; $Path }
function Get-Disk { param([Parameter(ValueFromPipeline)]$Vhd) process { @{ Number = 7 } } }
function Dismount-VHD($Path) { Write-Log 'detach' }
function Initialize-Disk($Number, $PartitionStyle) { Write-Log ('init {0} {1}' -f $Number, $PartitionStyle) }
function New-Partition($DiskNumber, $Size, [switch]$UseMaximumSize, [switch]$AssignDriveLetter) {
    Write-Log ('part {0} {1}' -f $Size, $UseMaximumSize)
    if ($Size) { @{ DriveLetter = 'S'; PartitionNumber = 2 } } else { @{ DriveLetter = 'W'; PartitionNumber = 3 } }
}
function Format-Volume($Partition, $FileSystem, [switch]$Confirm) {
    Write-Log ('format {0} {1}' -f $Partition.DriveLetter, $FileSystem)
}
function Expand-WindowsImage($ImagePath, $Index, $ApplyPath) {
    Write-Log ('unpack {0} {1} {2}' -f $ImagePath, $Index, $ApplyPath)
}
function bcdboot.exe { Write-Log ('boot ' + ($args -join ' ')); $global:LASTEXITCODE = $boot; 'no luck' }
function New-Item($ItemType, $Path, [switch]$Force) { }
function Set-Content($LiteralPath, $Value, $Encoding) {
    Write-Log ('answers {0}' -f $LiteralPath)
    foreach ($line in $Value -split '\r?\n') { if ($line -match 'Name>|Value>|UILang') { Write-Log $line.Trim() } }
}
function Set-Partition($DiskNumber, $PartitionNumber, $GptType) { Write-Log ('starts from {0}' -f $PartitionNumber) }
";

async fn make(pc: &Pc, order: &NewDisk) {
    let cancel = CancellationToken::new();
    pc.machines().make_disk(order, now(), &cancel).await.unwrap();
}

/// Unpacks `edition` for real, up to the stand-ins.
async fn unpack(edition: Option<&str>, setting: &str) -> (Desk, Output) {
    let mut desk = Desk::new().with(INSTALLER).with(setting);
    fs::remove_file(&desk.pc.settings.image).unwrap();
    desk.pc.settings.guest.password = std::sync::Arc::new(|| Ok(Some(super::Secret::new("a<b&c".to_owned()))));
    let installer = desk.root.join("windows.iso");
    fs::write(&installer, "").unwrap();
    let order = NewDisk {
        installer,
        edition: edition.map(str::to_owned),
        disk_gb: 64,
        script: None,
    };
    make(&desk.pc, &order).await;
    let output = desk.run_first("unpack");
    (desk, output)
}

#[tokio::test]
async fn windows_is_unpacked_onto_a_disk_that_starts() {
    let (desk, output) = unpack(Some("Windows 11 Pro"), "").await;
    done(&output);
    assert_eq!(
        desk.log(),
        [
            "insert",
            "new disk 68719476736 True",
            "attach",
            "init 7 GPT",
            "part 260MB False",
            "format S FAT32",
            "part  True",
            "format W NTFS",
            r"unpack I:\sources\install.esd 2 W:\",
            r"boot W:\Windows /s S: /f UEFI",
            r"answers W:\Windows\Panther\unattend.xml",
            "<UILanguage>de-DE</UILanguage>",
            "<Value>a&lt;b&amp;c</Value>",
            "<Name>kinhin</Name>",
            "<Value>a&lt;b&amp;c</Value>",
            "starts from 2",
            "detach",
            "eject",
        ]
    );
}

#[tokio::test]
async fn an_installer_that_does_not_fit_makes_no_disk() {
    let editions = "Windows 11 Home, Windows 11 Pro";
    for (edition, setting, expected) in [
        (None, "", format!("choose one with --edition: {editions}")),
        (Some("Pro"), "", format!("has no edition 'Pro', but these: {editions}")),
        (Some("Windows 11 Pro"), "$arch = 12;", "is not for x64".to_owned()),
        (None, "$wim = 'nothing';", "is no installer of Windows".to_owned()),
    ] {
        let (desk, output) = unpack(edition, setting).await;
        let said = why(&output);
        assert!(said.contains(&expected), "{said}");
        assert_eq!(desk.log(), ["insert", "eject"], "{said}");
    }
    let (desk, output) = unpack(None, "$administrator = $false;").await;
    assert!(why(&output).contains("Run as administrator"));
    assert!(desk.log().is_empty());
}

#[tokio::test]
async fn a_disk_that_cannot_start_is_let_go() {
    let (desk, output) = unpack(Some("Windows 11 Pro"), "$boot = 5;").await;
    assert_eq!(why(&output), "bcdboot could not make the disk start: no luck");
    let log = desk.log();
    assert_eq!(log[log.len() - 2..], ["detach", "eject"]);
}

/// A finished VM in the folder of a new disk.
async fn built(state: &str) -> Desk {
    let mut desk = Desk::of(Pc::new());
    let target = desk.root.join("new.vhdx");
    desk.pc.settings.image = target;
    let folder = desk.root.join("new.vhdx.kinhin-building");
    let name = vm_name();
    fs::create_dir_all(folder.join("machines").join(&name)).unwrap();
    fs::write(folder.join("windows.vhdx"), "windows").unwrap();
    let order = NewDisk {
        installer: "windows.iso".into(),
        edition: None,
        disk_gb: 64,
        script: None,
    };
    make(&desk.pc, &order).await;
    desk.with_vm(1, &name, state, "new.vhdx.kinhin-building/machines").with(
        "function Merge-VHD($Path, $DestinationPath) { Write-Log ('merge ' + (Split-Path -Leaf $DestinationPath)) };",
    )
}

#[tokio::test]
async fn a_finished_disk_takes_its_place_and_cannot_change() {
    let desk = built("Off").await;
    done(&desk.run_first("finish"));
    assert_eq!(desk.log(), ["remove 1 True", "merge windows.vhdx"]);
    let made = desk.root.join("new.vhdx");
    assert_eq!(fs::read(&made).unwrap(), b"windows");
    assert!(fs::metadata(&made).unwrap().permissions().readonly());

    // Nothing replaces it, and a VM that runs is not taken apart.
    let folder = desk.root.join("new.vhdx.kinhin-building");
    fs::write(folder.join("windows.vhdx"), "another").unwrap();
    assert!(why(&desk.run_first("finish")).ends_with("is there already"));
    assert_eq!(fs::read(&made).unwrap(), b"windows");
    let running = built("Running").await;
    assert!(why(&running.run_first("finish")).ends_with("still runs"));
    assert!(running.log().is_empty());
}

#[tokio::test]
async fn clearing_up_takes_the_folder_and_its_vms() {
    let desk = built("Running").await.with_vm(2, "kinhin-b", "Running", "machines");
    done(&desk.run_first("clear"));
    assert_eq!(desk.log(), ["stop 1 True True", "remove 1 True"]);
    assert!(!desk.root.join("new.vhdx.kinhin-building").exists());
    // It is gone already.
    done(&Desk::of(built("Off").await.pc).run_first("clear"));
}
