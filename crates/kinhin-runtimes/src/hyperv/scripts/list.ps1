Assert-Rights
$machines = @(Get-Machines | ForEach-Object {
    @{ name = $_.Name; state = [string]$_.State; strict = [string]$_.Notes -eq 'strict' }
})
$folders = @()
if (Test-Path -LiteralPath $request.machines) {
    $now = [DateTime]::UtcNow
    $folders = @(Get-ChildItem -LiteralPath $request.machines -Directory | ForEach-Object {
        @{ name = $_.Name; age = [int64][Math]::Floor(($now - $_.CreationTimeUtc).TotalSeconds) }
    })
}
Write-Answer @{ machines = $machines; folders = $folders }
