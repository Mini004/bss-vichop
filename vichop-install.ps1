<#
vichop-install.ps1: sets up one Windows user of this PC (an RDP session) for private-server Vic Hop
in one go. One line in that user's PowerShell, no admin:

  powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role <role>

  roblox    Roblox only, for any user: Roblox's own installer from roblox.com, then the roblox://
            links registered for this user if that installer gave up (it does while other users
            of the PC run Roblox, EXPERIMENTS 12-05). Run it again after a Roblox update fails;
            in a searcher user it puts the stand-in back afterwards.
  hub       the hub without the Linux server (vichop-hub.ps1 on http://localhost:8090, every user
            of the PC reaches it): runs now and at each logon of this user; its page opens.
  watcher   Roblox, Roblox Account Manager started (the user's own copy if this user has one,
            else 3.7.2 from its GitHub release into %LOCALAPPDATA%\bss\RAM), a desktop shortcut
            "Vic Hop watchers" (vichop-setup.ps1: R once, then A per watcher).
  searcher  Roblox, then the searcher's stand-in (vichop-searcher.ps1 -Searcher N, 101-149).
  main      Roblox, then vichop-main.ps1 now and at each logon of this user.

  -Hub       the hub the roles talk to: http://localhost:8090 (the hub role on this PC, the
             default) or a hub elsewhere, e.g. the Linux one (https://<hub>)
  -Searcher  the searcher's number (asked when missing)

Revolution Macro is not downloaded (the user's licence): install it in the searcher and main users.
The scripts run from this file's folder (C:\Users\Public\bss, which every user of the PC can read).
#>
param(
    [Parameter(Mandatory = $true)][ValidateSet('roblox', 'hub', 'watcher', 'searcher', 'main')][string]$Role,
    [string]$Hub = 'http://localhost:8090',
    [int]$Searcher
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'  # Windows PowerShell's progress bar makes downloads crawl
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Hub = $Hub.TrimEnd('/')
$Here = $PSScriptRoot
$Session = (Get-Process -Id $PID).SessionId
$Ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$Desktop = [Environment]::GetFolderPath('Desktop')
$Startup = [Environment]::GetFolderPath('Startup')

# The command line for one of this folder's scripts; -NoExit keeps its window open with any error
function Get-Line([string]$script, [string]$more) { "-NoProfile -NoExit -ExecutionPolicy Bypass -File `"$(Join-Path $Here $script)`" $more".Trim() }
function New-Shortcut([string]$folder, [string]$name, [string]$target, [string]$arguments, [string]$dir) {
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $folder "$name.lnk"))
    $s.TargetPath = $target; $s.Arguments = $arguments; $s.WorkingDirectory = $dir
    $s.Save()
}
# Stops this session's running copy of a script (an older one, maybe for another hub)
function Stop-Script([string]$script) {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.SessionId -eq $Session -and $_.ProcessId -ne $PID -and [string]$_.CommandLine -match [regex]::Escape($script) } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}
function Test-Hub { try { [void](Invoke-RestMethod "$Hub/api/vichop" -TimeoutSec 5); $true } catch { $false } }

function Get-Roblox {
    Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\*\RobloxPlayerBeta.exe" -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
}

# roblox:// and roblox-player:// for this user, as Roblox's installer registers them (it dies before
# that while other users run Roblox, 12-05). Left alone: links that open a program that exists, the
# searcher's stand-in included (it finds the newest Roblox itself).
function Set-RobloxLinks([string]$exe, [string]$classes = 'HKCU:\Software\Classes') {
    foreach ($k in 'roblox', 'roblox-player') {
        $key = Join-Path $classes $k
        $now = [regex]::Match([string](Get-ItemProperty "$key\shell\open\command" -ErrorAction SilentlyContinue).'(default)', '^"([^"]+)"').Groups[1].Value
        if ($now -and (Test-Path $now)) { continue }
        if (-not (Test-Path "$key\shell\open\command")) { [void](New-Item -Force "$key\shell\open\command") }
        Set-Item $key -Value 'URL: Roblox Protocol'
        Set-ItemProperty $key -Name 'URL Protocol' -Value ''
        Set-Item "$key\shell\open\command" -Value "`"$exe`" %1"
        Write-Host "${k}:// links open Roblox now"
    }
}

function Install-Roblox([switch]$Again) {
    if ($Again -or -not (Get-Roblox)) {
        $setup = Join-Path $env:TEMP 'RobloxPlayerInstaller.exe'
        Write-Host 'Downloading Roblox from roblox.com...'
        Invoke-WebRequest 'https://www.roblox.com/download/client?os=win' -OutFile $setup -UseBasicParsing
        Write-Host "Roblox's installer is running (its window closes by itself, also when it gives up)..."
        (Start-Process $setup -PassThru).WaitForExit()
        Remove-Item $setup -ErrorAction SilentlyContinue
    }
    $exe = Get-Roblox
    if (-not $exe) { throw 'Roblox did not install for this user: run this again.' }
    Set-RobloxLinks $exe.FullName
    Write-Host "Roblox: $($exe.Directory.Name)"
}

# This user's Account Manager: ours in %LOCALAPPDATA%\bss\RAM, else one the user unpacked in their
# own folders (Desktop, Downloads ...; hidden AppData is not searched)
function Find-Ram {
    $dirs = @(Join-Path $env:LOCALAPPDATA 'bss\RAM') + @(Get-ChildItem $env:USERPROFILE -Directory -ErrorAction SilentlyContinue | ForEach-Object FullName)
    foreach ($d in $dirs) {
        $exe = Get-ChildItem $d -Recurse -Depth 3 -Filter '*Account Manager*.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($exe) { return $exe }
    }
}
function Install-Ram {
    if (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $Session -and $_.ProcessName -match 'Account Manager' }) {
        Write-Host 'Roblox Account Manager runs in this user already: kept as it is.'
        return
    }
    $exe = Find-Ram
    if (-not $exe) {
        $dir = Join-Path $env:LOCALAPPDATA 'bss\RAM'
        Write-Host 'Downloading Roblox Account Manager 3.7.2 from its GitHub release (github.com/ic3w0lf22)...'
        $zip = Join-Path $env:TEMP 'Roblox.Account.Manager.3.7.2.zip'
        Invoke-WebRequest 'https://github.com/ic3w0lf22/Roblox-Account-Manager/releases/download/3.7.2/Roblox.Account.Manager.3.7.2.zip' -OutFile $zip -UseBasicParsing
        Expand-Archive $zip $dir -Force
        Remove-Item $zip
        $exe = Find-Ram
        if (-not $exe) { throw "No Account Manager program in $dir after the download" }
    }
    New-Shortcut $Desktop 'Roblox Account Manager' $exe.FullName '' $exe.DirectoryName
    Start-Process $exe.FullName -WorkingDirectory $exe.DirectoryName
    Write-Host "Roblox Account Manager started: $($exe.FullName) (desktop shortcut)"
}

if ($Role -ne 'roblox' -and $Role -ne 'hub' -and -not (Test-Hub)) {
    Write-Host "Warning: no hub answers at $Hub (on this PC: install the hub role in its user first). Going on."
}
switch ($Role) {
    'roblox' {
        Install-Roblox -Again
        # Roblox's installer points roblox:// back at Roblox: a searcher user gets its stand-in again
        $st = Join-Path $env:LOCALAPPDATA 'bss\standin.txt'
        if (Test-Path $st) {
            $c = Get-Content $st -Raw
            & (Join-Path $Here 'vichop-searcher.ps1') -Searcher ([regex]::Match($c, 'searcher=(\d+)').Groups[1].Value) -Hub ([regex]::Match($c, 'hub=(\S+)').Groups[1].Value)
        }
    }
    'hub' {
        $Hub = 'http://localhost:8090'
        $line = Get-Line 'vichop-hub.ps1' ''
        New-Shortcut $Desktop 'Vic Hop hub' $Ps $line $Here
        New-Shortcut $Startup 'Vic Hop hub' $Ps $line $Here
        if (Test-Hub) { Write-Host "A hub answers at $Hub already (this user's or another's): not started again." }
        else { Start-Process $Ps -ArgumentList $line -WorkingDirectory $Here; Start-Sleep -Seconds 3 }
        Start-Process "$Hub/"
        Write-Host @"
The hub runs in this user (desktop: Vic Hop hub; it starts again at each logon of this user).
Its page: $Hub/  In the other users, paste:
  watchers:  powershell -ExecutionPolicy Bypass -File $Here\vichop-install.ps1 -Role watcher
  searcher:  powershell -ExecutionPolicy Bypass -File $Here\vichop-install.ps1 -Role searcher -Searcher 101
  main:      powershell -ExecutionPolicy Bypass -File $Here\vichop-install.ps1 -Role main
"@
    }
    'watcher' {
        Install-Roblox
        Install-Ram
        $line = Get-Line 'vichop-setup.ps1' "-Hub $Hub"
        New-Shortcut $Desktop 'Vic Hop watchers' $Ps $line $Here
        Start-Process $Ps -ArgumentList $line -WorkingDirectory $Here
        Write-Host @"
Once, in Roblox Account Manager: Add Account for each watcher account (you log in; the logins stay
there). Settings (gear icon): Developer: Enable Web Server, Allow LaunchAccount Method and a Webserver Password of 6+
letters/numbers. Close and open Account Manager again.
Then in "Vic Hop watchers" (desktop, opening now): R, type that password.
Per watcher: A, paste its private server link, type its account name as Account Manager lists it.
Several watcher windows in one user: turn on Multi Roblox in Account Manager's Settings.
"@
    }
    'searcher' {
        Install-Roblox
        if (-not $Searcher) { $Searcher = [int](Read-Host "This searcher's number (101 for the first Windows searcher, 102 for the next...)") }
        & (Join-Path $Here 'vichop-searcher.ps1') -Searcher $Searcher -Hub $Hub
        Write-Host 'In Revo (install it in this user yourself): Vic Hop role Searcher, Server Hop on, Vic Hop > General > Hop Timeout 25.'
    }
    'main' {
        Install-Roblox
        $line = Get-Line 'vichop-main.ps1' "-Hub $Hub"
        New-Shortcut $Desktop 'Vic Hop main' $Ps $line $Here
        New-Shortcut $Startup 'Vic Hop main' $Ps $line $Here
        Stop-Script 'vichop-main.ps1'
        Start-Process $Ps -ArgumentList $line -WorkingDirectory $Here
        Write-Host 'vichop-main.ps1 runs (desktop: Vic Hop main; it starts again at each logon of this user). In Revo (install it in this user yourself): Vic Hop role Main.'
    }
}
