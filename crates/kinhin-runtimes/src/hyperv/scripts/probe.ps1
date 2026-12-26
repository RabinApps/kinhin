$ErrorActionPreference = 'Stop'
$gateways = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' | ForEach-Object { $_.NextHop })
if (-not $gateways) { 'no default gateway to probe'; exit 1 }
$tries = foreach ($address in $gateways + $targets) {
    foreach ($port in 135, 445) {
        $address = [Net.IPAddress]$address
        $client = New-Object Net.Sockets.TcpClient $address.AddressFamily
        @{ Name = "$address port $port"; Task = $client.ConnectAsync($address, $port) }
    }
}
# Long enough for a refusal: Windows asks three times before it believes one.
Start-Sleep -Seconds 6
foreach ($try in $tries) {
    $task = $try.Task
    if (-not $task.IsCompleted) { continue }
    if (-not $task.IsFaulted) { "reached $($try.Name)"; exit 1 }
    # A refusal comes from the other side, so the packet got out. No way there and no answer are what the rules leave.
    $code = $task.Exception.GetBaseException().SocketErrorCode
    if ([string]$code -notin 'TimedOut', 'HostUnreachable', 'NetworkUnreachable') { "not blocked: $($try.Name): $code"; exit 1 }
}
