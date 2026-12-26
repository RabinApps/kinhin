Assert-Rights
$machine = Find-Machines | Select-Object -First 1
if (-not $machine) { throw "there is no VM $($request.name)" }
$password = ConvertTo-SecureString -String $request.password -AsPlainText -Force
$credential = New-Object Management.Automation.PSCredential ($request.user, $password)
# PowerShell Direct: over the bus between the PC and its VM, not over a network.
$ended = Invoke-Command -VMId $machine.Id -Credential $credential -ArgumentList $request.script, $request.start -ScriptBlock {
    param($text, $start)
    # What a program writes to standard error is no error here.
    $ErrorActionPreference = 'Continue'
    # In a process of its own, so that `exit` ends the script and not the session.
    $said = @($text | & powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $start 2>&1)
    $status = $LASTEXITCODE
    $errors, $lines = $said.Where({ $_ -is [Management.Automation.ErrorRecord] }, 'Split')
    @{ exit_code = $status; stdout = $lines -join "`n"; stderr = $errors -join "`n" }
}
Write-Answer @{ exit_code = $ended.exit_code; stdout = $ended.stdout; stderr = $ended.stderr }
