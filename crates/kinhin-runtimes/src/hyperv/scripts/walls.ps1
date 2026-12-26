# The addresses of this PC on the switch. The VM gets names and its address from there, and nothing else.
function Get-Gateways {
    $name = "vEthernet ($($request.switch))"
    $addresses = @(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -eq $name })
    if (-not $addresses) { throw "this PC has no address on the switch '$($request.switch)', so its VMs cannot be kept off the network" }
    $addresses | ForEach-Object { [string]$_.IPAddress }
}

# The rules, the weakest first. What none of them names passes, which is the public internet over IPv4.
function Get-Walls {
    foreach ($direction in 'Outbound', 'Inbound') {
        foreach ($address in @($request.blocks) + '::/0') {
            @{ Action = 'Deny'; Direction = $direction; RemoteIPAddress = $address }
        }
    }
    foreach ($gateway in Get-Gateways) {
        foreach ($direction in 'Outbound', 'Inbound') {
            foreach ($protocol in 'UDP', 'TCP') {
                @{ Action = 'Allow'; Direction = $direction; RemoteIPAddress = $gateway; Protocol = $protocol; RemotePort = '53' }
            }
            @{ Action = 'Allow'; Direction = $direction; RemoteIPAddress = $gateway; Protocol = 'UDP'; RemotePort = '67' }
        }
    }
    # A VM without an address yet asks everybody.
    @{ Action = 'Allow'; Direction = 'Outbound'; RemoteIPAddress = '255.255.255.255'; Protocol = 'UDP'; RemotePort = '67' }
}

function Assert-Walls($adapter, $count) {
    $found = @(Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $adapter).Count
    if ($found -ne $count) { throw "the network adapter of $($request.name) has $found of $count rules" }
}

# The rules are in the virtual switch, on the PC, where nobody in the VM can change them. Until all are there, the adapter
# has no connection.
function Add-Walls($adapter) {
    Disconnect-VMNetworkAdapter -VMNetworkAdapter $adapter
    Set-VMNetworkAdapter -VMNetworkAdapter $adapter -MacAddressSpoofing Off -DhcpGuard On -RouterGuard On -AllowTeaming Off
    # Of a start that was cut off, or from before the PC changed its networks.
    Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $adapter | Remove-VMNetworkAdapterExtendedAcl
    $walls = @(Get-Walls)
    for ($weight = 1; $weight -le $walls.Count; $weight++) {
        $wall = $walls[$weight - 1]
        Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $adapter -Weight $weight @wall
    }
    Assert-Walls $adapter $walls.Count
}

