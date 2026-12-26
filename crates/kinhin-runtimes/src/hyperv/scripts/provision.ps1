Assert-Rights
$machine = Find-Machines | Select-Object -First 1
if (-not $machine) {
    if (-not (Test-Path -LiteralPath $request.image -PathType Leaf)) {
        throw "the base disk $($request.image) is not there"
    }
    $folder = Join-Path $request.machines $request.name
    # Of a start that was cut off before there was a VM.
    if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
    [void](New-Item -ItemType Directory -Path $folder -Force)
    # Holds only what the VM changes. The base disk stays as it is.
    $disk = Join-Path $folder 'disk.vhdx'
    [void](New-VHD -Path $disk -ParentPath $request.image -Differencing)
    # Its folder is the one with its name in this path.
    $machine = New-VM -Name $request.name -Generation 2 -MemoryStartupBytes 1GB -VHDPath $disk -Path $request.machines
}
if ([string]$machine.State -in 'Running', 'Starting') {
    if ($request.strict) {
        $count = @(Get-Walls).Count
        foreach ($adapter in @(Get-VMNetworkAdapter -VM $machine)) { Assert-Walls $adapter $count }
    }
    return
}
# A paused or saved VM takes no settings.
if ([string]$machine.State -ne 'Off') { Stop-VM -VM $machine -TurnOff -Force }
# Always all of it: a start that was cut off can have left a VM without some. The VM starts last.
Set-VMProcessor -VM $machine -Count $request.cpus
Set-VMMemory -VM $machine -DynamicMemoryEnabled $false -StartupBytes ([int64]$request.memory_gb * 1GB)
# It is thrown away: no checkpoints, no saved memory on the disk, and no start of its own with the PC.
Set-VM -VM $machine -CheckpointType Disabled -AutomaticStartAction Nothing -AutomaticStopAction TurnOff
if ($request.strict) {
    # Says to a later kinhin that the VM has to be checked from inside before anything runs in it.
    Set-VM -VM $machine -Notes 'strict'
    foreach ($adapter in @(Get-VMNetworkAdapter -VM $machine)) { Add-Walls $adapter }
}
Get-VMNetworkAdapter -VM $machine | Connect-VMNetworkAdapter -SwitchName $request.switch
Start-VM -VM $machine
