# GitLab keeps a runner that is gone until someone deletes it.
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$request = @{
    Method = 'Delete'
    Uri = "$env:CI_SERVER_URL/api/v4/runners"
    ContentType = 'application/json'
    Body = @{ token = $env:CI_SERVER_TOKEN } | ConvertTo-Json
}
foreach ($attempt in 1..5) {
    try {
        Invoke-RestMethod -UseBasicParsing @request | Out-Null
        break
    } catch {
        "$_"
        Start-Sleep -Seconds 2
    }
}
