{{common}}
{{agent}}
Set-Location -LiteralPath $agent
# An agent left from an earlier registration would hold the runner's session and make the new one fail to connect.
Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith("$agent\") } | Stop-Process -Force
