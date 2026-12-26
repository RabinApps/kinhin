Assert-Rights
foreach ($machine in @(Get-Machines)) {
    if ([string]$machine.State -ne 'Off') { Stop-VM -VM $machine -TurnOff -Force }
    Remove-VM -VM $machine -Force
}
$folder = Split-Path -Parent $request.image
for ($try = 1; Test-Path -LiteralPath $folder; $try++) {
    try { Remove-Item -LiteralPath $folder -Recurse -Force }
    catch {
        if ($try -ge 20) { throw }
        Start-Sleep -Milliseconds 500
    }
}
