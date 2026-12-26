Assert-Rights
foreach ($machine in @(Find-Machines)) {
    if ([string]$machine.State -ne 'Off') { Stop-VM -VM $machine -TurnOff -Force }
    Remove-VM -VM $machine -Force
}
# Remove-VM leaves the disk. Hyper-V can hold it for a moment longer.
$folder = Join-Path $request.machines $request.name
for ($try = 1; Test-Path -LiteralPath $folder; $try++) {
    try { Remove-Item -LiteralPath $folder -Recurse -Force }
    catch {
        if ($try -ge 20) { throw }
        Start-Sleep -Milliseconds 500
    }
}
