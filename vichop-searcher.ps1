<#
vichop-searcher.ps1: sets up a Windows searcher for private-server Vic Hop (Revo in its searcher
role, in this Windows user / RDP session, e.g. macro3). Run it once in that user, and again after
Roblox updated itself (an update may point roblox:// back at Roblox).

It compiles vichop-standin.cs (next to this script) to %LOCALAPPDATA%\bss\vichop-roblox.exe, saves
the hub and the searcher number for it (standin.txt), and points this user's roblox and
roblox-player handlers at it (the previous ones saved in roblox-handlers.txt). Revo's Roblox starts
then go through it, like revo-shim on Linux: see vichop-standin.cs. Its actions go to
%LOCALAPPDATA%\bss\searcher.jsonl. -Remove puts the saved handlers back.

  powershell -ExecutionPolicy Bypass -File vichop-searcher.ps1 -Searcher 101 -Hub https://<hub>
  powershell -ExecutionPolicy Bypass -File vichop-searcher.ps1 -Remove

Searcher numbers 101-149, one per Windows user. The first version of this script (12-05) swapped
Revo's Roblox after it started: Revo's searcher role then hopped on at once (12 of 13 nights, 12-06)
and main followed it into the wrong server. A copy of it still running here is stopped.
#>
param([int]$Searcher, [string]$Hub = 'http://localhost:8090', [switch]$Remove)
$ErrorActionPreference = 'Stop'
$Bss = Join-Path $env:LOCALAPPDATA 'bss'
[void](New-Item -ItemType Directory -Force $Bss)
$Exe = Join-Path $Bss 'vichop-roblox.exe'
$Saved = Join-Path $Bss 'roblox-handlers.txt'
$Keys = 'roblox', 'roblox-player'
$Session = (Get-Process -Id $PID).SessionId

function Get-Handler([string]$k) { (Get-ItemProperty "HKCU:\Software\Classes\$k\shell\open\command" -ErrorAction SilentlyContinue).'(default)' }
function Set-Handler([string]$k, [string]$v) {
    $b = "HKCU:\Software\Classes\$k"
    New-Item -Force "$b\shell\open\command" | Out-Null
    Set-Item $b -Value 'URL: Roblox Protocol'
    New-ItemProperty $b -Name 'URL Protocol' -Value '' -Force | Out-Null
    Set-Item "$b\shell\open\command" -Value $v
}

if ($Remove) {
    if (-not (Test-Path $Saved)) { throw "no saved handlers in $Saved" }
    foreach ($l in Get-Content $Saved) { if ($l -match '^(roblox|roblox-player)\t(.+)$') { Set-Handler $Matches[1] $Matches[2] } }
    Remove-Item (Join-Path $Bss 'standin.txt') -ErrorAction SilentlyContinue  # no longer a searcher (vichop-install -Role roblox)
    Write-Host 'roblox:// links start Roblox directly again: Revo searches public servers only.'
    exit
}

if ($Searcher -lt 101 -or $Searcher -gt 149) { throw 'searcher numbers are 101-149, e.g. -Searcher 101' }
if (-not (Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Roblox\Versions') -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'RobloxPlayerBeta.exe') })) {
    throw 'no Roblox in this Windows user (Roblox\Versions\*\RobloxPlayerBeta.exe): install Roblox first'
}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Hub = $Hub.TrimEnd('/')
[void](Invoke-RestMethod "$Hub/api/vichop" -TimeoutSec 5)

# the first version, still running here, would swap the stand-in's starts again
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.SessionId -eq $Session -and $_.ProcessId -ne $PID -and [string]$_.CommandLine -match 'vichop-searcher\.ps1' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue; Write-Host 'stopped the running first version of vichop-searcher.ps1' }

# a running stand-in (Revo's game) cannot be replaced
if (Get-Process vichop-roblox -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $Session }) {
    throw "Revo's Roblox runs through the stand-in now: stop Revo and close Roblox, then run this again"
}
Remove-Item $Exe -ErrorAction SilentlyContinue
Add-Type -TypeDefinition (Get-Content (Join-Path $PSScriptRoot 'vichop-standin.cs') -Raw) -OutputAssembly $Exe -OutputType WindowsApplication -ReferencedAssemblies System.Core
Set-Content -Path (Join-Path $Bss 'standin.txt') -Encoding ascii -Value "hub=$Hub", "searcher=$Searcher"

# Roblox's own handlers, kept for -Remove (not overwritten by ours on a second run)
$cur = @(foreach ($k in $Keys) { $h = Get-Handler $k; if ($h -and $h -notmatch 'vichop-roblox') { "$k`t$h" } })
if ($cur.Count) { Set-Content -Path $Saved -Encoding unicode -Value $cur }
foreach ($k in $Keys) { Set-Handler $k "`"$Exe`" %1" }

Write-Host "searcher ${Searcher}: this user's Roblox starts go through $Exe (hub ok)."
Write-Host 'Start Revo (searcher role). After its first hop, this should list lines:'
Write-Host '  Get-Content $env:LOCALAPPDATA\bss\searcher.jsonl -Tail 5'
Write-Host 'Undo: the same command with -Remove.'
