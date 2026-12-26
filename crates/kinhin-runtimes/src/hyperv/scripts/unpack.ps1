Assert-Rights
if (-not (Test-Administrator)) {
    throw 'making a disk takes an administrator: start the terminal with "Run as administrator"'
}
if (-not (Test-Path -LiteralPath $request.iso -PathType Leaf)) { throw "the installer $($request.iso) is not there" }
$target = $request.image
$folder = Split-Path -Parent $target
[void](New-Item -ItemType Directory -Path $folder -Force)

function Get-Edition($file) {
    $editions = @(Get-WindowsImage -ImagePath $file)
    $names = @($editions | ForEach-Object { "$($_.ImageName)" })
    if (-not $request.edition -and $editions.Count -gt 1) { throw "the installer has several editions, choose one with --edition: $($names -join ', ')" }
    $found = @($editions | Where-Object { -not $request.edition -or $_.ImageName -eq $request.edition })
    if ($found.Count -ne 1) { throw "the installer has no edition '$($request.edition)', but these: $($names -join ', ')" }
    # The list has neither the architecture nor the languages.
    $edition = Get-WindowsImage -ImagePath $file -Index $found[0].ImageIndex
    if ([int]$edition.Architecture -ne 9) { throw 'the installer is not for x64, which is all that runners exist for so far' }
    $edition
}

# Answers every question of the first start.
function Get-Answers($edition) {
    $answers = $request.answers
    $values = @{ user = $request.user; password = $request.password; language = @($edition.Languages)[0] }
    foreach ($name in $values.Keys) {
        $answers = $answers.Replace("{{$name}}", [Security.SecurityElement]::Escape($values[$name]))
    }
    $answers
}

$installer = Mount-DiskImage -ImagePath $request.iso -Access ReadOnly -PassThru
try {
    $sources = "$(($installer | Get-Volume).DriveLetter):\sources"
    $file = 'install.wim', 'install.esd' | ForEach-Object { Join-Path $sources $_ } |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $file) { throw "$($request.iso) is no installer of Windows: it has neither install.wim nor install.esd" }
    $edition = Get-Edition $file

    [void](New-VHD -Path $target -SizeBytes ([int64]$request.disk_gb * 1GB) -Dynamic)
    $disk = Mount-VHD -Path $target -Passthru | Get-Disk
    try {
        [void](Initialize-Disk -Number $disk.Number -PartitionStyle GPT)
        $start = New-Partition -DiskNumber $disk.Number -Size 260MB -AssignDriveLetter
        [void](Format-Volume -Partition $start -FileSystem FAT32 -Confirm:$false)
        $system = New-Partition -DiskNumber $disk.Number -UseMaximumSize -AssignDriveLetter
        [void](Format-Volume -Partition $system -FileSystem NTFS -Confirm:$false)
        $windows = "$($system.DriveLetter):\"
        [void](Expand-WindowsImage -ImagePath $file -Index $edition.ImageIndex -ApplyPath $windows)
        $said = & bcdboot.exe "$($windows)Windows" /s "$($start.DriveLetter):" /f UEFI
        if ($LASTEXITCODE -ne 0) { throw "bcdboot could not make the disk start: $said" }
        $panther = "$($windows)Windows\Panther"
        [void](New-Item -ItemType Directory -Path $panther -Force)
        Set-Content -LiteralPath "$panther\unattend.xml" -Value (Get-Answers $edition) -Encoding UTF8
        # What the firmware starts from. Only now: Windows gives such a partition no letter.
        Set-Partition -DiskNumber $disk.Number -PartitionNumber $start.PartitionNumber -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
    } finally { Dismount-VHD -Path $target }
} finally { [void](Dismount-DiskImage -ImagePath $request.iso) }
