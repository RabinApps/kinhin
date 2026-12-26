Assert-Rights
$machine = Find-Machines | Select-Object -First 1
if (-not $machine) { throw "there is no VM $($request.name)" }
if ([string]$machine.State -ne 'Off') { throw "the VM $($request.name) still runs" }
$changes = Join-Path (Join-Path $request.machines $request.name) 'disk.vhdx'
Remove-VM -VM $machine -Force
Merge-VHD -Path $changes -DestinationPath $request.image
if (Test-Path -LiteralPath $request.target) { throw "$($request.target) is there already" }
# A change would break every VM that is made from it.
Set-ItemProperty -LiteralPath $request.image -Name IsReadOnly -Value $true
Move-Item -LiteralPath $request.image -Destination $request.target
