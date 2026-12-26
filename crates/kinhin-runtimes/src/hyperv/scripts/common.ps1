param($request)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# As base64: Windows PowerShell writes to a pipe in the code page of the console.
function Write-Answer($answer) {
    $json = ConvertTo-Json -InputObject $answer -Compress -Depth 4
    [Console]::Out.Write([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)))
}

function Test-Member($group) {
    $user = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
    $user.IsInRole((New-Object Security.Principal.SecurityIdentifier $group))
}

function Test-Administrator { Test-Member 'S-1-5-32-544' }

# Whether this process may manage Hyper-V: as one of its administrators, or as an elevated administrator of the PC.
function Test-Rights { (Test-Member 'S-1-5-32-578') -or (Test-Administrator) }

# Without the rights some versions of Get-VM list nothing and report no error, which must not read as "there are no VMs".
function Assert-Rights {
    if (-not (Test-Rights)) {
        throw 'this user may not manage Hyper-V: add it to the group Hyper-V Administrators, then sign out and in again'
    }
}

# The VMs whose files are in the folder of kinhin. Any other one is somebody else's, whatever its name.
function Get-Machines {
    $separator = [string][IO.Path]::DirectorySeparatorChar
    $root = $request.machines.TrimEnd($separator) + $separator
    Get-VM | Where-Object { $_.Path -and ($_.Path + $separator).StartsWith($root, 'OrdinalIgnoreCase') }
}

# Hyper-V allows several VMs with one name.
function Find-Machines { Get-Machines | Where-Object { $_.Name -eq $request.name } }

